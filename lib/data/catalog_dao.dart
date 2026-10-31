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

  /// Lo más pedido: unidades vendidas de cada producto en los pedidos no
  /// cancelados, de los negocios aprobados, de la más vendida a la menos.
  Future<List<({String productId, int units})>> bestSellers({int limit = 8}) async {
    final rows = await _db.rawQuery('''
      SELECT oi.product_id, SUM(oi.quantity) AS units
      FROM order_items oi
      JOIN orders o ON o.id = oi.order_id
      JOIN products p ON p.id = oi.product_id
      JOIN businesses b ON b.id = p.business_id
      WHERE o.status <> 'cancelado' AND b.status = 'aprobado'
      GROUP BY oi.product_id
      ORDER BY units DESC, oi.product_id
      LIMIT ?
    ''', [limit]);
    return [
      for (final row in rows) (productId: DbIds.product(row['product_id'] as int), units: row['units'] as int),
    ];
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

  // ---------- Productos del panel del negocio ----------
  // Todas las consultas se limitan al negocio del dueño con sesión: un
  // negocio no puede tocar los productos de otro.

  static const String _ownBusiness = '(SELECT id FROM businesses WHERE owner_user_id = '
      '(SELECT id FROM users WHERE email = ?))';

  /// Agrega un producto al negocio del dueño. Lanza DatabaseException si la
  /// base rechaza algún dato (ej. un nombre repetido en el mismo negocio).
  Future<void> addProduct(String ownerEmail, ProductDraft draft) async {
    await _db.rawInsert(
      'INSERT INTO products (business_id, name, description, price_cents, max_per_order) '
      'VALUES ($_ownBusiness, ?, ?, ?, ?)',
      [ownerEmail, ..._draftValues(draft)],
    );
  }

  /// Devuelve false si el producto no es del negocio del dueño.
  Future<bool> updateProduct(String ownerEmail, String productId, ProductDraft draft) async {
    final updated = await _db.rawUpdate(
      'UPDATE products SET name = ?, description = ?, price_cents = ?, max_per_order = ? '
      'WHERE id = ? AND business_id = $_ownBusiness',
      [..._draftValues(draft), DbIds.parse(productId, 'p'), ownerEmail],
    );
    return updated == 1;
  }

  /// Borra el producto. Los pedidos antiguos conservan su nombre y precio
  /// (order_items.product_id pasa a NULL). Devuelve false si no es suyo.
  Future<bool> deleteProduct(String ownerEmail, String productId) async {
    final deleted = await _db.rawDelete(
      'DELETE FROM products WHERE id = ? AND business_id = $_ownBusiness',
      [DbIds.parse(productId, 'p'), ownerEmail],
    );
    return deleted == 1;
  }

  static List<Object?> _draftValues(ProductDraft draft) => [
        draft.name.trim(),
        draft.description.trim(),
        DbFormat.toCents(draft.price),
        draft.maxPerOrder,
      ];

  static Product productFromRow(Map<String, Object?> row) => Product(
        id: DbIds.product(row['id'] as int),
        name: row['name'] as String,
        description: row['description'] as String,
        price: DbFormat.fromCents(row['price_cents'] as int),
        imageUrl: row['image_url'] as String?,
        maxPerOrder: row['max_per_order'] as int,
      );
}
