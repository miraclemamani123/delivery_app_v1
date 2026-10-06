// lib/models/session.dart

import 'package:flutter/foundation.dart';
import '../data/mock_data.dart';
import 'order.dart';
import 'user.dart';

/// Sesión simulada en memoria. Avisa a la interfaz con notifyListeners()
/// cuando alguien inicia o cierra sesión (sin paquetes externos).
class Session extends ChangeNotifier {
  final List<User> _users = [...MockData.users];
  User? _currentUser;
  int _nextOrderNumber = 1043; // los pedidos de ejemplo llegan hasta QX-1042
  final Map<String, List<Order>> _ordersByEmail = {};

  User? get currentUser => _currentUser;
  bool get isLoggedIn => _currentUser != null;

  /// true si hay sesión y su rol está en [roles].
  bool hasRole(Set<UserRole> roles) => roles.contains(_currentUser?.role);

  /// Devuelve null si inició sesión, o un mensaje de error.
  String? login(String email, String password) {
    final user = _findByEmail(email);
    if (user == null || user.password != password) {
      return 'Correo o contraseña incorrectos';
    }
    _currentUser = user;
    notifyListeners();
    return null;
  }

  /// Crea la cuenta e inicia sesión. Devuelve null si todo salió bien,
  /// o un mensaje de error. El super admin nunca se crea desde aquí.
  String? register({
    required String name,
    required String email,
    required String phone,
    required String password,
    UserRole role = UserRole.cliente,
  }) {
    if (role == UserRole.superadmin) {
      return 'No se puede crear una cuenta de administrador';
    }
    if (_findByEmail(email) != null) {
      return 'Ya existe una cuenta con ese correo';
    }
    final user = User(
      name: name.trim(),
      email: email.trim().toLowerCase(),
      phone: phone,
      password: password,
      role: role,
    );
    _users.add(user);
    _currentUser = user;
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
    notifyListeners();
  }

  User? _findByEmail(String email) {
    final normalized = email.trim().toLowerCase();
    for (final user in _users) {
      if (user.email == normalized) return user;
    }
    return null;
  }
}
