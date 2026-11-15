// lib/screens/order_tracking_screen.dart

import 'dart:async';

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/delivery_simulation.dart';
import '../models/geo_point.dart';
import '../models/order.dart';
import '../widgets/app_map.dart';
import '../widgets/order_timeline.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';

/// "Seguir mi pedido": el cliente ve en el mapa el negocio, su punto de
/// entrega y, cuando el repartidor lo recogió, al repartidor en camino:
/// su posición real (GPS) si es reciente, o la estimada
/// (ver DeliverySimulation.courierPosition).
class OrderTrackingScreen extends StatefulWidget {
  final String orderId;

  const OrderTrackingScreen({super.key, required this.orderId});

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> {
  // Mueve al repartidor en el mapa cada segundo mientras está en camino.
  Timer? _ticker;
  int _seconds = 0;

  /// Cada cuánto se vuelve a leer el pedido (posición real del repartidor).
  static const int reloadEverySeconds = 10;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _order?.status != OrderStatus.enCamino) return;
      _seconds++;
      if (_seconds % reloadEverySeconds == 0) {
        SessionScope.read(context).reloadOrders();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Order? get _order {
    for (final order in SessionScope.read(context).currentUserOrders) {
      if (order.id == widget.orderId) return order;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = SessionScope.of(context);
    final order = _order;
    final courier = order == null ? null : DeliverySimulation.courierPosition(order, DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: Text('Pedido ${widget.orderId}'),
        actions: [
          IconButton(tooltip: 'Actualizar estado', icon: const Icon(Icons.refresh), onPressed: session.reloadOrders),
        ],
      ),
      body: order == null
          ? const Center(child: Text('No se encontró el pedido.'))
          : RefreshIndicator(
              onRefresh: session.reloadOrders,
              child: ResponsiveCenter(
                maxWidth: 720,
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _StatusHeader(order: order, simulation: courier),
                    const SizedBox(height: 12),
                    if (order.deliveryLocation == null)
                      Text(
                        'Este pedido no tiene punto de entrega en el mapa.',
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      )
                    else ...[
                      _TrackingMap(order: order, courier: courier),
                      const SizedBox(height: 8),
                      const _Legend(),
                      const SizedBox(height: 4),
                      if (courier != null) _PositionSource(order: order, courier: courier),
                      Text(
                        courier?.isReal == true
                            ? 'La posición llega del GPS del celular del repartidor. '
                                'El recorrido dibujado es aproximado, en línea recta.'
                            : 'Ubicación del repartidor simulada para la demostración (sin GPS del repartidor). '
                                'El recorrido es aproximado, en línea recta.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: OrderTimeline(order: order),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// Qué está pasando con el pedido, en una frase.
class _StatusHeader extends StatelessWidget {
  final Order order;
  final CourierPosition? simulation;

  const _StatusHeader({required this.order, required this.simulation});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final courier = order.courierName ?? 'El repartidor';
    final remaining = simulation?.remaining;
    final minutes = remaining == null ? 0 : (remaining.inSeconds / 60).ceil();

    final (title, subtitle) = switch (order.status) {
      OrderStatus.enPreparacion => ('Se está preparando', '${order.businessName} está preparando tu pedido.'),
      OrderStatus.listo when order.isWaitingForCourier => (
          'Buscando repartidor',
          'Tu pedido está listo. Todos los repartidores están ocupados: se asigna al primero que se libere.',
        ),
      OrderStatus.listo => ('Listo para recoger', '$courier va al negocio a recogerlo.'),
      OrderStatus.enCamino =>
        simulation != null && simulation!.progress >= 1
            ? ('Está llegando', '$courier está llegando a tu dirección.')
            : ('En camino', '$courier lleva tu pedido · llega en ~${minutes < 1 ? 1 : minutes} min'),
      OrderStatus.entregado => ('Entregado', 'Tu pedido fue entregado. ¡Buen provecho!'),
      OrderStatus.cancelado => ('Cancelado', 'Este pedido fue cancelado.'),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        title: Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
      ),
    );
  }
}

/// "Ubicación en tiempo real (GPS)" o "Posición estimada".
class _PositionSource extends StatelessWidget {
  final Order order;
  final CourierPosition courier;

  const _PositionSource({required this.order, required this.courier});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final real = courier.isReal;
    final at = order.courierLocationAt;
    final seconds = at == null ? 0 : DateTime.now().difference(at).inSeconds;
    final age = seconds < 60 ? 'hace ${seconds < 0 ? 0 : seconds} s' : 'hace ${seconds ~/ 60} min';
    final color = real ? AppColors.primary : theme.colorScheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(real ? Icons.gps_fixed : Icons.route_outlined, size: 18, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              real ? 'Ubicación en tiempo real (GPS) · actualizada $age' : 'Posición estimada',
              style: theme.textTheme.titleSmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackingMap extends StatelessWidget {
  final Order order;
  final CourierPosition? courier;

  const _TrackingMap({required this.order, required this.courier});

  @override
  Widget build(BuildContext context) {
    final business = order.businessLocation ?? GeoPoints.quillabamba;
    final home = order.deliveryLocation!;
    final simulation = courier;

    return AppMap(
      height: 280,
      markers: [
        MapMarkers.business(business, order.businessName),
        MapMarkers.customer(home, 'Tu dirección'),
        if (simulation != null) MapMarkers.courier(simulation.position, order.courierName ?? 'Repartidor'),
      ],
      // El recorrido se dibuja cuando ya va en camino.
      route: order.status == OrderStatus.enCamino ? [business, home] : const [],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget item(AppMapMarker marker, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 9,
          backgroundColor: marker.color,
          child: Icon(marker.icon, size: 12, color: theme.colorScheme.onPrimary),
        ),
        const SizedBox(width: 4),
        Text(text, style: theme.textTheme.bodySmall),
      ],
    );
    const here = GeoPoints.quillabamba;
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        item(MapMarkers.business(here, ''), 'Negocio'),
        item(MapMarkers.customer(here), 'Tu dirección'),
        item(MapMarkers.courier(here, ''), 'Repartidor'),
      ],
    );
  }
}
