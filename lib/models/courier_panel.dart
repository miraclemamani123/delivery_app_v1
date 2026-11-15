// lib/models/courier_panel.dart

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/app_database.dart';
import '../data/orders_dao.dart';
import '../services/location_service.dart';
import 'geo_point.dart';
import 'order.dart';
import 'partner_application.dart';
import 'partner_repository.dart';

/// Panel del repartidor con sesión: los pedidos que le asignaron.
/// Los pedidos se le asignan solos cuando el negocio los envía; él marca
/// "Entregado" al dejarlos. Avisa a la interfaz con notifyListeners().
///
/// Mientras lleva pedidos en camino y el panel está abierto, guarda su
/// posición real (GPS) en esos pedidos para que el cliente lo siga
/// (Fase 6). Sin GPS o sin permiso, el cliente ve la posición estimada.
class CourierPanel extends ChangeNotifier {
  final String courierEmail;
  final PartnerRepository _partners;
  final OrdersDao _orders;
  List<Order> _assigned = const [];

  StreamSubscription<GeoPoint>? _tracking;
  bool _disposed = false;

  /// Última posición del GPS mientras se sigue la entrega (null sin GPS).
  ({GeoPoint point, DateTime at})? _lastPosition;
  ({GeoPoint point, DateTime at})? get lastPosition => _lastPosition;

  /// true mientras el GPS está mandando su posición al pedido.
  bool get isTracking => _tracking != null;

  CourierPanel(AppDatabase database, this._partners, {required this.courierEmail})
      : _orders = OrdersDao(database);

  CourierApplication? get courier {
    final application = _partners.applicationOf(courierEmail);
    return application is CourierApplication ? application : null;
  }

  /// Solo un repartidor aprobado usa el panel.
  bool get isApproved => courier?.status == ApplicationStatus.aprobado;

  /// Botón "Disponible": solo los disponibles reciben pedidos nuevos.
  bool get isAvailable => courier?.available ?? false;

  /// Se pone disponible (recibe los pedidos en cola) o no disponible
  /// (termina los que ya tiene). Devuelve null, o un mensaje de error.
  Future<String?> setAvailable(bool available) async {
    if (!isApproved) return 'Tu cuenta de repartidor no está activa';
    final error = await _partners.setCourierAvailable(courierEmail, available);
    if (error != null) return error;
    await loadOrders();
    return null;
  }

  /// Por recoger: listos en el negocio, esperando a este repartidor.
  List<Order> get toPickUp =>
      [for (final order in _assigned) if (order.status == OrderStatus.listo) order];

  /// En camino: ya los recogió y falta entregarlos.
  List<Order> get activeDeliveries =>
      [for (final order in _assigned) if (order.status == OrderStatus.enCamino) order];

  /// Entregados o cancelados, el más reciente primero.
  List<Order> get history => [
        for (final order in _assigned)
          if (order.status == OrderStatus.entregado || order.status == OrderStatus.cancelado) order,
      ];

  Future<void> loadOrders() async {
    final orders = await _orders.ordersOfCourier(courierEmail);
    if (_disposed) return;
    _assigned = orders;
    notifyListeners();
    await _syncTracking();
  }

  /// Empieza a seguir la posición si lleva algo en camino (y hay permiso; no
  /// pregunta: el permiso se pide en "Disponible"). La detiene cuando ya no
  /// lleva nada: al entregar o si el pedido se cancela.
  Future<void> _syncTracking() async {
    if (activeDeliveries.isEmpty) {
      await _stopTracking();
      return;
    }
    if (_tracking != null) return;
    if (!await LocationService.hasPermission()) return;
    // Mientras se revisaba el permiso pudo cerrarse el panel o terminar la entrega.
    if (_disposed || _tracking != null || activeDeliveries.isEmpty) return;

    final stream = LocationService.positionStream();
    if (stream == null) return;
    _tracking = stream.listen(
      _savePosition,
      onError: (Object error) {
        // GPS apagado a mitad de camino, permiso quitado, etc.: se sigue
        // con la posición estimada.
        debugPrint('CourierPanel: el GPS dejó de responder: $error');
        _stopTracking();
      },
      cancelOnError: true,
    );
    notifyListeners();
  }

  Future<void> _savePosition(GeoPoint point) async {
    if (_disposed) return;
    _lastPosition = (point: point, at: DateTime.now());
    notifyListeners();
    try {
      await _orders.saveCourierLocation(courierEmail, point);
    } on DatabaseException catch (error) {
      // No se pudo guardar esta posición: se intenta con la siguiente.
      debugPrint('CourierPanel: no se guardó la posición: $error');
    }
  }

  Future<void> _stopTracking() async {
    final tracking = _tracking;
    if (tracking == null) return;
    _tracking = null;
    _lastPosition = null;
    await tracking.cancel();
    if (!_disposed) notifyListeners();
  }

  /// Al cerrar el panel (o cerrar sesión) se deja de usar el GPS.
  @override
  void dispose() {
    _disposed = true;
    _tracking?.cancel();
    _tracking = null;
    super.dispose();
  }

  /// Monto que el repartidor cobra en la puerta: solo en efectivo (el
  /// cliente paga "con" ese billete y se le da el vuelto).
  static double? amountToCollect(Order order) =>
      order.paymentMethod == PaymentMethod.efectivo ? order.total : null;

  /// Lo recogió en el negocio: pasa a "en camino".
  /// Devuelve null si se marcó, o un mensaje de error.
  Future<String?> markPickedUp(Order order) {
    if (order.status != OrderStatus.listo) return Future.value('Este pedido ya no está esperando que lo recojas');
    return _run(() => _orders.markPickedUp(courierEmail, order.id));
  }

  /// Lo entregó, con su evidencia: [photoPath] (relativa a la carpeta de la
  /// app, ver DeliveryPhotoService) y [location] del GPS, si hay.
  /// Devuelve null si se marcó, o un mensaje de error.
  Future<String?> markDelivered(Order order, {String? photoPath, GeoPoint? location}) {
    if (order.status != OrderStatus.enCamino) return Future.value('Este pedido ya no está en camino');
    return _run(() => _orders.markDelivered(courierEmail, order.id, photoPath: photoPath, location: location));
  }

  Future<String?> _run(Future<String?> Function() change) async {
    if (!isApproved) return 'Tu cuenta de repartidor no está activa';
    try {
      final error = await change();
      if (error != null) return error;
    } on DatabaseException catch (error) {
      return DbErrors.message(error);
    }
    await loadOrders();
    return null;
  }
}
