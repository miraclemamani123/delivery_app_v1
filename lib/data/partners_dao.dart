// lib/data/partners_dao.dart

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/business.dart';
import '../models/partner_application.dart';
import '../models/product.dart';
import 'app_database.dart';

/// Solicitudes de negocios (tabla businesses, con sus productos) y de
/// repartidores (tabla couriers). Cada fila es a la vez la solicitud y el
/// negocio o repartidor.
class PartnersDao {
  final AppDatabase database;

  PartnersDao(this.database);

  Database get _db => database.db;

  Future<List<BusinessApplication>> businessApplications() async {
    final rows = await _db.rawQuery('''
      SELECT b.*, u.email AS owner_email, c.name AS category
      FROM businesses b
      JOIN users u ON u.id = b.owner_user_id
      JOIN categories c ON c.id = b.category_id
      ORDER BY b.id
    ''');
    final products = await _productsByBusiness();

    return [
      for (final row in rows)
        BusinessApplication(
          id: DbIds.business(row['id'] as int),
          ownerEmail: row['owner_email'] as String,
          phone: row['phone'] as String,
          date: DbFormat.displayDate(row['applied_at'] as String),
          status: ApplicationStatus.values.byName(row['status'] as String),
          rejectionReason: row['rejection_reason'] as String?,
          ruc: row['ruc'] as String?,
          business: Business(
            id: DbIds.business(row['id'] as int),
            name: row['name'] as String,
            category: row['category'] as String,
            description: row['description'] as String,
            address: row['address'] as String,
            deliveryTime: DbFormat.deliveryTime(
              row['delivery_min_minutes'] as int,
              row['delivery_max_minutes'] as int,
            ),
            rating: (row['rating'] as num).toDouble(),
            deliveryFee: DbFormat.fromCents(row['delivery_fee_cents'] as int),
            logoUrl: row['logo_url'] as String?,
            products: products[row['id']] ?? const [],
          ),
        ),
    ];
  }

  Future<List<CourierApplication>> courierApplications() async {
    final rows = await _db.rawQuery('''
      SELECT r.*, u.email, u.name, u.phone
      FROM couriers r
      JOIN users u ON u.id = r.user_id
      ORDER BY r.id
    ''');
    return [
      for (final row in rows)
        CourierApplication(
          id: DbIds.courier(row['id'] as int),
          ownerEmail: row['email'] as String,
          phone: row['phone'] as String,
          date: DbFormat.displayDate(row['applied_at'] as String),
          status: ApplicationStatus.values.byName(row['status'] as String),
          rejectionReason: row['rejection_reason'] as String?,
          name: row['name'] as String,
          vehicle: vehicleFromDb(row['vehicle'] as String),
          plate: row['plate'] as String?,
        ),
    ];
  }

  /// Cambia el estado de una solicitud ("b5" o "r2"). Los triggers revisan que
  /// el cambio esté permitido; si no, lanza DatabaseException.
  /// Devuelve false si no existe.
  Future<bool> changeStatus(String id, ApplicationStatus status, {String? reason}) async {
    final (table, numericId) = _tableAndId(id);
    if (numericId == null) return false;
    final updated = await _db.update(
      table,
      {'status': status.name, 'rejection_reason': reason},
      where: 'id = ?',
      whereArgs: [numericId],
    );
    return updated == 1;
  }

  static (String, int?) _tableAndId(String id) => id.startsWith('r')
      ? ('couriers', DbIds.parse(id, 'r'))
      : ('businesses', DbIds.parse(id, 'b'));

  /// Productos agrupados por el id numérico de su negocio.
  Future<Map<Object?, List<Product>>> _productsByBusiness() async {
    final rows = await _db.query('products', orderBy: 'business_id, id');
    final result = <Object?, List<Product>>{};
    for (final row in rows) {
      result.putIfAbsent(row['business_id'], () => []).add(productFromRow(row));
    }
    return result;
  }

  static Product productFromRow(Map<String, Object?> row) => Product(
        id: DbIds.product(row['id'] as int),
        name: row['name'] as String,
        description: row['description'] as String,
        price: DbFormat.fromCents(row['price_cents'] as int),
        imageUrl: row['image_url'] as String?,
        maxPerOrder: row['max_per_order'] as int,
      );
}
