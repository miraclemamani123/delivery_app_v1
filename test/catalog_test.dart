// test/catalog_test.dart
//
// Negocios, productos, categorías y favoritos leídos de la base de datos.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/data/catalog_dao.dart';
import 'package:app_delivey/data/mock_data.dart';
import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/screens/business_detail_screen.dart';
import 'package:app_delivey/screens/categories_screen.dart';
import 'package:app_delivey/screens/favorites_screen.dart';

import 'helpers/test_database.dart';

void main() {
  group('datos', () {
    late AppState state;

    setUp(() async => state = await openTestAppState());
    tearDown(() => state.database.close());

    test('los negocios y productos de la base coinciden con mock_data.dart', () {
      final approved = state.partners.approvedBusinesses;
      expect(approved.map((business) => business.id), ['b1', 'b2', 'b3', 'b4']);

      for (final expected in MockData.businesses) {
        final business = approved.firstWhere((business) => business.id == expected.id);
        expect(business.name, expected.name);
        expect(business.category, expected.category);
        expect(business.deliveryFee, expected.deliveryFee);
        expect(business.deliveryTime, expected.deliveryTime);
        expect(business.location, expected.location);
        expect(business.products.map((product) => product.id), expected.products.map((product) => product.id));
        for (var i = 0; i < expected.products.length; i++) {
          expect(business.products[i].price, expected.products[i].price);
          expect(business.products[i].maxPerOrder, expected.products[i].maxPerOrder);
        }
      }
    });

    test('un producto cambiado en la base se ve al volver a leer', () async {
      await state.database.db.update('products', {'price_cents': 1950}, where: 'id = 1');
      await state.partners.load();
      final chicharron = state.partners.approvedBusinesses.first.products.first;
      expect(chicharron.price, 19.50);
    });

    test('categorías: todas para el registro, y solo las que tienen negocios para filtrar', () async {
      expect(state.partners.categories, containsAll(MockData.businessCategories));
      expect(state.partners.categoriesWithBusinesses, ['Restaurante', 'Panadería', 'Frutas y Verduras', 'Farmacia']);

      await state.partners.approve('b5');
      expect(state.partners.categoriesWithBusinesses, contains('Juguería'));
    });

    test('los favoritos son de cada usuario y se guardan en la base', () async {
      final session = state.session;
      expect(session.favoriteBusinessIds, isEmpty); // sin sesión

      await session.login('demo@quillaexpress.test', 'demo123');
      expect(session.favoriteBusinessIds, {'b1', 'b3'});

      expect(await session.toggleFavorite('b2'), isNull);
      expect(await session.toggleFavorite('b1'), isNull);
      expect(session.favoriteBusinessIds, {'b2', 'b3'});

      // Otro usuario no los ve.
      session.logout();
      await session.login('admin@quillaexpress.test', 'admin123');
      expect(session.favoriteBusinessIds, isEmpty);

      // Al volver a entrar, siguen guardados.
      session.logout();
      await session.login('demo@quillaexpress.test', 'demo123');
      expect(session.favoriteBusinessIds, {'b2', 'b3'});
    });

    test('lo más pedido suma unidades de pedidos no cancelados (GROUP BY)', () async {
      final bestSellers = await CatalogDao(state.database).bestSellers();
      // QX-1038: 6 Pan de Yuca y 1 Queque; QX-1042: 2 Chicharrón y 1 Jugo.
      // QX-1031 (Alcohol en Gel) está cancelado: no cuenta.
      expect(bestSellers.first.units, 6);
      expect(bestSellers.map((seller) => seller.units), [6, 2, 1, 1]);
      final alcohol = MockData.businesses[3].products.firstWhere((p) => p.name == 'Alcohol en Gel 250ml');
      expect(bestSellers.map((seller) => seller.productId), isNot(contains(alcohol.id)));
    });

    test('sin sesión no se pueden guardar favoritos', () async {
      expect(await state.session.toggleFavorite('b1'), isNotNull);
    });
  });

  group('pantallas', () {
    late AppState state;

    Future<void> open(WidgetTester tester, Widget screen, {bool loggedIn = false}) async {
      tester.view.physicalSize = const Size(500, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      state = await openTestAppState();
      if (loggedIn) await state.session.login('demo@quillaexpress.test', 'demo123');
      await tester.pumpWidget(QuillaExpressApp(state: state));
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute(builder: (_) => screen));
      await tester.pumpAndSettle();
    }

    testWidgets('Favoritos sin sesión pide iniciar sesión', (tester) async {
      await open(tester, const FavoritesScreen());
      expect(find.text('Inicia sesión para ver y guardar tus favoritos.'), findsOneWidget);
      expect(find.text('Restaurante El Fogón Quillabambino'), findsNothing);
    });

    testWidgets('Favoritos con sesión muestra los del usuario', (tester) async {
      await open(tester, const FavoritesScreen(), loggedIn: true);
      expect(find.text('Restaurante El Fogón Quillabambino'), findsOneWidget);
      expect(find.text('Frutería La Quillabambina'), findsOneWidget);
      expect(find.text('Panadería Selva Dorada'), findsNothing);
    });

    testWidgets('el corazón del negocio guarda el favorito', (tester) async {
      await open(
        tester,
        BusinessDetailScreen(business: MockData.businesses[1]), // Panadería, no es favorito
        loggedIn: true,
      );
      await tester.tap(find.byTooltip('Agregar a favoritos'));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Quitar de favoritos'), findsOneWidget);
      expect(find.text('Agregado a favoritos'), findsOneWidget);
      final rows = await state.database.db.query('favorites', where: 'business_id = 2');
      expect(rows, hasLength(1));
    });

    testWidgets('Categorías filtra con los datos de la base', (tester) async {
      await open(tester, const CategoriesScreen());
      await tester.tap(find.text('Farmacia').first);
      await tester.pumpAndSettle();

      expect(find.text('Farmacia San Martín'), findsOneWidget);
      expect(find.text('Restaurante El Fogón Quillabambino'), findsNothing);
    });
  });
}
