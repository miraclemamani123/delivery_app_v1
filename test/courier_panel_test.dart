// test/courier_panel_test.dart
//
// Panel del repartidor: ve los pedidos que le asignaron y marca "Entregado".

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business_panel.dart';
import 'package:app_delivey/models/courier_panel.dart';
import 'package:app_delivey/models/order.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;
  late CourierPanel carlos; // r1, aprobado; ya lleva QX-1042 y entregó QX-1038
  late BusinessPanel fogon;

  setUp(() async {
    state = await openTestAppState();
    carlos = CourierPanel(state.database, state.partners, courierEmail: 'carlos@quillaexpress.test');
    fogon = BusinessPanel(state.database, state.partners, ownerEmail: 'fogon@quillaexpress.test');
    await carlos.loadOrders();
  });
  tearDown(() => state.database.close());

  /// Pedido del Usuario Demo al Fogón, enviado por el negocio (se asigna solo).
  Future<String> dispatchedOrder({PaymentMethod method = PaymentMethod.efectivo}) async {
    await state.session.login('demo@quillaexpress.test', 'demo123');
    final business = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b1');
    state.cart.add(business.products.first, business, quantity: 2); // 36.00 + 4.00
    final placed = await state.session.placeOrder(
      cart: state.cart,
      address: 'Av. Ejemplo 100, Quillabamba',
      reference: 'Casa azul',
      method: method,
      cashGiven: method == PaymentMethod.efectivo ? 50 : null,
    );
    state.cart.clear();
    state.session.logout();

    await fogon.loadOrders();
    final order = fogon.orders.firstWhere((o) => o.id == placed.order!.id);
    expect(await fogon.changeOrderStatus(order, OrderStatus.enCamino), isNull);
    await carlos.loadOrders();
    return order.id;
  }

  Order deliveryById(String id) => [...carlos.activeDeliveries, ...carlos.history].firstWhere((o) => o.id == id);

  test('ve sus entregas en camino y su historial', () {
    expect(carlos.isApproved, isTrue);
    expect(carlos.activeDeliveries.map((order) => order.id), ['QX-1042']);
    expect(carlos.history.map((order) => order.id), ['QX-1038']);

    final delivery = carlos.activeDeliveries.single;
    expect(delivery.businessName, 'Restaurante El Fogón Quillabambino');
    expect(delivery.businessAddress, 'Jr. Espinar 245, Quillabamba');
    expect(delivery.customerName, 'Usuario Demo');
  });

  test('un pedido enviado por el negocio le aparece y lo marca entregado', () async {
    final id = await dispatchedOrder();
    expect(carlos.activeDeliveries.map((order) => order.id), contains(id));

    expect(await carlos.markDelivered(deliveryById(id)), isNull);
    expect(deliveryById(id).status, OrderStatus.entregado);
    expect(carlos.history.first.id, id);

    // El negocio y el cliente ven el nuevo estado.
    await fogon.loadOrders();
    expect(fogon.orders.firstWhere((o) => o.id == id).status, OrderStatus.entregado);
    await state.session.login('demo@quillaexpress.test', 'demo123');
    expect(state.session.currentUserOrders.firstWhere((o) => o.id == id).status, OrderStatus.entregado);
  });

  test('en efectivo muestra cuánto cobrar; con Yape no cobra nada', () async {
    final cash = await dispatchedOrder();
    expect(CourierPanel.amountToCollect(deliveryById(cash)), 40.00);
    expect(deliveryById(cash).changeDue, 10.00);

    final yape = await dispatchedOrder(method: PaymentMethod.yapePlin);
    expect(CourierPanel.amountToCollect(deliveryById(yape)), isNull);
  });

  test('no puede marcar pedidos de otro repartidor', () async {
    await state.partners.approve('r2');
    final luis = CourierPanel(state.database, state.partners, courierEmail: 'repartidor@quillaexpress.test');
    await luis.loadOrders();
    expect(luis.activeDeliveries, isEmpty);

    // Intenta marcar QX-1042, que es de Carlos.
    final notMine = carlos.activeDeliveries.single;
    expect(await luis.markDelivered(notMine), 'Este pedido ya no está en camino contigo');
    await carlos.loadOrders();
    expect(carlos.activeDeliveries.single.status, OrderStatus.enCamino);
  });

  test('un pedido cancelado por el negocio pasa al historial', () async {
    final id = await dispatchedOrder();
    await fogon.loadOrders();
    await fogon.changeOrderStatus(fogon.orders.firstWhere((o) => o.id == id), OrderStatus.cancelado);
    await carlos.loadOrders();

    expect(carlos.activeDeliveries.map((order) => order.id), isNot(contains(id)));
    expect(deliveryById(id).status, OrderStatus.cancelado);
    expect(await carlos.markDelivered(deliveryById(id)), isNotNull);
  });

  test('un repartidor pendiente o suspendido no usa el panel', () async {
    final luis = CourierPanel(state.database, state.partners, courierEmail: 'repartidor@quillaexpress.test');
    expect(luis.isApproved, isFalse); // pendiente

    await state.partners.suspend('r1');
    expect(carlos.isApproved, isFalse);
    expect(await carlos.markDelivered(carlos.activeDeliveries.single), 'Tu cuenta de repartidor no está activa');
  });
}
