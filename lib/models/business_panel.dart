// lib/models/business_panel.dart

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../core/constants/app_limits.dart';
import '../data/app_database.dart';
import '../data/catalog_dao.dart';
import '../data/orders_dao.dart';
import 'business.dart';
import 'order.dart';
import 'partner_application.dart';
import 'partner_repository.dart';
import 'product.dart';

/// Panel del negocio con sesión: sus productos y los pedidos que recibe.
/// Los productos se leen de PartnerRepository (los mismos del Home); los
/// pedidos se leen de la base. Avisa a la interfaz con notifyListeners().
class BusinessPanel extends ChangeNotifier {
  final String ownerEmail;
  final PartnerRepository _partners;
  final CatalogDao _catalog;
  final OrdersDao _orders;
  List<Order> _receivedOrders = const [];

  BusinessPanel(AppDatabase database, this._partners, {required this.ownerEmail})
      : _catalog = CatalogDao(database),
        _orders = OrdersDao(database);

  /// Ficha del negocio (null si el usuario no tiene negocio).
  Business? get business {
    final application = _partners.applicationOf(ownerEmail);
    return application is BusinessApplication ? application.business : null;
  }

  /// Solo un negocio aprobado usa el panel.
  bool get isApproved => _partners.applicationOf(ownerEmail)?.status == ApplicationStatus.aprobado;

  List<Product> get products => business?.products ?? const [];

  /// Pedidos recibidos, el más reciente primero.
  List<Order> get orders => List.unmodifiable(_receivedOrders);

  /// Pedidos por preparar: los que el negocio tiene que atender ya.
  List<Order> get activeOrders => ordersWith(OrderStatus.enPreparacion);

  List<Order> ordersWith(OrderStatus status) =>
      [for (final order in _receivedOrders) if (order.status == status) order];

  /// Listos para recoger; primero los que llevan más tiempo esperando
  /// repartidor en cola.
  List<Order> readyOrders({DateTime? now}) {
    final time = now ?? DateTime.now();
    return ordersWith(OrderStatus.listo)
      ..sort((a, b) => b.minutesWaiting(time).compareTo(a.minutesWaiting(time)));
  }

  /// En cola desde hace AppLimits.maxQueueWaitMinutes minutos o más.
  List<Order> ordersWaitingTooLong({DateTime? now}) =>
      [for (final order in _receivedOrders) if (order.waitedTooLong(now ?? DateTime.now())) order];

  /// Entregados o cancelados.
  List<Order> get finishedOrders => [
        for (final order in _receivedOrders)
          if (order.status == OrderStatus.entregado || order.status == OrderStatus.cancelado) order,
      ];

  // ---------- Resumen del día ----------

  /// Pedidos de hoy que no se cancelaron.
  List<Order> todayOrders({DateTime? now}) {
    final today = _displayDate(now ?? DateTime.now());
    return [
      for (final order in _receivedOrders)
        if (order.date == today && order.status != OrderStatus.cancelado) order,
    ];
  }

  /// Ventas de hoy en S/ (pedidos no cancelados, con su envío).
  double todaySales({DateTime? now}) => todayOrders(now: now).fold(0, (sum, order) => sum + order.total);

  int deliveredToday({DateTime? now}) =>
      todayOrders(now: now).where((order) => order.status == OrderStatus.entregado).length;

  static String _displayDate(DateTime date) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year}';
  }

  Future<void> loadOrders() async {
    _receivedOrders = await _orders.ordersOfBusiness(ownerEmail);
    notifyListeners();
  }

  // ---------- Productos ----------
  // Devuelven null si se guardó, o un mensaje de error.

  Future<String?> addProduct(ProductDraft draft) =>
      _saveProduct(() async {
        await _catalog.addProduct(ownerEmail, draft);
        return true;
      }, draft);

  Future<String?> updateProduct(String productId, ProductDraft draft) =>
      _saveProduct(() => _catalog.updateProduct(ownerEmail, productId, draft), draft);

  Future<String?> deleteProduct(String productId) =>
      _saveProduct(() => _catalog.deleteProduct(ownerEmail, productId), null);

  Future<String?> _saveProduct(Future<bool> Function() save, ProductDraft? draft) async {
    if (!isApproved) return 'Tu negocio no está activo';
    if (draft != null) {
      final error = validateProduct(draft);
      if (error != null) return error;
    }
    try {
      if (!await save()) return 'No se encontró el producto';
    } on DatabaseException catch (error) {
      return DbErrors.message(error);
    }
    // El Home, el detalle del negocio y el panel leen la misma copia.
    await _partners.load();
    return null;
  }

  /// Revisión en la app (la base vuelve a revisar con sus CHECK).
  static String? validateProduct(ProductDraft draft) {
    if (draft.name.trim().isEmpty) return 'Escribe el nombre del producto';
    if (draft.description.trim().isEmpty) return 'Escribe una descripción';
    if (draft.price <= 0) return 'El precio debe ser mayor que S/ 0.00';
    if (draft.maxPerOrder < 1 || draft.maxPerOrder > AppLimits.maxPerOrder) {
      return 'El máximo por pedido va de 1 a ${AppLimits.maxPerOrder}';
    }
    return null;
  }

  // ---------- Pedidos ----------
  // en preparación → listo (se asigna repartidor o espera en cola) o cancelado;
  // listo → cancelado (mientras no lo recojan). "Recogido" y "Entregado" los
  // marca solo el repartidor (CourierPanel).

  /// Siguientes estados que puede elegir el negocio, para mostrar los botones.
  static List<OrderStatus> nextStatuses(OrderStatus status) => switch (status) {
        OrderStatus.enPreparacion => const [OrderStatus.listo, OrderStatus.cancelado],
        OrderStatus.listo => const [OrderStatus.cancelado],
        OrderStatus.enCamino || OrderStatus.entregado || OrderStatus.cancelado => const [],
      };

  /// Devuelve null si se cambió, o un mensaje de error.
  Future<String?> changeOrderStatus(Order order, OrderStatus status) async {
    if (!nextStatuses(order.status).contains(status)) {
      return 'No se puede pasar de "${order.status.label}" a "${status.label}"';
    }
    try {
      final error = await _orders.changeStatus(ownerEmail, order.id, status);
      if (error != null) return error;
    } on DatabaseException catch (error) {
      return DbErrors.message(error);
    }
    await loadOrders();
    return null;
  }
}
