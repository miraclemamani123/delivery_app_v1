// lib/models/session.dart

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../core/utils/password_hasher.dart';
import '../data/app_database.dart';
import '../data/catalog_dao.dart';
import '../data/orders_dao.dart';
import '../data/users_dao.dart';
import 'cart.dart';
import 'geo_point.dart';
import 'order.dart';
import 'partner_application.dart';
import 'user.dart';

/// Sesión del usuario. Las cuentas están en la base de datos (tabla users);
/// la sesión iniciada vive en memoria. Avisa a la interfaz con
/// notifyListeners() cuando alguien inicia o cierra sesión.
class Session extends ChangeNotifier {
  final UsersDao _users;
  final CatalogDao _catalog;
  final OrdersDao _orders;
  final PasswordHasher _hasher;
  User? _currentUser;
  Set<String> _favoriteIds = const {};
  List<Order> _userOrders = const [];

  Session(AppDatabase database)
      : _users = UsersDao(database),
        _catalog = CatalogDao(database),
        _orders = OrdersDao(database),
        _hasher = database.hasher;

  User? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;

  /// true si hay sesión y su rol está en [roles].
  bool hasRole(Set<UserRole> roles) => roles.contains(_currentUser?.role);

  /// Devuelve null si inició sesión, o un mensaje de error.
  /// La clave se compara con su hash en otro isolate (no congela la interfaz).
  Future<String?> login(String email, String password) async {
    const wrong = 'Correo o contraseña incorrectos';
    final credentials = await _users.credentialsOf(email);
    if (credentials == null) return wrong;

    final matches = await _hasher.verify(
      password,
      hash: credentials.hash,
      salt: credentials.salt,
      iterations: credentials.iterations,
    );
    if (!matches) return wrong;

    _currentUser = credentials.user;
    _favoriteIds = await _catalog.favoriteBusinessIds(credentials.user.email);
    _userOrders = await _orders.ordersOf(credentials.user.email);
    notifyListeners();
    return null;
  }

