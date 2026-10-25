// lib/models/session.dart

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../core/utils/password_hasher.dart';
import '../data/app_database.dart';
import '../data/catalog_dao.dart';
import '../data/users_dao.dart';
import 'order.dart';
import 'partner_application.dart';
import 'user.dart';

/// Sesión del usuario. Las cuentas están en la base de datos (tabla users);
/// la sesión iniciada vive en memoria. Avisa a la interfaz con
/// notifyListeners() cuando alguien inicia o cierra sesión.
class Session extends ChangeNotifier {
  final UsersDao _users;
  final CatalogDao _catalog;
  final PasswordHasher _hasher;
  User? _currentUser;
  Set<String> _favoriteIds = const {};
  int _nextOrderNumber = 1043; // los pedidos de ejemplo llegan hasta QX-1042
  final Map<String, List<Order>> _ordersByEmail = {};

  Session(AppDatabase database)
      : _users = UsersDao(database),
        _catalog = CatalogDao(database),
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

  /// Pedidos confirmados por el usuario con sesión (el más reciente primero).
  List<Order> get currentUserOrders {
    final user = _currentUser;
    if (user == null) return const [];
    return List.unmodifiable(_ordersByEmail[user.email] ?? const <Order>[]);
  }

  /// Guarda un pedido confirmado a nombre del usuario con sesión.
  void addOrder(Order order) {
    final user = _currentUser;
    if (user == null) return;
    _ordersByEmail.putIfAbsent(user.email, () => []).insert(0, order);
    notifyListeners();
  }

  /// Número correlativo para cada pedido nuevo (QX-1043, QX-1044...).
  String nextOrderId() => 'QX-${_nextOrderNumber++}';

  void logout() {
    _currentUser = null;
    _favoriteIds = const {};
    notifyListeners();
  }
}
