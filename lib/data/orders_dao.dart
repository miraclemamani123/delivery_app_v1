// lib/data/orders_dao.dart

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/cart_item.dart';
import '../models/order.dart';
import 'app_database.dart';

/// Pedidos (tabla orders), su detalle (order_items) y su pago (payments).
/// Nunca se guardan datos de tarjeta: solo método, monto, "paga con" y vuelto.
class OrdersDao {
  final AppDatabase database;

  OrdersDao(this.database);

  Database get _db => database.db;

  /// Guarda pedido, detalle y pago en UNA transacción: si la base rechaza
  /// algo (por ejemplo, los límites de pedido), no queda nada a medias.
  /// Lanza DatabaseException si algo se rechaza.
  Future<Order> placeOrder({
    required String customerEmail,
    required List<CartItem> items,
    required String address,
    required String reference,
    required PaymentMethod method,
    double? cashGiven,
  }) async {
    final business = items.first.business;
    final businessId = DbIds.parse(business.id, 'b')!;
    final subtotal = items.fold(0, (sum, item) => sum + DbFormat.toCents(item.product.price) * item.quantity);
    final fee = DbFormat.toCents(business.deliveryFee);
    final total = subtotal + fee;
    final cashGivenCents = method == PaymentMethod.efectivo && cashGiven != null ? DbFormat.toCents(cashGiven) : null;
    final (minMinutes, maxMinutes) = DbFormat.minutes(business.deliveryTime);
    final createdAt = DbFormat.now();

    final orderId = await _db.transaction((txn) async {
      final users = await txn.query('users', columns: ['id'], where: 'email = ?', whereArgs: [customerEmail]);
      final id = await txn.insert('orders', {
        'customer_user_id': users.single['id'],
        'business_id': businessId,
        'business_name': business.name,
        'delivery_address': address.trim(),
        'delivery_reference': reference.trim(),
        'subtotal_cents': subtotal,
        'delivery_fee_cents': fee,
        'total_cents': total,
        'estimated_min_minutes': minMinutes,
        'estimated_max_minutes': maxMinutes,
        'created_at': createdAt,
      });
      for (final item in items) {
        await txn.insert('order_items', {
          'order_id': id,
          'product_id': DbIds.parse(item.product.id, 'p'),
          'product_name': item.product.name,
          'unit_price_cents': DbFormat.toCents(item.product.price),
          'quantity': item.quantity,
        });
      }
      // El pago va al final: su trigger revisa que el pedido completo cuadre.
      await txn.insert('payments', {
        'order_id': id,
        'method': paymentMethodToDb(method),
        'amount_cents': total,
        'cash_given_cents': cashGivenCents,
        'change_cents': cashGivenCents == null ? null : cashGivenCents - total,
        'paid_at': createdAt,
      });
      return id;
    });

    return (await _orders('o.id = ?', [orderId])).single;
  }

  /// Pedidos del usuario, el más reciente primero.
  Future<List<Order>> ordersOf(String email) =>
      _orders('o.customer_user_id = (SELECT id FROM users WHERE email = ?)', [email]);

  Future<List<Order>> _orders(String where, List<Object?> args) async {
    final rows = await _db.rawQuery('''
      SELECT o.*, p.method, p.cash_given_cents, p.change_cents
      FROM orders o
      LEFT JOIN payments p ON p.order_id = o.id
      WHERE $where
      ORDER BY o.created_at DESC, o.id DESC
    ''', args);
    if (rows.isEmpty) return const [];

    final ids = [for (final row in rows) row['id']];
    final itemRows = await _db.query(
      'order_items',
      where: 'order_id IN (${List.filled(ids.length, '?').join(', ')})',
      whereArgs: ids,
      orderBy: 'id',
    );
    final itemsByOrder = <Object?, List<String>>{};
    for (final item in itemRows) {
      itemsByOrder.putIfAbsent(item['order_id'], () => []).add('${item['quantity']} x ${item['product_name']}');
    }

    return [
      for (final row in rows)
        Order(
          id: DbIds.order(row['id'] as int),
          businessName: row['business_name'] as String,
          date: DbFormat.displayDate(row['created_at'] as String),
          items: itemsByOrder[row['id']] ?? const [],
          total: DbFormat.fromCents(row['total_cents'] as int),
          status: orderStatusFromDb(row['status'] as String),
          paymentMethod: row['method'] == null ? null : paymentMethodFromDb(row['method'] as String),
          address: '${row['delivery_address']} (${row['delivery_reference']})',
          estimatedTime: DbFormat.deliveryTime(
            row['estimated_min_minutes'] as int,
            row['estimated_max_minutes'] as int,
          ),
          cashGiven: row['cash_given_cents'] == null ? null : DbFormat.fromCents(row['cash_given_cents'] as int),
          changeDue: row['change_cents'] == null ? null : DbFormat.fromCents(row['change_cents'] as int),
        ),
    ];
  }
}
