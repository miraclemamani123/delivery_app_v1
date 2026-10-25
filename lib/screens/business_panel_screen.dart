// lib/screens/business_panel_screen.dart

import 'package:flutter/material.dart';
import '../models/business_panel.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../models/user.dart';
import '../widgets/app_image.dart';
import '../widgets/app_state_scope.dart';
import '../widgets/partner_scope.dart';
import '../widgets/order_timeline.dart';
import '../widgets/responsive_center.dart';
import '../widgets/role_guard.dart';
import '../widgets/session_scope.dart';
import 'orders_screen.dart';
import 'product_form_screen.dart';

/// Panel del negocio: pestañas Pedidos (recibidos) y Productos (catálogo).
/// Solo el rol negocio, y solo si su negocio está aprobado.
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

class _BusinessPanelView extends StatefulWidget {
  const _BusinessPanelView();

  @override
  State<_BusinessPanelView> createState() => _BusinessPanelViewState();
}

class _BusinessPanelViewState extends State<_BusinessPanelView> {
  late final BusinessPanel _panel;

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

  @override
  Widget build(BuildContext context) {
    // Se reconstruye si cambian los productos o el estado del negocio.
    PartnerScope.of(context);
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    if (!_panel.isApproved) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mi negocio')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Tu negocio no está activo. Revisa el estado de tu solicitud en "Mi negocio".',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: _panel,
      builder: (context, _) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_panel.business!.name),
            bottom: TabBar(
              // Sobre el AppBar verde, las pestañas usan el color de texto del AppBar.
              labelColor: onPrimary,
              unselectedLabelColor: onPrimary.withValues(alpha: 0.92),
              indicatorColor: onPrimary,
              tabs: [
                Tab(
                  icon: const Icon(Icons.receipt_long_outlined),
                  child: Badge(
                    isLabelVisible: _panel.activeOrders.isNotEmpty,
                    label: Text('${_panel.activeOrders.length}'),
                    offset: const Offset(14, -4),
                    child: const Text('Pedidos'),
                  ),
                ),
                const Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Productos'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _OrdersTab(panel: _panel),
              _ProductsTab(panel: _panel),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Pedidos ----------

class _OrdersTab extends StatelessWidget {
  final BusinessPanel panel;

  const _OrdersTab({required this.panel});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final orders = panel.orders;

    return RefreshIndicator(
      onRefresh: panel.loadOrders,
      child: ResponsiveCenter(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            if (orders.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Todavía no recibes pedidos.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            for (final order in orders) _ReceivedOrderCard(panel: panel, order: order),
          ],
        ),
      ),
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
      message = 'Pedido ${order.id} listo. $courier pasará a recogerlo.';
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

  const _Detail({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}

// ---------- Productos ----------

class _ProductsTab extends StatelessWidget {
  final BusinessPanel panel;

  const _ProductsTab({required this.panel});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final products = panel.products;

    return ResponsiveCenter(
      maxWidth: 720,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: ElevatedButton.icon(
              onPressed: () => _openForm(context),
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
              icon: const Icon(Icons.add),
              label: const Text('Agregar producto'),
            ),
          ),
          if (products.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Todavía no tienes productos. Agrega el primero para aparecer con tu catálogo en el inicio.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          for (final product in products)
            Card(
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
            ),
        ],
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
