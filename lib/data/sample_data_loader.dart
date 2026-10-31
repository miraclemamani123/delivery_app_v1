// lib/data/sample_data_loader.dart

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../models/order.dart';
import '../models/partner_application.dart';
import '../models/user.dart';
import 'app_database.dart';
import 'mock_data.dart';

/// Carga los datos de ejemplo de mock_data.dart en una base vacía.
///
/// Respeta las mismas reglas que la app: cada solicitud nace pendiente y luego
/// se aprueba (los triggers no dejan crearla aprobada), y cada pedido se
/// guarda con su detalle y su pago.
class SampleDataLoader {
  final AppDatabase database;

  SampleDataLoader(this.database);

  Future<void> load() async {
    final users = [...MockData.users, ...MockData.partnerUsers];
    // Los hashes se calculan antes (en paralelo y fuera de la transacción).
    final hashes = await Future.wait([for (final user in users) database.hasher.hash(user.password!)]);

    await database.db.transaction((txn) async {
      final userIds = <String, int>{};
      for (var i = 0; i < users.length; i++) {
        userIds[users[i].email] = await _insertUser(txn, users[i], hashes[i]);
      }

      final categoryIds = <String, int>{};
      final categories = {
        ...MockData.businessCategories,
        for (final application in MockData.businessApplications) application.business.category,
      };
      for (final category in categories) {
        categoryIds[category] = await txn.insert('categories', {'name': category});
      }

      for (final application in MockData.businessApplications) {
        await _insertBusiness(txn, application, userIds, categoryIds);
      }
      for (final application in MockData.courierApplications) {
        await _insertCourier(txn, application, userIds);
      }

      final customerId = userIds[MockData.sampleCustomerEmail]!;
      for (final businessId in MockData.favoriteBusinessIds) {
        await txn.insert('favorites', {'user_id': customerId, 'business_id': DbIds.parse(businessId, 'b')});
      }

      for (final order in MockData.orders) {
        await _insertOrder(txn, order, customerId);
      }
    });
  }

  Future<int> _insertUser(Transaction txn, User user, ({String hash, String salt, int iterations}) hash) {
    return txn.insert('users', {
      'name': user.name,
      'email': user.email.trim().toLowerCase(),
      'phone': user.phone,
      'role': user.role.name,
      'password_hash': hash.hash,
      'password_salt': hash.salt,
      'password_iterations': hash.iterations,
    });
  }

  Future<void> _insertBusiness(
    Transaction txn,
    BusinessApplication application,
    Map<String, int> userIds,
    Map<String, int> categoryIds,
  ) async {
    final business = application.business;
    final id = DbIds.parse(application.id, 'b')!;
    final (minMinutes, maxMinutes) = DbFormat.minutes(business.deliveryTime);

    await txn.insert('businesses', {
      'id': id,
      'owner_user_id': userIds[application.ownerEmail]!,
      'category_id': categoryIds[business.category]!,
      'name': business.name,
      'description': business.description,
      'address': business.address,
      'phone': application.phone,
      'ruc': application.ruc,
      'logo_url': business.logoUrl,
      'delivery_min_minutes': minMinutes,
      'delivery_max_minutes': maxMinutes,
      'delivery_fee_cents': DbFormat.toCents(business.deliveryFee),
      'rating': business.rating,
      'applied_at': DbFormat.isoDate(application.date),
      'latitude': business.location?.latitude,
      'longitude': business.location?.longitude,
    });
    for (final product in business.products) {
      await txn.insert('products', {
        'id': DbIds.parse(product.id, 'p'),
        'business_id': id,
        'name': product.name,
        'description': product.description,
        'price_cents': DbFormat.toCents(product.price),
        'image_url': product.imageUrl,
        'max_per_order': product.maxPerOrder,
      });
    }
    await _applyStatus(txn, 'businesses', id, application.status, application.rejectionReason);
  }

  Future<void> _insertCourier(Transaction txn, CourierApplication application, Map<String, int> userIds) async {
    final id = DbIds.parse(application.id, 'r')!;
    await txn.insert('couriers', {
      'id': id,
      'user_id': userIds[application.ownerEmail]!,
      'vehicle': vehicleToDb(application.vehicle),
      'plate': application.plate,
      'applied_at': DbFormat.isoDate(application.date),
    });
    await _applyStatus(txn, 'couriers', id, application.status, application.rejectionReason);
  }

  /// Lleva una solicitud recién creada (pendiente) a su estado de ejemplo,
  /// pasando por los cambios permitidos.
  Future<void> _applyStatus(
    Transaction txn,
    String table,
    int id,
    ApplicationStatus status,
    String? reason,
  ) async {
    Future<void> set(ApplicationStatus to, [String? rejectionReason]) => txn.update(
          table,
          {'status': to.name, 'rejection_reason': rejectionReason},
          where: 'id = ?',
          whereArgs: [id],
        );

    switch (status) {
      case ApplicationStatus.pendiente:
        break;
      case ApplicationStatus.aprobado:
        await set(ApplicationStatus.aprobado);
      case ApplicationStatus.rechazado:
        await set(ApplicationStatus.rechazado, reason ?? 'Sin motivo indicado');
      case ApplicationStatus.suspendido:
        await set(ApplicationStatus.aprobado);
        await set(ApplicationStatus.suspendido);
    }
  }

