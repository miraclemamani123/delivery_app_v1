// lib/data/orders_dao.dart

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../core/constants/app_limits.dart';
import '../models/cart_item.dart';
import '../models/geo_point.dart';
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
    GeoPoint? deliveryLocation,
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
        'delivery_latitude': deliveryLocation?.latitude,
        'delivery_longitude': deliveryLocation?.longitude,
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

  static const String _ownBusiness = '(SELECT id FROM businesses WHERE owner_user_id = '
      '(SELECT id FROM users WHERE email = ?))';

  /// Pedidos recibidos por el negocio del dueño, el más reciente primero.
  Future<List<Order>> ordersOfBusiness(String ownerEmail) =>
      _orders('o.business_id = $_ownBusiness', [ownerEmail]);

  /// Cambia el estado de un pedido del negocio del dueño. Al marcarlo
  /// "listo" entra a la cola y se asigna solo si hay un repartidor con cupo
  /// (ver [assignWaitingOrders]); si no, espera al primero que se libere.
  /// Devuelve null, o un mensaje si no se pudo. Los triggers revisan que el
  /// cambio esté permitido (si no, lanza DatabaseException).
  Future<String?> changeStatus(String ownerEmail, String orderId, OrderStatus status) {
    final id = DbIds.parse(orderId, 'QX-');
    return _db.transaction((txn) async {
      final updated = await txn.update(
        'orders',
        {'status': orderStatusToDb(status)},
        where: 'id = ? AND business_id = $_ownBusiness',
        whereArgs: [id, ownerEmail],
      );
      if (updated != 1) return 'No se encontró el pedido';
      if (status == OrderStatus.listo) await assignWaitingOrders(txn);
      return null;
    });
  }

  // ---------- Cola de repartidores ----------

  /// Hora en que el pedido [orderId] (una columna o un alias) quedó listo.
  static String _readyAt(String orderId) => '(SELECT MAX(h.changed_at) FROM order_status_history h '
      "WHERE h.order_id = $orderId AND h.status = 'listo')";

  /// Pedidos listos o en camino del repartidor r (su carga actual).
  static const String _activeOrders = '(SELECT COUNT(*) FROM orders a '
      "WHERE a.courier_id = r.id AND a.status IN ('listo', 'en_camino'))";

  /// Asigna los pedidos en cola (listos sin repartidor), del que lleva más
  /// tiempo esperando al más nuevo. A cada uno le toca el repartidor
  /// aprobado y disponible con menos pedidos, si le queda cupo
  /// (AppLimits.maxActiveOrdersPerCourier); si empatan, el más antiguo.
  /// Se llama dentro de la transacción que crea un pedido listo o libera cupo
  /// (entregar, ponerse disponible, aprobar o reactivar a un repartidor).
  static Future<void> assignWaitingOrders(DatabaseExecutor txn) async {
    while (true) {
      final waiting = await txn.rawQuery(
        "SELECT o.id FROM orders o WHERE o.status = 'listo' AND o.courier_id IS NULL "
        'ORDER BY ${_readyAt('o.id')}, o.id LIMIT 1',
      );
      if (waiting.isEmpty) return;
      final couriers = await txn.rawQuery(
        "SELECT r.id FROM couriers r WHERE r.status = 'aprobado' AND r.available = 1 "
        'AND $_activeOrders < ? ORDER BY $_activeOrders, r.id LIMIT 1',
        [AppLimits.maxActiveOrdersPerCourier],
      );
      if (couriers.isEmpty) return;
      await txn.update(
        'orders',
        {'courier_id': couriers.single['id']},
        where: 'id = ?',
        whereArgs: [waiting.single['id']],
      );
    }
  }

  /// Cuántos pedidos más se pueden repartir ahora (se revisa antes de pagar).
  Future<DeliveryCapacity> deliveryCapacity() async {
    final row = (await _db.rawQuery(
      "SELECT (SELECT COUNT(*) FROM couriers WHERE status = 'aprobado' AND available = 1) AS couriers, "
      "(SELECT COUNT(*) FROM orders WHERE status = 'en_preparacion' "
      "OR (status = 'listo' AND courier_id IS NULL)) AS pending",
    )).first;
    return DeliveryCapacity(availableCouriers: row['couriers'] as int, pendingOrders: row['pending'] as int);
  }

  /// El cliente cancela un pedido suyo que lleva AppLimits.maxQueueWaitMinutes
  /// minutos o más esperando repartidor. Si lo pagó con Yape/Plin o tarjeta,
  /// el trigger registra su reembolso. Devuelve null, o un mensaje.
  Future<String?> cancelWaitingOrder(String customerEmail, String orderId) async {
    final updated = await _db.rawUpdate(
      "UPDATE orders SET status = 'cancelado' "
      "WHERE id = ? AND status = 'listo' AND courier_id IS NULL "
      'AND customer_user_id = (SELECT id FROM users WHERE email = ?) '
      "AND ${_readyAt('orders.id')} <= datetime('now', 'localtime', ?)",
      [DbIds.parse(orderId, 'QX-'), customerEmail, '-${AppLimits.maxQueueWaitMinutes} minutes'],
    );
    return updated == 1 ? null : 'Este pedido ya no se puede cancelar';
  }

  static const String _ownCourier = '(SELECT id FROM couriers WHERE user_id = '
      '(SELECT id FROM users WHERE email = ?))';

  /// Pedidos asignados al repartidor con sesión, el más reciente primero.
  Future<List<Order>> ordersOfCourier(String courierEmail) =>
      _orders('o.courier_id = $_ownCourier', [courierEmail]);

  /// El repartidor recogió en el negocio un pedido suyo que estaba listo:
  /// pasa a "en camino". Devuelve null, o un mensaje si no se pudo.
  Future<String?> markPickedUp(String courierEmail, String orderId) async {
    final updated =
        await _courierUpdate(_db, courierEmail, orderId, from: OrderStatus.listo, to: OrderStatus.enCamino);
    return updated ? null : 'Este pedido ya no está esperando que lo recojas';
  }

  /// El repartidor marca como entregado un pedido suyo que está en camino.
  /// Con el cupo que deja, recibe el siguiente pedido de la cola.
  /// En la misma transacción guarda la evidencia de entrega si hay foto
  /// ([photoPath], relativa a AppDatabase.filesDirectory) o ubicación; la
  /// hora la pone la base. Devuelve null, o un mensaje si no se pudo.
  Future<String?> markDelivered(String courierEmail, String orderId, {String? photoPath, GeoPoint? location}) =>
      _db.transaction((txn) async {
        final updated =
            await _courierUpdate(txn, courierEmail, orderId, from: OrderStatus.enCamino, to: OrderStatus.entregado);
        if (!updated) return 'Este pedido ya no está en camino contigo';
        if (photoPath != null || location != null) {
          await txn.insert('delivery_evidence', {
            'order_id': DbIds.parse(orderId, 'QX-'),
            'photo_path': photoPath,
            'latitude': location?.latitude,
            'longitude': location?.longitude,
          });
        }
        await assignWaitingOrders(txn);
        return null;
      });

  /// Guarda la posición real (GPS) del repartidor en los pedidos que lleva
  /// en camino, con la hora de la base. Devuelve cuántos pedidos actualizó
  /// (0 si ya no lleva ninguno: por ejemplo, justo los entregó).
  Future<int> saveCourierLocation(String courierEmail, GeoPoint point) => _db.rawUpdate(
        'UPDATE orders SET courier_latitude = ?, courier_longitude = ?, '
        "courier_location_at = datetime('now', 'localtime') "
        "WHERE status = 'en_camino' AND courier_id = $_ownCourier",
        [point.latitude, point.longitude, courierEmail],
      );

  Future<bool> _courierUpdate(
    DatabaseExecutor db,
    String courierEmail,
    String orderId, {
    required OrderStatus from,
    required OrderStatus to,
  }) async {
    final updated = await db.update(
      'orders',
      {'status': orderStatusToDb(to)},
      where: 'id = ? AND status = ? AND courier_id = $_ownCourier',
      whereArgs: [DbIds.parse(orderId, 'QX-'), orderStatusToDb(from), courierEmail],
    );
    return updated == 1;
  }

  Future<List<Order>> _orders(String where, List<Object?> args) async {
    final rows = await _db.rawQuery('''
      SELECT o.*, p.method, p.cash_given_cents, p.change_cents, f.amount_cents AS refund_cents,
             cu.name AS customer_name, ru.name AS courier_name, b.address AS business_address,
             b.latitude AS business_latitude, b.longitude AS business_longitude,
             e.order_id AS evidence_order_id, e.photo_path AS evidence_photo_path,
             e.latitude AS evidence_latitude, e.longitude AS evidence_longitude, e.taken_at AS evidence_taken_at
      FROM orders o
      LEFT JOIN payments p ON p.order_id = o.id
      LEFT JOIN refunds f ON f.order_id = o.id
      LEFT JOIN delivery_evidence e ON e.order_id = o.id
      JOIN businesses b ON b.id = o.business_id
      JOIN users cu ON cu.id = o.customer_user_id
      LEFT JOIN couriers r ON r.id = o.courier_id
      LEFT JOIN users ru ON ru.id = r.user_id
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

    final historyRows = await _db.query(
      'order_status_history',
      where: 'order_id IN (${List.filled(ids.length, '?').join(', ')})',
      whereArgs: ids,
      orderBy: 'changed_at, id',
    );
    final historyByOrder = <Object?, List<OrderStatusChange>>{};
    for (final change in historyRows) {
      historyByOrder.putIfAbsent(change['order_id'], () => []).add((
        status: orderStatusFromDb(change['status'] as String),
        changedAt: change['changed_at'] as String,
      ));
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
          refundAmount: row['refund_cents'] == null ? null : DbFormat.fromCents(row['refund_cents'] as int),
          customerName: row['customer_name'] as String?,
          courierName: row['courier_name'] as String?,
          businessAddress: row['business_address'] as String?,
          businessLocation: DbFormat.point(row['business_latitude'], row['business_longitude']),
          deliveryLocation: DbFormat.point(row['delivery_latitude'], row['delivery_longitude']),
          courierLocation: DbFormat.point(row['courier_latitude'], row['courier_longitude']),
          courierLocationAt:
              row['courier_location_at'] == null ? null : DateTime.parse(row['courier_location_at'] as String),
          deliveryEvidence: row['evidence_order_id'] == null
              ? null
              : (
                  photoPath: row['evidence_photo_path'] == null
                      ? null
                      : p.join(database.filesDirectory, row['evidence_photo_path'] as String),
                  location: DbFormat.point(row['evidence_latitude'], row['evidence_longitude']),
                  takenAt: DateTime.parse(row['evidence_taken_at'] as String),
                ),
          history: historyByOrder[row['id']] ?? const [],
        ),
    ];
  }
}
