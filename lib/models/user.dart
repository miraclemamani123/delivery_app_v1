// lib/models/user.dart

/// Usuario de la sesión simulada. Vive solo en memoria: al cerrar la app
/// se pierde (no hay base de datos).
class User {
  final String name;
  final String email;
  final String phone;
  final String password;

  const User({
    required this.name,
    required this.email,
    required this.phone,
    required this.password,
  });

  String get firstName => name.trim().split(' ').first;
}
