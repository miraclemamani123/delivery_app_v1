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

/// Usuario de la sesión simulada. Vive solo en memoria: al cerrar la app
/// se pierde (no hay base de datos).
class User {
  final String name;
  final String email;
  final String phone;
  final String password;
  final UserRole role;

  const User({
    required this.name,
    required this.email,
    required this.phone,
    required this.password,
    this.role = UserRole.cliente,
  });

  String get firstName => name.trim().split(' ').first;
}
