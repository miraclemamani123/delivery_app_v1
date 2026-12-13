// test/assistant_context_test.dart
//
// El prompt del asistente usa los datos reales de la base (sin datos
// privados) y las marcas [[p12]] / [[b3]] de la respuesta se convierten en
// botones solo si existen.

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/core/constants/app_limits.dart';
import 'package:app_delivey/data/assistant_context.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/business.dart';
import 'package:app_delivey/models/order.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;
  late List<Business> businesses;

  setUp(() async {
    state = await openTestAppState();
    businesses = state.partners.approvedBusinesses;
  });

  group('systemPrompt', () {
    test('incluye los negocios aprobados con sus productos, precios y códigos', () {
      final prompt = AssistantContext.systemPrompt(businesses: businesses);
      final fogon = businesses.firstWhere((business) => business.id == 'b1');
      final product = fogon.products.first;

      expect(prompt, contains('[[b1]] ${fogon.name}'));
      expect(prompt, contains('[[${product.id}]] ${product.name} · S/ ${product.price.toStringAsFixed(2)}'));
      expect(prompt, contains('${AppLimits.maxPerOrder} unidades'));
      expect(prompt, isNot(contains('Juguería La Cocona Feliz'))); // pendiente: no se ofrece
      expect(prompt, contains('No ha iniciado sesión'));
    });

    test('con sesión: pedidos en curso, pero nunca teléfono, dirección ni clave', () async {
      await state.session.login('demo@quillaexpress.test', 'demo123');
      final user = state.session.currentUser!;
      final active = [
        for (final order in state.session.currentUserOrders)
          if (order.status != OrderStatus.entregado && order.status != OrderStatus.cancelado) order,
      ];

      expect(active, isNotEmpty); // el de ejemplo que va en camino
      final prompt = AssistantContext.systemPrompt(businesses: businesses, user: user, activeOrders: active);

      expect(prompt, contains('Se llama Usuario.'));
      for (final order in active) {
        expect(prompt, contains('Pedido en curso ${order.id}'));
        if (order.address != null) expect(prompt, isNot(contains(order.address!)));
      }
      expect(prompt, isNot(contains(user.phone)));
      expect(prompt, isNot(contains(user.email)));
      expect(prompt, isNot(contains('demo123')));
    });

    test('lo más pedido solo nombra productos que existen', () {
      final product = businesses.first.products.first;
      final prompt = AssistantContext.systemPrompt(
        businesses: businesses,
        bestSellers: [(productId: product.id, units: 9), (productId: 'p999', units: 5)],
      );

      expect(prompt, contains('LO MÁS PEDIDO: ${product.name} [[${product.id}]]'));
      expect(prompt, isNot(contains('p999')));
    });
  });

  group('parse', () {
    test('quita las marcas y crea botones del producto y del negocio', () {
      final fogon = businesses.firstWhere((business) => business.id == 'b1');
      final product = fogon.products.first;

      final reply = AssistantContext.parse(
        'Te recomiendo ${product.name} [[${product.id}]] de ${fogon.name} [[b1]].',
        businesses,
      );

      expect(reply.text, 'Te recomiendo ${product.name} de ${fogon.name}.');
      expect(reply.links, hasLength(2));
      expect(reply.links[0].product?.id, product.id);
      expect(reply.links[0].business.id, 'b1');
      expect(reply.links[1].product, isNull);
    });

    test('un código inventado no crea botón y los repetidos no se duplican', () {
      final product = businesses.first.products.first;

      final reply = AssistantContext.parse(
        'Pizza [[p999]], ${product.name} [[${product.id}]] y otra vez [[${product.id}]]. Farmacia [[b5]]',
        businesses,
      );

      expect(reply.links.map((link) => link.product?.id), [product.id]);
      expect(reply.text, isNot(contains('[[')));
    });

    test('mientras llega la respuesta oculta la marca a medio escribir', () {
      expect(AssistantContext.parse('Prueba el pan [[p', businesses).text, 'Prueba el pan');
      expect(AssistantContext.parse('Prueba el pan [[p1', businesses).text, 'Prueba el pan');
    });

    test('quita el Markdown que se cuele', () {
      final reply = AssistantContext.parse('**Opciones:**\n* Pan\n- Café', businesses);

      expect(reply.text, 'Opciones:\n• Pan\n• Café');
    });

    test('no pasa de ${AssistantContext.maxLinks} botones', () {
      final ids = [
        for (final business in businesses)
          for (final product in business.products) '[[${product.id}]]',
      ];

      expect(AssistantContext.parse(ids.join(' '), businesses).links, hasLength(AssistantContext.maxLinks));
    });
  });
}
