// lib/data/catalog_dao.dart

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/product.dart';
import 'app_database.dart';

/// Catálogo: productos de los negocios, categorías y favoritos de cada usuario.
class CatalogDao {
  final AppDatabase database;

  CatalogDao(this.database);

  Database get _db => database.db;

  /// Productos agrupados por el id numérico de su negocio.
  Future<Map<int, List<Product>>> productsByBusiness() async {
    final rows = await _db.query('products', orderBy: 'business_id, id');
    final result = <int, List<Product>>{};
    for (final row in rows) {
      result.putIfAbsent(row['business_id'] as int, () => []).add(productFromRow(row));
    }
    return result;
  }

  /// Todas las categorías, en el orden en que se cargaron.
  Future<List<String>> categoryNames() async {
    final rows = await _db.query('categories', columns: ['name'], orderBy: 'id');
    return [for (final row in rows) row['name'] as String];
  }

  /// Ids ("b1") de los negocios favoritos del usuario.
  Future<Set<String>> favoriteBusinessIds(String email) async {
    final rows = await _db.rawQuery('''
      SELECT f.business_id
      FROM favorites f
      JOIN users u ON u.id = f.user_id
      WHERE u.email = ?
    ''', [email]);
    return {for (final row in rows) DbIds.business(row['business_id'] as int)};
  }

  /// Marca o desmarca un negocio como favorito del usuario.
  Future<void> setFavorite(String email, String businessId, {required bool favorite}) async {
    final id = DbIds.parse(businessId, 'b');
    if (favorite) {
      await _db.rawInsert('''
        INSERT OR IGNORE INTO favorites (user_id, business_id)
        SELECT id, ? FROM users WHERE email = ?
      ''', [id, email]);
    } else {
      await _db.rawDelete('''
        DELETE FROM favorites
        WHERE business_id = ? AND user_id = (SELECT id FROM users WHERE email = ?)
      ''', [id, email]);
    }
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
