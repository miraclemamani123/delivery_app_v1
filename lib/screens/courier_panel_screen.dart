// lib/screens/courier_panel_screen.dart

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import '../core/constants/app_limits.dart';
import '../core/theme/app_theme.dart';
import '../models/courier_panel.dart';
import '../models/delivery_simulation.dart';
import '../models/geo_point.dart';
import '../models/order.dart';
import '../models/user.dart';
import '../services/battery_service.dart';
import '../services/delivery_photo_service.dart';
import '../services/location_service.dart';
import '../widgets/account_menu_button.dart';
import '../widgets/app_map.dart';
import '../widgets/app_state_scope.dart';
import '../widgets/partner_scope.dart';
import '../widgets/order_timeline.dart';
import '../widgets/responsive_center.dart';
import '../widgets/role_guard.dart';
import '../widgets/session_scope.dart';
import 'orders_screen.dart';
import 'partner_status_screen.dart';

/// Panel del repartidor: botón "Disponible" y pestañas Por recoger, En
/// camino e Historial. Solo el rol repartidor, y solo si su cuenta está aprobada.
class CourierPanelScreen extends StatelessWidget {
  const CourierPanelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleGuard(
      allowed: {UserRole.repartidor},
      child: _CourierPanelView(),
    );
  }
}

class _CourierPanelView extends StatefulWidget {
  const _CourierPanelView();

  @override
  State<_CourierPanelView> createState() => _CourierPanelViewState();
}

class _CourierPanelViewState extends State<_CourierPanelView> {
  late final CourierPanel _panel;

