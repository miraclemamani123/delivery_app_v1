// test/privacidad_test.dart
//
// "Tus datos son solo tuyos": cada cliente ve solo sus pedidos y favoritos,
// sin sesión no se paga ni se guardan favoritos, y un negocio no ve ni
// cambia pedidos de otro. Dos usuarios comparten la misma base (como en el
// celular de la exposición, cambiando de cuenta).

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/data/orders_dao.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business.dart';
import 'package:app_delivey/models/order.dart';

import 'helpers/test_database.dart';

void main() {
  const demo = 'demo@quillaexpress.test';
  const ana = 'ana@quillaexpress.test';
  late AppState state;

  Business business(String id) => state.partners.approvedBusinesses.firstWhere((b) => b.id == id);

  /// Ana, una clienta nueva, se registra (queda con sesión iniciada).
  Future<void> registerAna() async {
    final error = await state.session.register(name: 'Ana Prueba', email: ana, phone: '900000077', password: 'clave123');
    expect(error, isNull);
  }

  /// El cliente con sesión compra 1 pan de la Panadería (b2) en efectivo.
  Future<Order> buyBread() async {
    final panaderia = business('b2');
    state.cart.add(panaderia.products.first, panaderia);
    final result = await state.session.placeOrder(
      cart: state.cart,
      address: 'Jr. Ficticio 123',
      reference: 'Puerta verde',
      method: PaymentMethod.efectivo,
      cashGiven: 50,
    );
    expect(result.error, isNull);
    state.cart.clear();
    return result.order!;
  }

  setUp(() async => state = await openTestAppState());

  test('cada cliente ve solo sus pedidos', () async {
    // Preparar: el Usuario Demo tiene los pedidos de ejemplo.
    await state.session.login(demo, 'demo123');
    final demoOrders = state.session.currentUserOrders.map((order) => order.id).toSet();
    expect(demoOrders, isNotEmpty);
    state.session.logout();

    // Actuar: Ana se registra y hace un pedido.
    await registerAna();
    expect(state.session.currentUserOrders, isEmpty, reason: 'una cuenta nueva no hereda pedidos');
    final anaOrder = await buyBread();

    // Verificar: Ana ve 1; el Usuario Demo no ve el de Ana.
    expect(state.session.currentUserOrders.map((order) => order.id), [anaOrder.id]);
    state.session.logout();
    await state.session.login(demo, 'demo123');
    expect(state.session.currentUserOrders.map((order) => order.id).toSet(), demoOrders);
  });

  test('cada cliente tiene sus propios favoritos', () async {
    await state.session.login(demo, 'demo123');
    expect(state.session.isFavorite('b2'), isFalse); // la Panadería todavía no es favorita
    expect(await state.session.toggleFavorite('b2'), isNull);
    final demoFavorites = state.session.favoriteBusinessIds;
    expect(demoFavorites, contains('b2'));
    state.session.logout();

    await registerAna();

    expect(state.session.favoriteBusinessIds, isEmpty, reason: 'Ana no ve los favoritos del Usuario Demo');
  });

  test('sin sesión no se paga ni se guardan favoritos', () async {
    final panaderia = business('b2');
    state.cart.add(panaderia.products.first, panaderia);
    final ordersBefore = await state.database.db.query('orders');

    final result = await state.session.placeOrder(
      cart: state.cart,
      address: 'Jr. Ficticio 123',
      reference: 'Puerta verde',
      method: PaymentMethod.efectivo,
      cashGiven: 50,
    );

    expect(result.error, 'Inicia sesión para pagar');
    expect(await state.database.db.query('orders'), hasLength(ordersBefore.length));
    expect(state.cart.isEmpty, isFalse, reason: 'el carrito no se pierde');
    expect(await state.session.toggleFavorite('b1'), 'Inicia sesión para guardar favoritos');
    expect(state.session.currentUserOrders, isEmpty);
  });

  test('un negocio no ve ni cambia los pedidos de otro negocio', () async {
    await registerAna();
    final order = await buyBread(); // pedido de la Panadería (b2)
    final orders = OrdersDao(state.database);

    // El Fogón (otro negocio) no lo ve y no puede marcarlo "listo".
    final fogonOrders = await orders.ordersOfBusiness('fogon@quillaexpress.test');
    expect(fogonOrders.map((o) => o.id), isNot(contains(order.id)));
    expect(await orders.changeStatus('fogon@quillaexpress.test', order.id, OrderStatus.listo), 'No se encontró el pedido');

    // La Panadería sí lo ve y sigue "en preparación".
    final panaderiaOrders = await orders.ordersOfBusiness('selvadorada@quillaexpress.test');
    expect(panaderiaOrders.firstWhere((o) => o.id == order.id).status, OrderStatus.enPreparacion);
  });

  test('un repartidor no ve los pedidos de otro', () async {
    await state.partners.approve('r2'); // el segundo repartidor de ejemplo
    final orders = OrdersDao(state.database);

    final carlos = await orders.ordersOfCourier('carlos@quillaexpress.test');
    final other = await orders.ordersOfCourier('repartidor@quillaexpress.test');

    expect(carlos.map((o) => o.id), contains('QX-1042'));
    expect(other, isEmpty);
  });
}
