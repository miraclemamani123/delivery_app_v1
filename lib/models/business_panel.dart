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

  /// Pedidos que todavía hay que atender (en preparación o en camino).
  List<Order> get activeOrders => [
        for (final order in _receivedOrders)
          if (order.status == OrderStatus.enPreparacion || order.status == OrderStatus.enCamino) order,
      ];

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
  // en preparación → en camino (se asigna repartidor) o cancelado;
  // en camino → cancelado. "Entregado" lo marca solo el repartidor
  // (CourierPanel).

  /// Siguientes estados que puede elegir el negocio, para mostrar los botones.
  static List<OrderStatus> nextStatuses(OrderStatus status) => switch (status) {
        OrderStatus.enPreparacion => const [OrderStatus.enCamino, OrderStatus.cancelado],
        OrderStatus.enCamino => const [OrderStatus.cancelado],
        OrderStatus.entregado || OrderStatus.cancelado => const [],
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
