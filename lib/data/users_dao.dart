// lib/data/users_dao.dart

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../core/utils/password_hasher.dart';
import '../models/partner_application.dart';
import '../models/user.dart';
import 'app_database.dart';
import 'mock_data.dart';

/// Cuentas de usuario en la tabla users.
class UsersDao {
  final AppDatabase database;

  UsersDao(this.database);

  Database get _db => database.db;

  /// Usuario y datos de su clave (para el login). null si no existe.
  Future<({User user, String hash, String salt, int iterations})?> credentialsOf(String email) async {
    final rows = await _db.query('users', where: 'email = ?', whereArgs: [_normalize(email)]);
    if (rows.isEmpty) return null;
    final row = rows.single;
    return (
      user: userFromRow(row),
      hash: row['password_hash'] as String,
      salt: row['password_salt'] as String,
      iterations: row['password_iterations'] as int,
    );
  }

  Future<bool> exists(String email) async {
    final rows = await _db.query('users', columns: ['id'], where: 'email = ?', whereArgs: [_normalize(email)]);
    return rows.isNotEmpty;
  }

  /// Crea la cuenta y, si es negocio o repartidor, su solicitud pendiente.
  /// Todo en una transacción: si la solicitud falla, tampoco queda la cuenta.
  /// Lanza DatabaseException si la base rechaza algún dato.
  Future<User> createAccount(
    User user,
    PasswordHash password, {
    BusinessDraft? business,
    CourierDraft? courier,
  }) async {
    final normalized = User(
      name: user.name.trim(),
      email: _normalize(user.email),
      phone: user.phone,
      role: user.role,
    );

    await _db.transaction((txn) async {
      final userId = await txn.insert('users', {
        'name': normalized.name,
        'email': normalized.email,
        'phone': normalized.phone,
        'role': normalized.role.name,
        'password_hash': password.hash,
        'password_salt': password.salt,
        'password_iterations': password.iterations,
      });

      if (business != null) {
        final (minMinutes, maxMinutes) = DbFormat.minutes(MockData.newBusinessDeliveryTime);
        final ruc = business.ruc?.trim();
        await txn.insert('businesses', {
          'owner_user_id': userId,
          'category_id': await _categoryId(txn, business.category),
          'name': business.name.trim(),
          'description': business.description.trim(),
          'address': business.address.trim(),
          'phone': business.phone,
          'ruc': (ruc == null || ruc.isEmpty) ? null : ruc,
          'delivery_min_minutes': minMinutes,
          'delivery_max_minutes': maxMinutes,
          'delivery_fee_cents': DbFormat.toCents(MockData.newBusinessDeliveryFee),
          'rating': 0, // sin calificaciones todavía
          'applied_at': DbFormat.now().substring(0, 10),
        });
      }

      if (courier != null) {
        final isMoto = courier.vehicle == VehicleType.moto;
        await txn.insert('couriers', {
          'user_id': userId,
          'vehicle': vehicleToDb(courier.vehicle),
          'plate': isMoto ? courier.plate?.trim().toUpperCase() : null,
          'applied_at': DbFormat.now().substring(0, 10),
        });
      }
    });
    return normalized;
  }

  /// id de la categoría; si no existe (ej. una nueva), se crea.
  static Future<int> _categoryId(Transaction txn, String name) async {
    final rows = await txn.query('categories', columns: ['id'], where: 'name = ?', whereArgs: [name]);
    if (rows.isNotEmpty) return rows.single['id'] as int;
    return txn.insert('categories', {'name': name});
  }

  static String _normalize(String email) => email.trim().toLowerCase();

  static User userFromRow(Map<String, Object?> row) => User(
        name: row['name'] as String,
        email: row['email'] as String,
        phone: row['phone'] as String,
        role: UserRole.values.byName(row['role'] as String),
      );
}
