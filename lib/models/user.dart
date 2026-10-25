// lib/models/user.dart

/// Rol del usuario. Solo controla qué ve en la interfaz (no es seguridad real).
enum UserRole {
  cliente('Cliente'),
  negocio('Negocio'),
  repartidor('Repartidor'),
  superadmin('Super admin');

  final String label;

  const UserRole(this.label);
}

/// Usuario de la app. Se guarda en la tabla users (la clave, solo como hash).
class User {
  final String name;
  final String email;
  final String phone;

  /// Solo en las cuentas de ejemplo de mock_data.dart (se cargan a la base y
  /// se muestran en el login). Los usuarios leídos de la base no la traen.
  final String? password;
  final UserRole role;

  const User({
    required this.name,
    required this.email,
    required this.phone,
    this.password,
    this.role = UserRole.cliente,
  });

  String get firstName => name.trim().split(' ').first;
}
