// test/gemini_service_test.dart
//
// GeminiService con un cliente HTTP falso: arma bien la petición, junta los
// pedacitos del streaming y convierte los errores en mensajes claros.
// Nunca usa internet.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:app_delivey/services/gemini_service.dart';

/// Una línea SSE como las que envía Gemini.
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

void main() {
  late List<http.BaseRequest> requests;

  void fakeStream(List<String> lines, {int status = 200}) {
    GeminiService.clientFactory = () => MockClient.streaming((request, bodyStream) async {
          requests.add(request);
          return http.StreamedResponse(Stream.value(utf8.encode(lines.join())), status);
        });
  }

  setUp(() {
    requests = [];
    GeminiService.apiKey = 'clave-de-prueba';
    GeminiService.model = 'modelo-de-prueba';
  });

  tearDown(() {
    GeminiService.apiKey = '';
    GeminiService.clientFactory = http.Client.new;
  });

  test('sin clave no está configurado y no llama a nadie', () async {
    GeminiService.apiKey = '  ';
    fakeStream([sse('hola')]);

    expect(GeminiService.isConfigured, isFalse);
    await expectLater(
      GeminiService.chat(systemPrompt: 'p', turns: [(isUser: true, text: 'hola')]).toList(),
      throwsA(isA<GeminiException>()),
    );
    expect(requests, isEmpty);
  });

  test('chat junta los pedacitos y envía prompt, historial, clave y modelo', () async {
    fakeStream([sse('En la pestaña '), ': comentario que se ignora\n', sse('Mis Pedidos.')]);

    final chunks = await GeminiService.chat(
      systemPrompt: 'Eres el asistente',
      turns: [
        (isUser: true, text: '¿Dónde veo mis pedidos?'),
        (isUser: false, text: 'En Mis Pedidos.'),
        (isUser: true, text: '¿Y cómo lo sigo?'),
      ],
    ).toList();

    expect(chunks, ['En la pestaña ', 'Mis Pedidos.']);
    final request = requests.single as http.Request;
    expect(request.url.path, '/v1beta/models/modelo-de-prueba:streamGenerateContent');
    expect(request.url.queryParameters['alt'], 'sse');
    expect(request.headers['x-goog-api-key'], 'clave-de-prueba');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['systemInstruction']['parts'][0]['text'], 'Eres el asistente');
    expect([for (final turn in body['contents']) turn['role']], ['user', 'model', 'user']);
    expect(body['contents'][2]['parts'][0]['text'], '¿Y cómo lo sigo?');
  });

  test('cada código de error da un mensaje claro', () async {
    for (final (status, text) in [
      (400, 'no es válida'),
      (429, 'límite gratuito'),
      (503, 'saturada'),
      (404, 'modelo'),
    ]) {
      fakeStream(['{"error": {}}'], status: status);
      await expectLater(
        GeminiService.chat(systemPrompt: 'p', turns: [(isUser: true, text: 'hola')]).toList(),
        throwsA(isA<GeminiException>().having((e) => e.message, 'message', contains(text))),
      );
    }
  });

  test('sin internet avisa que no hay conexión', () async {
    GeminiService.clientFactory = () => MockClient((_) async => throw http.ClientException('Failed host lookup'));

    await expectLater(
      GeminiService.generate(systemPrompt: 'p', prompt: 'hola'),
      throwsA(isA<GeminiException>().having((e) => e.message, 'message', contains('Sin conexión'))),
    );
  });

  test('generate devuelve la respuesta completa sin espacios de sobra', () async {
    GeminiService.clientFactory = () => MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': '  Chicharrón crocante con camote.  '},
                    ],
                  },
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

    final text = await GeminiService.generate(systemPrompt: 'p', prompt: 'Chicharrón');

    expect(text, 'Chicharrón crocante con camote.');
    expect(requests.single.url.path, endsWith(':generateContent'));
  });

  test('una respuesta vacía (filtro de seguridad) se avisa', () async {
    GeminiService.clientFactory = () => MockClient((_) async => http.Response('{"candidates": []}', 200));

    await expectLater(
      GeminiService.generate(systemPrompt: 'p', prompt: 'hola'),
      throwsA(isA<GeminiException>()),
    );
  });
}
