// test/product_description_ai_test.dart
//
// "Sugerir descripción con IA" en el formulario de producto del negocio:
// se oculta sin clave, pide el nombre, rellena la descripción (con
// "Deshacer") y los errores no borran lo escrito. Gemini es falso.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:app_delivey/data/assistant_context.dart';
import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/screens/business_panel_screen.dart';
import 'package:app_delivey/services/gemini_service.dart';

import 'helpers/test_database.dart';

void main() {
  const button = 'Sugerir descripción con IA';
  late AppState state;
  late List<http.Request> requests;

  final nameField = find.widgetWithText(TextFormField, 'Nombre del producto');
  final descriptionField = find.widgetWithText(TextFormField, 'Descripción');
  String description(WidgetTester tester) => tester.widget<TextFormField>(descriptionField).controller!.text;

  void fakeGemini(String text, {int status = 200}) {
    GeminiService.apiKey = 'clave-de-prueba';
    GeminiService.clientFactory = () => MockClient((request) async {
          requests.add(request);
          return http.Response.bytes(
            utf8.encode(jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': text},
                    ],
                  },
                },
              ],
            })),
            status,
          );
        });
  }

  /// Panel de El Fogón → Productos → Agregar producto.
  Future<void> openForm(WidgetTester tester) async {
    tester.view.physicalSize = const Size(500, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await state.session.login('fogon@quillaexpress.test', 'demo123');
    await tester.pumpWidget(QuillaExpressApp(state: state));
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(MaterialPageRoute(builder: (_) => const BusinessPanelScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Productos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agregar producto'));
    await tester.pumpAndSettle();
  }

  setUp(() async {
    requests = [];
    state = await openTestAppState();
  });

  tearDown(() => GeminiService.apiKey = '');

  testWidgets('sin clave no aparece el botón', (tester) async {
    await openForm(tester);

    expect(find.text(button), findsNothing);
  });

  testWidgets('sin nombre pide escribirlo y no llama a la IA', (tester) async {
    fakeGemini('No debería llegar');
    await openForm(tester);

    await tester.tap(find.text(button));
    await tester.pump();

    expect(find.text('Primero escribe el nombre del producto.'), findsOneWidget);
    expect(requests, isEmpty);
  });

  testWidgets('rellena la descripción con el nombre, precio y negocio; "Deshacer" la devuelve', (tester) async {
    fakeGemini('"Sopa espesa de gallina con maní, como en casa."');
    await openForm(tester);
    await tester.enterText(nameField, 'Inchicapi de Gallina');
    await tester.enterText(find.widgetWithText(TextFormField, 'Precio'), '15.50');
    await tester.enterText(descriptionField, 'Mi texto');

    await tester.tap(find.text(button));
    await tester.pumpAndSettle();

    expect(description(tester), 'Sopa espesa de gallina con maní, como en casa.');
    final body = jsonDecode(requests.single.body) as Map<String, dynamic>;
    final prompt = body['contents'][0]['parts'][0]['text'] as String;
    expect(prompt, contains('Inchicapi de Gallina'));
    expect(prompt, contains('S/ 15.50'));
    expect(prompt, contains('Fogón'));

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(description(tester), 'Mi texto');
  });

  testWidgets('si la IA falla, avisa y no borra lo escrito', (tester) async {
    fakeGemini('', status: 503);
    await openForm(tester);
    await tester.enterText(nameField, 'Inchicapi de Gallina');
    await tester.enterText(descriptionField, 'Mi texto');

    await tester.tap(find.text(button));
    await tester.pumpAndSettle();

    expect(find.textContaining('saturada'), findsOneWidget);
    expect(description(tester), 'Mi texto');
  });

  test('cleanDescription quita comillas y Markdown y recorta lo largo', () {
    expect(AssistantContext.cleanDescription('  **“Pan  de\nyema.”**  '), 'Pan de yema.');
    final long = AssistantContext.cleanDescription('palabra ' * 60);
    expect(long.length, lessThanOrEqualTo(AssistantContext.maxDescriptionLength + 1));
    expect(long, endsWith('…'));
  });
}