  Future<void> _insertOrder(Transaction txn, Order order, int customerId) async {
    final businessRows = await txn.query(
      'businesses',
      columns: ['id', 'delivery_fee_cents', 'delivery_min_minutes', 'delivery_max_minutes'],
      where: 'name = ?',
      whereArgs: [order.businessName],
    );
    final business = businessRows.single;
    final businessId = business['id'] as int;

    // "2 x Chicharrón de Cerdo" → cantidad y producto del negocio.
    final lines = <({int productId, String name, int priceCents, int quantity})>[];
    for (final text in order.items) {
      final match = RegExp(r'^(\d+) x (.+)$').firstMatch(text)!;
      final productRows = await txn.query(
        'products',
        columns: ['id', 'name', 'price_cents'],
        where: 'business_id = ? AND name = ?',
        whereArgs: [businessId, match.group(2)],
      );
      final product = productRows.single;
      lines.add((
        productId: product['id'] as int,
        name: product['name'] as String,
        priceCents: product['price_cents'] as int,
        quantity: int.parse(match.group(1)!),
      ));
    }

    final subtotal = lines.fold(0, (sum, line) => sum + line.priceCents * line.quantity);
    final fee = business['delivery_fee_cents'] as int;
    final createdAt = '${DbFormat.isoDate(order.date)} 12:00:00';
    final id = DbIds.parse(order.id, 'QX-')!;

    await txn.insert('orders', {
      'id': id,
      'customer_user_id': customerId,
      'business_id': businessId,
      'business_name': order.businessName,
      'delivery_address': MockData.sampleAddress,
      'delivery_reference': MockData.sampleReference,
      'subtotal_cents': subtotal,
      'delivery_fee_cents': fee,
      'total_cents': subtotal + fee,
      'estimated_min_minutes': business['delivery_min_minutes'],
      'estimated_max_minutes': business['delivery_max_minutes'],
      'created_at': createdAt,
      'delivery_latitude': MockData.sampleDeliveryLocation.latitude,
      'delivery_longitude': MockData.sampleDeliveryLocation.longitude,
    });
    for (final line in lines) {
      await txn.insert('order_items', {
        'order_id': id,
        'product_id': line.productId,
        'product_name': line.name,
        'unit_price_cents': line.priceCents,
        'quantity': line.quantity,
      });
    }
    final cashGiven = order.cashGiven == null ? null : DbFormat.toCents(order.cashGiven!);
    await txn.insert('payments', {
      'order_id': id,
      'method': paymentMethodToDb(order.paymentMethod ?? PaymentMethod.efectivo),
      'amount_cents': subtotal + fee,
      'cash_given_cents': cashGiven,
      'change_cents': cashGiven == null ? null : cashGiven - subtotal - fee,
      'paid_at': createdAt,
    });

    // Estado de ejemplo, pasando por los cambios permitidos. Cada cambio
    // queda en el historial (trigger) con la hora actual; luego se le pone una
    // hora coherente con la fecha del pedido (minutos después de crearlo).
    final courierId = DbIds.parse(MockData.sampleCourierId, 'r');
    final steps = switch (order.status) {
      OrderStatus.enPreparacion => const <(OrderStatus, int)>[],
      OrderStatus.listo => const [(OrderStatus.listo, 15)],
      OrderStatus.enCamino => const [(OrderStatus.listo, 15), (OrderStatus.enCamino, 25)],
      OrderStatus.entregado => const [
          (OrderStatus.listo, 15),
          (OrderStatus.enCamino, 25),
          (OrderStatus.entregado, 45),
        ],
      OrderStatus.cancelado => const [(OrderStatus.cancelado, 10)],
    };
    for (final (status, minutes) in steps) {
      await txn.update(
        'orders',
        {'status': orderStatusToDb(status), if (status == OrderStatus.listo) 'courier_id': courierId},
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.rawUpdate(
        "UPDATE order_status_history SET changed_at = datetime(?, '+$minutes minutes') "
        'WHERE order_id = ? AND status = ?',
        [createdAt, id, orderStatusToDb(status)],
      );
      // El reembolso (si lo crea el trigger al cancelar) lleva la misma hora.
      if (status == OrderStatus.cancelado) {
        await txn.rawUpdate(
          "UPDATE refunds SET refunded_at = datetime(?, '+$minutes minutes') WHERE order_id = ?",
          [createdAt, id],
        );
      }
    }
  }
}
