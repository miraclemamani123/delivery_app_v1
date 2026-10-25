// test/business_panel_test.dart
//
// Panel del negocio: productos (agregar, editar, borrar) y pedidos recibidos
// (en camino con repartidor automático, entregado, cancelado), en la base.

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business_panel.dart';
import 'package:app_delivey/models/order.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;
  late BusinessPanel fogon; // dueño de b1 (aprobado)

  const draft = (
    name: 'Inchicapi de Gallina',
    description: 'Sopa de gallina con maní y yuca.',
    price: 15.50,
    maxPerOrder: 4,
  );

  setUp(() async {
    state = await openTestAppState();
    fogon = BusinessPanel(state.database, state.partners, ownerEmail: 'fogon@quillaexpress.test');
    await fogon.loadOrders();
  });
  tearDown(() => state.database.close());

  /// Hace un pedido del Usuario Demo al Fogón y devuelve su número.
  Future<String> placeDemoOrder() async {
    await state.session.login('demo@quillaexpress.test', 'demo123');
    final business = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b1');
    state.cart.add(business.products.first, business, quantity: 2);
    final result = await state.session.placeOrder(
      cart: state.cart,
      address: 'Av. Ejemplo 100, Quillabamba',
      reference: 'Casa azul',
      method: PaymentMethod.yapePlin,
    );
    state.cart.clear();
    state.session.logout();
    await fogon.loadOrders();
    return result.order!.id;
  }

  Order orderById(String id) => fogon.orders.firstWhere((order) => order.id == id);

  group('productos', () {
    test('el panel muestra los productos de su negocio', () {
      expect(fogon.isApproved, isTrue);
      expect(fogon.business!.name, 'Restaurante El Fogón Quillabambino');
      expect(fogon.products.map((product) => product.id), ['p1', 'p2', 'p3', 'p11', 'p12']);
    });

    test('agregar un producto lo guarda y aparece en el Home', () async {
      expect(await fogon.addProduct(draft), isNull);

      final added = fogon.products.last;
      expect(added.name, 'Inchicapi de Gallina');
      expect(added.price, 15.50);
      expect(added.maxPerOrder, 4);
      expect(added.imageUrl, isNull);
      final inHome = state.partners.approvedBusinesses.first.products;
      expect(inHome.map((product) => product.name), contains('Inchicapi de Gallina'));
    });

    test('editar cambia nombre, precio y máximo', () async {
      expect(
        await fogon.updateProduct('p1', (name: 'Chicharrón Especial', description: 'Con doble yuca.', price: 20.00, maxPerOrder: 2)),
        isNull,
      );
      final edited = fogon.products.first;
      expect(edited.name, 'Chicharrón Especial');
      expect(edited.price, 20.00);
      expect(edited.maxPerOrder, 2);
    });

    test('borrar un producto conserva el historial de los pedidos', () async {
      expect(await fogon.deleteProduct('p1'), isNull);
      expect(fogon.products.map((product) => product.id), isNot(contains('p1')));

      // QX-1042 tenía 2 chicharrones: el pedido sigue diciendo lo mismo.
      expect(orderById('QX-1042').items, contains('2 x Chicharrón de Cerdo'));
    });

    test('validaciones: nombre, precio y máximo de 1 a 10', () async {
      expect(await fogon.addProduct((name: ' ', description: 'x', price: 5, maxPerOrder: 2)), isNotNull);
      expect(await fogon.addProduct((name: 'Agua', description: 'x', price: 0, maxPerOrder: 2)), isNotNull);
      expect(await fogon.addProduct((name: 'Agua', description: 'x', price: 2, maxPerOrder: 11)), isNotNull);
      expect(fogon.products.length, 5);
    });

    test('un nombre repetido en el mismo negocio tiene un mensaje claro', () async {
      final error = await fogon.addProduct(
        (name: 'Chicharrón de Cerdo', description: 'Otro', price: 10, maxPerOrder: 2),
      );
      expect(error, 'Ya tienes un producto con ese nombre');
    });

    test('un negocio no puede tocar productos de otro', () async {
      // p4 es el Pan de Yuca de la Panadería.
      expect(await fogon.deleteProduct('p4'), 'No se encontró el producto');
      expect(await fogon.updateProduct('p4', draft), 'No se encontró el producto');
      final panaderia = state.partners.approvedBusinesses.firstWhere((b) => b.id == 'b2');
      expect(panaderia.products.first.name, 'Pan de Yuca');
    });

    test('un negocio pendiente no usa el panel', () async {
      final pending = BusinessPanel(state.database, state.partners, ownerEmail: 'negocio@quillaexpress.test');
      expect(pending.isApproved, isFalse);
      expect(await pending.addProduct(draft), 'Tu negocio no está activo');
    });
  });

  group('pedidos', () {
    test('ve solo los pedidos de su negocio, con el nombre del cliente', () {
      expect(fogon.orders.map((order) => order.id), ['QX-1042']);
      expect(fogon.orders.single.customerName, 'Usuario Demo');
      expect(fogon.orders.single.courierName, 'Carlos Demo');
    });

    test('en camino asigna automáticamente un repartidor aprobado', () async {
      final id = await placeDemoOrder();
      expect(orderById(id).status, OrderStatus.enPreparacion);
      expect(orderById(id).courierName, isNull);

      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.enCamino), isNull);
      expect(orderById(id).status, OrderStatus.enCamino);
      expect(orderById(id).courierName, 'Carlos Demo');

      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.entregado), isNull);
      expect(orderById(id).status, OrderStatus.entregado);
    });

    test('elige al repartidor aprobado con menos pedidos en camino', () async {
      // Luis (r2) se aprueba: Carlos ya lleva QX-1042, así que le toca a Luis.
      await state.partners.approve('r2');
      final id = await placeDemoOrder();

      await fogon.changeOrderStatus(orderById(id), OrderStatus.enCamino);
      expect(orderById(id).courierName, 'Luis Demo');
    });

    test('sin repartidores aprobados no sale "en camino"', () async {
      final id = await placeDemoOrder();
      await state.partners.suspend('r1');

      final error = await fogon.changeOrderStatus(orderById(id), OrderStatus.enCamino);
      expect(error, 'No hay repartidores disponibles por ahora');
      expect(orderById(id).status, OrderStatus.enPreparacion);
    });

    test('se puede cancelar; entregado y cancelado son finales', () async {
      final id = await placeDemoOrder();
      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.cancelado), isNull);
      expect(await fogon.changeOrderStatus(orderById(id), OrderStatus.enCamino), isNotNull);
      expect(BusinessPanel.nextStatuses(OrderStatus.entregado), isEmpty);
      expect(BusinessPanel.nextStatuses(OrderStatus.cancelado), isEmpty);
    });

    test('el cliente ve el nuevo estado al volver a entrar', () async {
      final id = await placeDemoOrder();
      await fogon.changeOrderStatus(orderById(id), OrderStatus.enCamino);

      await state.session.login('demo@quillaexpress.test', 'demo123');
      final order = state.session.currentUserOrders.firstWhere((order) => order.id == id);
      expect(order.status, OrderStatus.enCamino);
    });

    test('pedidos activos: solo en preparación o en camino', () async {
      await placeDemoOrder();
      expect(fogon.activeOrders.map((order) => order.status),
          everyElement(isIn([OrderStatus.enPreparacion, OrderStatus.enCamino])));
      expect(fogon.activeOrders.length, 2); // QX-1042 en camino y el nuevo
    });
  });
}
