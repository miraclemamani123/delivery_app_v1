// lib/screens/business_panel_screen.dart

import 'package:flutter/material.dart';
import '../core/constants/app_limits.dart';
import '../core/theme/app_theme.dart';
import '../models/business_panel.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../models/user.dart';
import '../widgets/app_image.dart';
import '../widgets/account_menu_button.dart';
import '../widgets/app_state_scope.dart';
import '../widgets/order_timeline.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/role_guard.dart';
import '../widgets/session_scope.dart';
import 'orders_screen.dart';
import 'partner_status_screen.dart';
import 'product_form_screen.dart';

/// Panel del negocio, en tres secciones:
/// - Resumen: los números del día y qué atender primero.
/// - Pedidos: separados por etapa (por preparar, esperando repartidor, en
///   camino, terminados).
/// - Productos: el catálogo.
/// En el celular las secciones van en una barra abajo; en pantallas anchas,
/// en un menú lateral. Solo el rol negocio, y solo si su negocio está aprobado.
class BusinessPanelScreen extends StatelessWidget {
  const BusinessPanelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleGuard(
      allowed: {UserRole.negocio},
      child: _BusinessPanelView(),
    );
  }
}

enum _Section { resumen, pedidos, productos }

/// Etapas en que se agrupan los pedidos de la sección Pedidos.
enum _Stage {
  porPreparar('Por preparar'),
  esperandoRepartidor('Esperando repartidor'),
  enCamino('En camino'),
  terminados('Terminados');

  final String label;

  const _Stage(this.label);

  List<Order> ordersOf(BusinessPanel panel) => switch (this) {
        _Stage.porPreparar => panel.ordersWith(OrderStatus.enPreparacion),
        _Stage.esperandoRepartidor => panel.readyOrders(),
        _Stage.enCamino => panel.ordersWith(OrderStatus.enCamino),
        _Stage.terminados => panel.finishedOrders,
      };
}

class _BusinessPanelView extends StatefulWidget {
  const _BusinessPanelView();

  @override
  State<_BusinessPanelView> createState() => _BusinessPanelViewState();
}

class _BusinessPanelViewState extends State<_BusinessPanelView> {
  // A partir de este ancho, menú lateral en vez de barra inferior.
  static const double _wideBreakpoint = 900;

  late final BusinessPanel _panel;
  _Section _section = _Section.resumen;
  _Stage _stage = _Stage.porPreparar;

  @override
  void initState() {
    super.initState();
    _panel = BusinessPanel(
      AppStateScope.read(context).database,
      PartnerScope.read(context),
      ownerEmail: SessionScope.read(context).currentUser!.email,
    );
    _panel.loadOrders();
  }

  @override
  void dispose() {
    _panel.dispose();
    super.dispose();
  }

  void _openOrders(_Stage stage) => setState(() {
        _section = _Section.pedidos;
        _stage = stage;
      });