  @override
  void initState() {
    super.initState();
    _panel = CourierPanel(
      AppStateScope.read(context).database,
      PartnerScope.read(context),
      courierEmail: SessionScope.read(context).currentUser!.email,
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
    // Se reconstruye si el super admin suspende al repartidor.
    PartnerScope.of(context);
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    if (!_panel.isApproved) {
      return Scaffold(
        appBar: AppBar(title: const Text('Mis entregas')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Tu cuenta de repartidor no está activa. Revisa el estado de tu solicitud en "Mi solicitud".',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: _panel,
      builder: (context, _) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Mis entregas'),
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
                tooltip: 'Actualizar entregas',
                icon: const Icon(Icons.refresh),
                onPressed: _panel.loadOrders,
              ),
              // Es el inicio del repartidor: sin "atrás", con su menú de cuenta.
              if (!Navigator.canPop(context)) const AccountMenuButton(),
            ],
            bottom: TabBar(
              // Sobre el AppBar verde, las pestañas usan el color de texto del AppBar.
              labelColor: onPrimary,
              unselectedLabelColor: onPrimary.withValues(alpha: 0.92),
              indicatorColor: onPrimary,
              tabs: [
                _CountTab(icon: Icons.storefront, text: 'Por recoger', count: _panel.toPickUp.length),
                _CountTab(icon: Icons.delivery_dining, text: 'En camino', count: _panel.activeDeliveries.length),
                const Tab(icon: Icon(Icons.history), text: 'Historial'),
              ],
            ),
          ),
          body: Column(
            children: [
              _AvailabilityBar(panel: _panel),
              Expanded(
                child: TabBarView(
                  children: [
                    _DeliveriesList(
                      panel: _panel,
                      orders: _panel.toPickUp,
                      emptyText: 'Nada por recoger. Cuando un negocio marque un pedido como listo, '
                          'te aparecerá aquí.',
                    ),
                    _DeliveriesList(
                      panel: _panel,
                      orders: _panel.activeDeliveries,
                      emptyText: 'No llevas pedidos ahora. Al recoger uno en el negocio, pasa aquí.',
                    ),
                    _DeliveriesList(
                      panel: _panel,
                      orders: _panel.history,
                      emptyText: 'Todavía no tienes entregas terminadas.',
                    ),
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

/// Botón "Disponible": solo los repartidores disponibles reciben pedidos
/// nuevos (como máximo AppLimits.maxActiveOrdersPerCourier a la vez).
/// Debajo, el nivel de batería del celular (solo donde el sistema lo informa).
class _AvailabilityBar extends StatefulWidget {
  final CourierPanel panel;

  const _AvailabilityBar({required this.panel});

  @override
  State<_AvailabilityBar> createState() => _AvailabilityBarState();
}

class _AvailabilityBarState extends State<_AvailabilityBar> {
  /// null: la plataforma no informa la batería (escritorio, pruebas) y no se muestra.
  int? _battery;

  @override
  void initState() {
    super.initState();
    _readBattery();
  }

  Future<int?> _readBattery() async {
    final level = await BatteryService.batteryLevel();
    if (mounted) setState(() => _battery = level);
    return level;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final panel = widget.panel;
    final available = panel.isAvailable;
    final carrying = panel.toPickUp.length + panel.activeDeliveries.length;
    final battery = _battery;

    return Material(
      color: available ? theme.colorScheme.primaryContainer : theme.colorScheme.surfaceContainerHighest,
      child: ResponsiveCenter(
        maxWidth: 720,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              value: available,
              onChanged: (value) => _change(context, value),
              secondary: Icon(available ? Icons.toggle_on : Icons.do_not_disturb_on_outlined),
              title: Text(
                available ? 'Disponible' : 'No disponible',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                available
                    ? 'Recibes pedidos nuevos. Llevas $carrying de ${AppLimits.maxActiveOrdersPerCourier} a la vez.'
                    : 'No recibes pedidos nuevos. Termina los que ya tienes.',
              ),
            ),
            if (battery != null) _BatteryRow(level: battery),
          ],
        ),
      ),
    );
  }

  Future<void> _change(BuildContext context, bool available) async {
    final messenger = ScaffoldMessenger.of(context);
    // El permiso de ubicación se pide aquí (no al abrir la app). Sin
    // permiso igual se pone disponible y el cliente ve la posición estimada.
    final location = available
        ? await LocationService.ensurePermission(context, purpose: 'que el cliente vea por dónde va su pedido')
        : LocationAccess.unsupported;
    final locationNote = LocationService.message(location);

    final error = await widget.panel.setAvailable(available);
    // Al ponerse disponible se vuelve a leer la batería: si está baja, se
    // avisa (sin impedirle trabajar).
    final battery = available && error == null ? await _readBattery() : null;
    final lowBattery = battery != null && battery < AppLimits.lowBatteryPercent;

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      duration: Duration(seconds: lowBattery ? 6 : 4),
      content: Text(error ??
          (available
              ? lowBattery
                  ? 'Estás disponible, pero tu batería está en $battery %. '
                      'Carga el celular para no quedarte sin batería a mitad de una entrega.'
                  : 'Estás disponible: te llegarán los pedidos que esperan repartidor.'
              : 'Ya no recibirás pedidos nuevos.') +
          (error == null && locationNote != null
              ? ' $locationNote El cliente verá una posición estimada.'
              : '')),
    ));
  }
}

/// "Batería: 54 %", en naranja si está por debajo de AppLimits.lowBatteryPercent.
class _BatteryRow extends StatelessWidget {
  final int level;

  const _BatteryRow({required this.level});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final low = level < AppLimits.lowBatteryPercent;
    final color = low ? AppColors.secondaryText : theme.colorScheme.onSurfaceVariant;
    final icon = low
        ? Icons.battery_alert
        : level >= 90
            ? Icons.battery_full
            : Icons.battery_std;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              low ? 'Batería: $level % · baja, carga tu celular' : 'Batería: $level %',
              style: theme.textTheme.bodySmall?.copyWith(
                color: color,
                fontWeight: low ? FontWeight.bold : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliveriesList extends StatelessWidget {
  final CourierPanel panel;
  final List<Order> orders;
  final String emptyText;

  const _DeliveriesList({required this.panel, required this.orders, required this.emptyText});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
                  emptyText,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            for (final order in orders) _DeliveryCard(panel: panel, order: order),
          ],
        ),
      ),
    );
  }
}

class _DeliveryCard extends StatelessWidget {
  final CourierPanel panel;
  final Order order;

