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

  /// Entregas pendientes: pedidos en camino con este repartidor.
  List<Order> get activeDeliveries =>
      [for (final order in _assigned) if (order.status == OrderStatus.enCamino) order];

  /// Entregados o cancelados, el más reciente primero.
  List<Order> get history =>
      [for (final order in _assigned) if (order.status != OrderStatus.enCamino) order];

  Future<void> loadOrders() async {
    _assigned = await _orders.ordersOfCourier(courierEmail);
    notifyListeners();
  }

  /// Monto que el repartidor cobra en la puerta: solo en efectivo (el
  /// cliente paga "con" ese billete y se le da el vuelto).
  static double? amountToCollect(Order order) =>
      order.paymentMethod == PaymentMethod.efectivo ? order.total : null;

  /// Devuelve null si se marcó, o un mensaje de error.
  Future<String?> markDelivered(Order order) async {
    if (!isApproved) return 'Tu cuenta de repartidor no está activa';
    if (order.status != OrderStatus.enCamino) return 'Este pedido ya no está en camino';
    try {
      final error = await _orders.markDelivered(courierEmail, order.id);
      if (error != null) return error;
    } on DatabaseException catch (error) {
      return DbErrors.message(error);
    }
    await loadOrders();
    return null;
  }
}
