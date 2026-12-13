// test/assistant_sheet_test.dart
//
// Asistente QuillaExpress en el Inicio: se oculta sin clave, responde a
// pedacitos con botones que abren el producto, y los errores no cierran
// nada. Gemini es falso: nunca usa internet.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/product.dart';
import 'package:app_delivey/models/user.dart';
import 'package:app_delivey/screens/product_detail_screen.dart';
import 'package:app_delivey/services/gemini_service.dart';
import 'package:app_delivey/widgets/assistant_sheet.dart';

import 'helpers/test_database.dart';

String sse(String text) => 'data: ${jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text},
            ],
          },
        },
      ],
    })}\n\n';

/// El campo del chat (el Inicio también tiene el buscador).
final chatField = find.descendant(of: find.byType(AssistantSheet), matching: find.byType(TextField));

void main() {
  late AppState state;
  late List<http.Request> requests;

  /// Gemini falso que responde [chunks] (o el código [status]).
  void fakeGemini(List<String> chunks, {int status = 200}) {
    GeminiService.apiKey = 'clave-de-prueba';
    GeminiService.clientFactory = () => MockClient.streaming((request, _) async {
          requests.add(request as http.Request);
          return http.StreamedResponse(Stream.value(utf8.encode(chunks.map(sse).join())), status);
        });
  }

  Future<void> openHome(WidgetTester tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    requests = [];
    state = await openTestAppState();
  }

  Future<void> pumpHome(WidgetTester tester) async {
    await tester.pumpWidget(QuillaExpressApp(state: state));
    await tester.pumpAndSettle();
  }

  tearDown(() => GeminiService.apiKey = '');

  testWidgets('sin clave no aparece el robot', (tester) async {
    await openHome(tester);
    await pumpHome(tester);

    expect(find.byIcon(Icons.smart_toy_outlined), findsNothing);
  });

  test('solo para clientes o sin sesión', () {
    GeminiService.apiKey = 'clave';
    const base = User(name: 'X', email: 'x@quillaexpress.test', phone: '900000000', password: 'x');

    expect(AssistantSheet.isAvailableFor(null), isTrue);
    expect(AssistantSheet.isAvailableFor(base), isTrue);
    for (final role in [UserRole.negocio, UserRole.repartidor, UserRole.superadmin]) {
      expect(
        AssistantSheet.isAvailableFor(
          User(name: 'X', email: 'x@quillaexpress.test', phone: '900000000', password: 'x', role: role),
        ),
        isFalse,
      );
    }
  });

  testWidgets('responde con un botón que abre el producto recomendado', (tester) async {
    await openHome(tester);
    final Product product = state.partners.approvedBusinesses.first.products.first;
    fakeGemini(['Te recomiendo ', '${product.name} [[${product.id}]]', ', ¡es lo más pedido!']);
    await pumpHome(tester);

    await tester.tap(find.byIcon(Icons.smart_toy_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Asistente QuillaExpress'), findsOneWidget);

    await tester.tap(find.text('¿Qué me recomiendas?'));
    await tester.pumpAndSettle();

    expect(find.text('Te recomiendo ${product.name}, ¡es lo más pedido!'), findsOneWidget);
    expect(find.textContaining('[['), findsNothing);
    // El prompt lleva los datos reales de la base.
    final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(body['systemInstruction']['parts'][0]['text'], contains('[[${product.id}]] ${product.name}'));

    await tester.tap(find.text('${product.name} · S/ ${product.price.toStringAsFixed(2)}'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductDetailScreen), findsOneWidget);
  });

  testWidgets('recuerda la conversación anterior', (tester) async {
    await openHome(tester);
    fakeGemini(['Hola, ¿qué se te antoja?']);
    await pumpHome(tester);
    await tester.tap(find.byIcon(Icons.smart_toy_outlined));
    await tester.pumpAndSettle();

    await tester.enterText(chatField, 'Hola');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    await tester.enterText(chatField, 'Algo dulce');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();

    final contents = (jsonDecode(requests.last.body) as Map<String, dynamic>)['contents'] as List;
    expect([for (final turn in contents) turn['parts'][0]['text']], ['Hola', 'Hola, ¿qué se te antoja?', 'Algo dulce']);
  });

  testWidgets('un error se muestra en el chat y se puede seguir escribiendo', (tester) async {
    await openHome(tester);
    fakeGemini([], status: 429);
    await pumpHome(tester);
    await tester.tap(find.byIcon(Icons.smart_toy_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.text('¿Cómo pago con Yape?'));
    await tester.pumpAndSettle();

    expect(find.textContaining('límite gratuito'), findsOneWidget);
    final field = tester.widget<TextField>(chatField);
    expect(field.enabled, isTrue);
  });
}