  /// Crea la cuenta e inicia sesión. Si es negocio o repartidor, guarda su
  /// solicitud pendiente en la misma transacción ([business] o [courier]).
  /// Devuelve null si todo salió bien, o un mensaje de error.
  /// El super admin nunca se crea desde aquí.
  Future<String?> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    UserRole role = UserRole.cliente,
    BusinessDraft? business,
    CourierDraft? courier,
  }) async {
    if (role == UserRole.superadmin) {
      return 'No se puede crear una cuenta de administrador';
    }
    if (await _users.exists(email)) {
      return 'Ya existe una cuenta con ese correo';
    }

    final hash = await _hasher.hash(password);
    try {
      _currentUser = await _users.createAccount(
        User(name: name, email: email, phone: phone, role: role),
        hash,
        business: role == UserRole.negocio ? business : null,
        courier: role == UserRole.repartidor ? courier : null,
      );
    } on DatabaseException catch (error) {
      return DbErrors.message(error);
    }
    _favoriteIds = const {};
    _userOrders = const [];
    notifyListeners();
    return null;
  }

  // ---------- Favoritos (tabla favorites) ----------

  /// Ids ("b1") de los negocios favoritos del usuario con sesión.
  Set<String> get favoriteBusinessIds => Set.unmodifiable(_favoriteIds);

  bool isFavorite(String businessId) => _favoriteIds.contains(businessId);

  /// Marca o desmarca un favorito. Devuelve null o un mensaje de error.
  Future<String?> toggleFavorite(String businessId) async {
    final user = _currentUser;
    if (user == null) return 'Inicia sesión para guardar favoritos';
    final favorite = !isFavorite(businessId);
    try {
      await _catalog.setFavorite(user.email, businessId, favorite: favorite);
    } on DatabaseException catch (error) {
      return DbErrors.message(error);
    }
    _favoriteIds = favorite ? {..._favoriteIds, businessId} : ({..._favoriteIds}..remove(businessId));
    notifyListeners();
    return null;
  }

  // ---------- Pedidos (tablas orders, order_items y payments) ----------

  /// Solo los clientes compran: negocio, repartidor y admin tienen su propio
  /// panel. Devuelve el motivo si [user] no puede comprar, o null si puede.
  static String? cannotBuyReason(User user) => switch (user.role) {
        UserRole.cliente => null,
        UserRole.negocio => 'Esta es una cuenta de negocio. Para comprar, usa una cuenta de cliente.',
        UserRole.repartidor => 'Esta es una cuenta de repartidor. Para comprar, usa una cuenta de cliente.',
        UserRole.superadmin => 'Esta es la cuenta de administrador. Para comprar, usa una cuenta de cliente.',
      };

  /// Pedidos del usuario con sesión (el más reciente primero).
  List<Order> get currentUserOrders => List.unmodifiable(_userOrders);

  /// Vuelve a leer de la base los pedidos del usuario (por ejemplo, para ver
  /// si el repartidor ya lo recogió).
  Future<void> reloadOrders() async {
    final user = _currentUser;
    if (user == null) return;
    _userOrders = await _orders.ordersOf(user.email);
    notifyListeners();
  }

  /// Guarda el pedido del carrito con su detalle y su pago, en una sola
  /// transacción. El número correlativo (QX-1043...) lo asigna la base.
  /// Devuelve el pedido guardado, o un mensaje si la base lo rechazó
  /// (en ese caso no se guarda nada y el carrito queda igual).
  Future<({Order? order, String? error})> placeOrder({
    required Cart cart,
    required String address,
    required String reference,
    required PaymentMethod method,
    double? cashGiven,
    GeoPoint? deliveryLocation,
  }) async {
    final user = _currentUser;
    if (user == null) return (order: null, error: 'Inicia sesión para pagar');
    final notAllowed = cannotBuyReason(user);
    if (notAllowed != null) return (order: null, error: notAllowed);
    if (cart.isEmpty) return (order: null, error: 'Tu carrito está vacío');

    try {
      // Sin repartidores disponibles, o con todos los lugares ocupados, no se
      // acepta el pedido (no se cobra algo que nadie podrá llevar).
      final blocked = (await _orders.deliveryCapacity()).blockReason;
      if (blocked != null) return (order: null, error: blocked);

      final order = await _orders.placeOrder(
        customerEmail: user.email,
        items: cart.items,
        address: address,
        reference: reference,
        method: method,
        cashGiven: cashGiven,
        deliveryLocation: deliveryLocation,
      );
      _userOrders = [order, ..._userOrders];
      notifyListeners();
      return (order: order, error: null);
    } on DatabaseException catch (error) {
      return (order: null, error: DbErrors.message(error));
    }
  }

  /// Cuántos pedidos más se pueden repartir ahora (el pago lo revisa antes
  /// de mostrar el botón "Pagar").
  Future<DeliveryCapacity> deliveryCapacity() => _orders.deliveryCapacity();

  /// El cliente cancela un pedido suyo que esperó repartidor demasiado
  /// tiempo ([Order.waitedTooLong]); si lo pagó con Yape/Plin o tarjeta, la
  /// base registra el reembolso. Devuelve null, o un mensaje de error.
  Future<String?> cancelWaitingOrder(Order order) async {
    final user = _currentUser;
    if (user == null) return 'Inicia sesión para cancelar tu pedido';
    if (!order.waitedTooLong(DateTime.now())) return 'Tu pedido todavía puede salir pronto. Espera unos minutos.';
    try {
      final error = await _orders.cancelWaitingOrder(user.email, order.id);
      if (error != null) return error;
    } on DatabaseException catch (error) {
      return DbErrors.message(error);
    }
    await reloadOrders();
    return null;
  }

  void logout() {
    _currentUser = null;
    _favoriteIds = const {};
    _userOrders = const [];
    notifyListeners();
  }
}