  const _DeliveryCard({required this.panel, required this.order});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final toCollect = CourierPanel.amountToCollect(order);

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
            Text(order.date, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            OrderTimeline(order: order),
            const Divider(height: 20),
            _Step(
              icon: Icons.storefront,
              title: 'Recoge en ${order.businessName}',
              text: order.businessAddress ?? '-',
            ),
            const SizedBox(height: 8),
            _Step(
              icon: Icons.place_outlined,
              title: 'Entrega a ${order.customerName ?? 'el cliente'}',
              text: order.address ?? '-',
            ),
            const SizedBox(height: 8),
            for (final item in order.items) Text(item, style: theme.textTheme.bodyMedium),
            // Mapa mientras la entrega está en curso: primero el negocio y,
            // al recogerlo, la casa del cliente.
            if (order.status == OrderStatus.listo || order.status == OrderStatus.enCamino) ...[
              const SizedBox(height: 12),
              _DeliveryMap(order: order, panel: panel),
            ],
            const SizedBox(height: 8),
            // Lo más importante en la puerta: si hay que cobrar o no.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (toCollect != null ? AppColors.secondary : AppColors.primary).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _paymentNote(order, toCollect),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: toCollect != null ? AppColors.secondaryText : AppColors.primary,
                ),
              ),
            ),
            if (order.status == OrderStatus.listo) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton.icon(
                  onPressed: () => _markPickedUp(context),
                  icon: const Icon(Icons.shopping_bag_outlined),
                  label: const Text('Marcar recogido'),
                ),
              ),
            ],
            if (order.status == OrderStatus.enCamino) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton.icon(
                  onPressed: () => _markDelivered(context),
                  icon: const Icon(Icons.check),
                  label: const Text('Marcar entregado'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Qué hacer con el pago en la puerta (o qué pasó, si ya terminó).
  static String _paymentNote(Order order, double? toCollect) {
    final change = order.changeDue != null && order.changeDue! > 0
        ? ' · vuelto S/ ${order.changeDue!.toStringAsFixed(2)}'
        : '';
    return switch (order.status) {
      OrderStatus.cancelado => 'Pedido cancelado: no se cobró.',
      OrderStatus.entregado => toCollect != null
          ? 'Cobrado S/ ${toCollect.toStringAsFixed(2)} en efectivo$change'
          : 'Pagado con ${order.paymentMethod?.label ?? '-'}',
      _ => toCollect != null
          ? 'Cobrar S/ ${toCollect.toStringAsFixed(2)} en efectivo${change.replaceFirst('vuelto', 'llevar vuelto')}'
          : 'Ya pagado (${order.paymentMethod?.label ?? '-'}). No cobres nada.',
    };
  }

  Future<void> _markPickedUp(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Recoger el pedido ${order.id}'),
        content: Text('¿Ya recogiste el pedido en ${order.businessName}? Pasará a "En camino".'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Todavía no')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Sí, lo recogí')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    final error = await panel.markPickedUp(order);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(error ?? 'Pedido ${order.id} recogido. Ahora va en camino.')));
  }

  Future<void> _markDelivered(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Entregar el pedido ${order.id}'),
        content: Text(
          CourierPanel.amountToCollect(order) != null
              ? '¿Ya entregaste el pedido y cobraste S/ ${order.total.toStringAsFixed(2)}?'
              : '¿Ya entregaste el pedido al cliente?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Todavía no')),
          ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Sí, entregado')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    void say(String text) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(text)));
    }

    // 1. Foto de evidencia: con la cámara; donde no hay (o falla), elegir un
    //    archivo o entregar sin foto. Si cancela, NO se marca entregado.
    String? source;
    var cameraFailed = false;
    if (DeliveryPhotoService.hasCamera) {
      final photo = await DeliveryPhotoService.takePhoto();
      switch (photo.status) {
        case PhotoStatus.taken:
          source = photo.path;
        case PhotoStatus.cancelled:
          say('No se marcó como entregado: falta la foto de evidencia. '
              'Toca "Marcar entregado" otra vez para tomarla.');
          return;
        case PhotoStatus.failed:
          cameraFailed = true;
      }
    }
    if (source == null) {
      if (!context.mounted) return;
      final choice = await _askNoCamera(context, cameraFailed: cameraFailed);
      if (choice == null) {
        say('No se marcó como entregado.');
        return;
      }
      if (choice == _NoCameraChoice.pickFile) {
        final file = await DeliveryPhotoService.pickImageFile();
        if (file.status != PhotoStatus.taken) {
          say(file.status == PhotoStatus.cancelled
              ? 'No se marcó como entregado: no elegiste una imagen.'
              : 'No se pudo abrir el selector de imágenes. No se marcó como entregado.');
          return;
        }
        source = file.path;
      }
    }
    if (!context.mounted) return;
    final database = AppStateScope.read(context).database;

    // 2. Dónde se entregó: solo si ya hay permiso (no se pregunta aquí).
    final location = await LocationService.hasPermission() ? await LocationService.currentPosition() : null;

    // 3. Copia de la foto en la carpeta de la app y, en una transacción,
    //    "entregado" + evidencia. Si algo falla, se borra la copia.
    String? photoPath;
    if (source != null) {
      try {
        photoPath = await DeliveryPhotoService.saveCopy(database, source, order.id);
      } on FileSystemException {
        say('No se pudo guardar la foto. No se marcó como entregado; inténtalo otra vez.');
        return;
      }
    }
    final error = await panel.markDelivered(order, photoPath: photoPath, location: location);
    if (error != null && photoPath != null) await DeliveryPhotoService.deleteCopy(database, photoPath);

    say(error ??
        'Pedido ${order.id} entregado${photoPath != null ? ' con foto de evidencia' : ' sin foto'}'
            '${location != null ? ' y ubicación' : ''}. ¡Buen trabajo!');
  }

  /// Sin cámara (Windows, Linux) o si la cámara falló: elegir una imagen
  /// desde un archivo o entregar sin foto. null = cancelar.
  static Future<_NoCameraChoice?> _askNoCamera(BuildContext context, {required bool cameraFailed}) =>
      showDialog<_NoCameraChoice>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.no_photography_outlined),
          title: Text(cameraFailed ? 'No se pudo abrir la cámara' : 'Este equipo no tiene cámara'),
          content: const Text('Puedes elegir una foto de la entrega desde un archivo o entregar sin foto.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancelar')),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, _NoCameraChoice.withoutPhoto),
              child: const Text('Entregar sin foto'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, _NoCameraChoice.pickFile),
              child: const Text('Elegir imagen'),
            ),
          ],
        ),
      );
}