  @override
  Widget build(BuildContext context) {
    // Se reconstruye si cambian los productos o el estado del negocio.
    PartnerScope.of(context);

    if (!_panel.isApproved) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mi negocio')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Tu negocio no está activo. Revisa el estado de tu solicitud en "Mi solicitud".',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: _panel,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= _wideBreakpoint;
          final pending = _panel.activeOrders.length;
          final body = switch (_section) {
            _Section.resumen => _SummarySection(panel: _panel, onOpenOrders: _openOrders,
                onOpenProducts: () => setState(() => _section = _Section.productos)),
            _Section.pedidos => _OrdersSection(
                panel: _panel,
                stage: _stage,
                onStageChanged: (stage) => setState(() => _stage = stage),
              ),
            _Section.productos => _ProductsSection(panel: _panel),
          };

          Widget ordersIcon(IconData icon) => Badge(
                isLabelVisible: pending > 0,
                label: Text('$pending'),
                child: Icon(icon),
              );
          final destinations = [
            (Icons.dashboard_outlined, Icons.dashboard, 'Resumen'),
            (Icons.receipt_long_outlined, Icons.receipt_long, 'Pedidos'),
            (Icons.inventory_2_outlined, Icons.inventory_2, 'Productos'),
          ];

          return Scaffold(
            appBar: AppBar(
              title: Text(_panel.business!.name),
              actions: [
                IconButton(
                  tooltip: 'Datos de mi solicitud',
                  icon: const Icon(Icons.assignment_outlined),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PartnerStatusScreen(showPanelButton: false)),
                  ),
                ),
                IconButton(
                  tooltip: 'Actualizar pedidos',
                  icon: const Icon(Icons.refresh),
                  onPressed: _panel.loadOrders,
                ),
                // Es el inicio del negocio: sin "atrás", con su menú de cuenta.
                if (!Navigator.canPop(context)) const AccountMenuButton(),
              ],
            ),
            body: isWide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: _section.index,
                        onDestinationSelected: (index) => setState(() => _section = _Section.values[index]),
                        labelType: NavigationRailLabelType.all,
                        destinations: [
                          for (final (i, (icon, selected, label)) in destinations.indexed)
                            NavigationRailDestination(
                              icon: i == 1 ? ordersIcon(icon) : Icon(icon),
                              selectedIcon: i == 1 ? ordersIcon(selected) : Icon(selected),
                              label: Text(label),
                            ),
                        ],
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: body),
                    ],
                  )
                : body,
            bottomNavigationBar: isWide
                ? null
                : NavigationBar(
                    selectedIndex: _section.index,
                    onDestinationSelected: (index) => setState(() => _section = _Section.values[index]),
                    destinations: [
                      for (final (i, (icon, selected, label)) in destinations.indexed)
                        NavigationDestination(
                          icon: i == 1 ? ordersIcon(icon) : Icon(icon),
                          selectedIcon: i == 1 ? ordersIcon(selected) : Icon(selected),
                          label: label,
                        ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

// ---------- Resumen ----------

class _SummarySection extends StatelessWidget {
  final BusinessPanel panel;
  final void Function(_Stage stage) onOpenOrders;
  final VoidCallback onOpenProducts;

  const _SummarySection({required this.panel, required this.onOpenOrders, required this.onOpenProducts});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppStatusColors.of(context);
    final toPrepare = panel.ordersWith(OrderStatus.enPreparacion).length;
    final waiting = panel.ordersWith(OrderStatus.listo).length;
    final onTheWay = panel.ordersWith(OrderStatus.enCamino).length;

    return RefreshIndicator(
      onRefresh: panel.loadOrders,
      child: ResponsiveCenter(
        maxWidth: 900,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Text('Pedidos ahora', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _StatGrid(children: [
              _StatCard(
                value: '$toPrepare',
                label: 'Por preparar',
                style: palette.preparing,
                onTap: () => onOpenOrders(_Stage.porPreparar),
              ),
              _StatCard(
                value: '$waiting',
                label: 'Esperando repartidor',
                style: palette.ready,
                onTap: () => onOpenOrders(_Stage.esperandoRepartidor),
              ),
              _StatCard(
                value: '$onTheWay',
                label: 'En camino',
                style: palette.onTheWay,
                onTap: () => onOpenOrders(_Stage.enCamino),
              ),
            ]),
            const SizedBox(height: 16),
            Text('Hoy', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _StatGrid(children: [
              _StatCard(
                value: '${panel.todayOrders().length}',
                label: 'Pedidos de hoy',
                style: const StatusStyle(AppColors.primary, Icons.receipt_long),
              ),
              _StatCard(
                value: '${panel.deliveredToday()}',
                label: 'Entregados hoy',
                style: palette.delivered,
              ),
              _StatCard(
                value: 'S/ ${panel.todaySales().toStringAsFixed(2)}',
                label: 'Ventas de hoy',
                style: const StatusStyle(AppColors.secondaryText, Icons.payments_outlined),
              ),
            ]),
            const SizedBox(height: 16),
            // Pedidos que esperan repartidor demasiado tiempo (cola).
            if (panel.ordersWaitingTooLong().isNotEmpty) ...[
              Card(
                margin: EdgeInsets.zero,
                color: theme.colorScheme.errorContainer,
                child: ListTile(
                  leading: Icon(Icons.hourglass_bottom, color: theme.colorScheme.error),
                  title: Text(
                    panel.ordersWaitingTooLong().length == 1
                        ? '1 pedido lleva más de ${AppLimits.maxQueueWaitMinutes} min esperando repartidor'
                        : '${panel.ordersWaitingTooLong().length} pedidos llevan más de '
                            '${AppLimits.maxQueueWaitMinutes} min esperando repartidor',
                  ),
                  subtitle: const Text('Todos los repartidores están ocupados. Puedes esperar o cancelarlo.'),
                  trailing: TextButton(
                    onPressed: () => onOpenOrders(_Stage.esperandoRepartidor),
                    child: const Text('Ver'),
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            // Qué atender primero.
            Card(
              margin: EdgeInsets.zero,
              color: (toPrepare > 0 ? palette.preparing : palette.delivered).background,
              child: ListTile(
                leading: Icon(
                  toPrepare > 0 ? Icons.notifications_active_outlined : Icons.check_circle_outline,
                  color: (toPrepare > 0 ? palette.preparing : palette.delivered).color,
                ),
                title: Text(
                  toPrepare > 0
                      ? (toPrepare == 1 ? 'Tienes 1 pedido por preparar' : 'Tienes $toPrepare pedidos por preparar')
                      : 'Todo al día: no hay pedidos por preparar',
                ),
                subtitle: toPrepare > 0 ? const Text('Márcalo como listo para llamar a un repartidor.') : null,
                trailing: toPrepare > 0
                    ? TextButton(onPressed: () => onOpenOrders(_Stage.porPreparar), child: const Text('Ver'))
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(panel.products.length == 1
                    ? '1 producto en tu catálogo'
                    : '${panel.products.length} productos en tu catálogo'),
                trailing: TextButton(onPressed: onOpenProducts, child: const Text('Administrar')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tarjetas de números: 3 por fila en pantallas anchas, 2 en el celular.
class _StatGrid extends StatelessWidget {
  final List<Widget> children;

  const _StatGrid({required this.children});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 8.0;
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final child in children) SizedBox(width: width, child: child)],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final String value;
  final String label;
  final StatusStyle style;
  final VoidCallback? onTap;

  const _StatCard({required this.value, required this.label, required this.style, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: style.background,
                child: Icon(style.icon, size: 20, color: style.color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        style: theme.textTheme.titleLarge?.copyWith(color: style.color),
                      ),
                    ),
                    Text(label, style: theme.textTheme.bodySmall, maxLines: 2),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Pedidos ----------

class _OrdersSection extends StatelessWidget {
  final BusinessPanel panel;
  final _Stage stage;
  final ValueChanged<_Stage> onStageChanged;

  const _OrdersSection({required this.panel, required this.stage, required this.onStageChanged});

  static String _emptyText(_Stage stage) => switch (stage) {
        _Stage.porPreparar => 'No hay pedidos por preparar.',
        _Stage.esperandoRepartidor => 'Ningún pedido está esperando repartidor.',
        _Stage.enCamino => 'No hay pedidos en camino.',
        _Stage.terminados => 'Todavía no hay pedidos entregados ni cancelados.',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final orders = stage.ordersOf(panel);

    return Column(
      children: [
        // Filtros por etapa, con su contador. Se desplazan en pantallas angostas.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              for (final option in _Stage.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${option.label} (${option.ordersOf(panel).length})'),
                    selected: option == stage,
                    onSelected: (_) => onStageChanged(option),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: panel.loadOrders,
            child: ResponsiveCenter(
              maxWidth: 720,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 8),
                children: [
                  if (orders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _emptyText(stage),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  for (final order in orders) _ReceivedOrderCard(panel: panel, order: order),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ReceivedOrderCard extends StatelessWidget {
  final BusinessPanel panel;
  final Order order;

  const _ReceivedOrderCard({required this.panel, required this.order});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedStyle = theme.textTheme.bodySmall;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pedido ${order.id}',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                OrderStatusLabel(status: order.status),
              ],
            ),
            const SizedBox(height: 4),
            Text('${order.customerName ?? 'Cliente'} · ${order.date}', style: mutedStyle),
            const SizedBox(height: 12),
            OrderTimeline(order: order),
            const Divider(height: 20),
            for (final item in order.items) Text(item, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            _Detail(icon: Icons.place_outlined, text: order.address ?? '-'),
            if (order.paymentMethod != null)
              _Detail(
                icon: Icons.payments_outlined,
                text: order.changeDue == null
                    ? order.paymentMethod!.label
                    : '${order.paymentMethod!.label} · vuelto S/ ${order.changeDue!.toStringAsFixed(2)}',
              ),
            if (order.isWaitingForCourier)
              _Detail(
                icon: Icons.hourglass_top,
                text: 'Buscando repartidor: todos están ocupados (espera hace '
                    '${order.minutesWaiting(DateTime.now())} min). Se asigna solo al primero que se libere.',
                color: order.waitedTooLong(DateTime.now()) ? theme.colorScheme.error : null,
              ),
            if (order.courierName != null)
              _Detail(
                icon: Icons.delivery_dining,
                text: switch (order.status) {
                  OrderStatus.listo => 'Repartidor: ${order.courierName} (pasará a recogerlo)',
                  OrderStatus.enCamino => 'Repartidor: ${order.courierName} (lo está llevando)',
                  _ => 'Repartidor: ${order.courierName}',
                },
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Total: S/ ${order.total.toStringAsFixed(2)}',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            if (BusinessPanel.nextStatuses(order.status).isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final next in BusinessPanel.nextStatuses(order.status)) _actionButton(context, next),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actionButton(BuildContext context, OrderStatus next) {
    final errorColor = Theme.of(context).colorScheme.error;
    return switch (next) {
      OrderStatus.listo => ElevatedButton.icon(
          onPressed: () => _change(context, next),
          icon: const Icon(Icons.takeout_dining),
          label: const Text('Pedido listo'),
        ),
      OrderStatus.cancelado => TextButton(
          onPressed: () => _cancel(context),
          style: TextButton.styleFrom(foregroundColor: errorColor),
          child: const Text('Cancelar pedido'),
        ),
      // "Recogido" y "Entregado" los marca el repartidor desde su panel.
      OrderStatus.enPreparacion || OrderStatus.enCamino || OrderStatus.entregado => const SizedBox.shrink(),
    };
  }

  Future<void> _cancel(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Cancelar el pedido ${order.id}'),
        content: const Text('El cliente verá el pedido como cancelado. Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Volver')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Cancelar pedido')),
        ],
      ),
    );
    if (confirmed == true && context.mounted) await _change(context, OrderStatus.cancelado);
  }

  Future<void> _change(BuildContext context, OrderStatus next) async {
    final messenger = ScaffoldMessenger.of(context);
    final error = await panel.changeOrderStatus(order, next);

    String message;
    if (error != null) {
      message = error;
    } else if (next == OrderStatus.listo) {
      final courier = panel.orders.firstWhere((o) => o.id == order.id).courierName;
      message = courier == null
          ? 'Pedido ${order.id} listo. Todos los repartidores están ocupados: '
              'se asignará al primero que se libere.'
          : 'Pedido ${order.id} listo. $courier pasará a recogerlo.';
    } else {
      message = 'Pedido ${order.id}: ${next.label.toLowerCase()}.';
    }
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Detail extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color; // para resaltar (por ejemplo, una espera larga)

  const _Detail({required this.icon, required this.text, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color ?? theme.colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: color))),
        ],
      ),
    );
  }
}

// ---------- Productos ----------

class _ProductsSection extends StatelessWidget {
  final BusinessPanel panel;

  const _ProductsSection({required this.panel});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final products = panel.products;

    return ResponsiveCenter(
      maxWidth: 1100,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  products.length == 1 ? '1 producto' : '${products.length} productos',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _openForm(context),
                icon: const Icon(Icons.add),
                label: const Text('Agregar producto'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (products.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Todavía no tienes productos. Agrega el primero para aparecer con tu catálogo en el inicio.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          // Lista en el celular; cuadrícula de 2 o 3 columnas en pantallas anchas.
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 8.0;
              final columns = (constraints.maxWidth / 340).floor().clamp(1, 3);
              final width = (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final product in products)
                    SizedBox(width: width, child: _productCard(context, product)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _productCard(BuildContext context, Product product) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: AppImage(
          path: product.imageUrl,
          width: 48,
          height: 48,
          borderRadius: 8,
          fallbackIcon: Icons.fastfood_outlined,
        ),
        title: Text(product.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          'S/ ${product.price.toStringAsFixed(2)} · máx. ${product.maxPerOrder} por pedido',
          style: theme.textTheme.bodySmall,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Editar ${product.name}',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _openForm(context, product),
            ),
            IconButton(
              tooltip: 'Borrar ${product.name}',
              icon: Icon(Icons.delete_outline, color: theme.colorScheme.error),
              onPressed: () => _delete(context, product),
            ),
          ],
        ),
      ),
    );
  }

  void _openForm(BuildContext context, [Product? product]) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProductFormScreen(panel: panel, product: product)),
    );
  }

  Future<void> _delete(BuildContext context, Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Borrar ${product.name}'),
        content: const Text('Dejará de aparecer en tu catálogo. Los pedidos anteriores no cambian.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Borrar')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final error = await panel.deleteProduct(product.id);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(error ?? '${product.name} fue borrado.')));
  }
}
