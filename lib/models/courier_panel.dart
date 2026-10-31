// lib/models/courier_panel.dart

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/app_database.dart';
import '../data/orders_dao.dart';
import 'order.dart';
import 'partner_application.dart';
import 'partner_repository.dart';

/// Panel del repartidor con sesión: los pedidos que le asignaron.
/// Los pedidos se le asignan solos cuando el negocio los envía; él marca
/// "Entregado" al dejarlos. Avisa a la interfaz con notifyListeners().
class CourierPanel extends ChangeNotifier {
  final String courierEmail;
  final PartnerRepository _partners;
  final OrdersDao _orders;
  List<Order> _assigned = const [];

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
    _assigned = await _orders.ordersOfCourier(courierEmail);
    notifyListeners();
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

  /// Devuelve null si se marcó, o un mensaje de error.
  Future<String?> markDelivered(Order order) {
    if (order.status != OrderStatus.enCamino) return Future.value('Este pedido ya no está en camino');
    return _run(() => _orders.markDelivered(courierEmail, order.id));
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