enum _NoCameraChoice { pickFile, withoutPhoto }

class _Step extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _Step({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              Text(text, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

/// Pestaña con un contador (se oculta en 0).
class _CountTab extends StatelessWidget {
  final IconData icon;
  final String text;
  final int count;

  const _CountTab({required this.icon, required this.text, required this.count});

  @override
  Widget build(BuildContext context) {
    return Tab(
      icon: Icon(icon),
      child: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        offset: const Offset(14, -4),
        child: Text(text),
      ),
    );
  }
}

/// Mapa de la entrega para el repartidor.
/// - Por recoger: el negocio ("Ve a recoger").
/// - En camino: el punto de entrega, el recorrido y su posición: la real del
///   GPS si la está compartiendo; si no, la estimada, que se mueve cada segundo.
class _DeliveryMap extends StatefulWidget {
  final Order order;
  final CourierPanel panel;

  const _DeliveryMap({required this.order, required this.panel});

  @override
  State<_DeliveryMap> createState() => _DeliveryMapState();
}

class _DeliveryMapState extends State<_DeliveryMap> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    if (widget.order.status == OrderStatus.enCamino) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = widget.order;
    final business = order.businessLocation ?? GeoPoints.quillabamba;
    final home = order.deliveryLocation;
    final onTheWay = order.status == OrderStatus.enCamino;
    // Su última posición del GPS (más nueva que la guardada en el pedido).
    final live = widget.panel.lastPosition;
    final simulation = DeliverySimulation.courierPosition(
      live == null ? order : order.withCourierLocation(live.point, live.at),
      DateTime.now(),
    );

    final title = !onTheWay
        ? 'Ve a recoger a ${order.businessName}'
        : simulation != null && simulation.progress >= 1
            ? 'Llegaste al punto de entrega'
            : 'Ve a entregar · faltan ~${(simulation?.remaining.inSeconds ?? 0) ~/ 60 + 1} min';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(onTheWay ? Icons.navigation_outlined : Icons.storefront, size: 18, color: AppColors.primary),
            const SizedBox(width: 6),
            Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
          ],
        ),
        const SizedBox(height: 6),
        AppMap(
          height: 200,
          markers: [
            MapMarkers.business(business, order.businessName),
            if (onTheWay && home != null)
              MapMarkers.customer(home, 'Entregar a ${order.customerName ?? 'el cliente'}'),
            if (simulation != null) MapMarkers.courier(simulation.position, 'Tú'),
          ],
          route: onTheWay && home != null ? [business, home] : const [],
        ),
        if (onTheWay)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(
                  widget.panel.isTracking ? Icons.gps_fixed : Icons.gps_off,
                  size: 16,
                  color: widget.panel.isTracking ? AppColors.primary : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    widget.panel.isTracking
                        ? 'Compartiendo tu ubicación (GPS) mientras este panel está abierto.'
                        : 'Sin GPS: el cliente ve una posición estimada.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        if (onTheWay && home == null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Este pedido no tiene punto de entrega en el mapa: usa la dirección.',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
