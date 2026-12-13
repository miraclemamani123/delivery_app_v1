// lib/services/gemini_service.dart

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Un turno de la conversación con Gemini: lo que escribió el usuario
/// (isUser true) o lo que respondió la IA.
typedef GeminiTurn = ({bool isUser, String text});

/// Error de Gemini con un mensaje claro para mostrar en pantalla.
class GeminiException implements Exception {
  final String message;

  const GeminiException(this.message);

  @override
  String toString() => message;
}

/// Conexión con Gemini (IA de Google) por HTTP, sin Firebase.
/// Basado en el taller "Chatbot con Gemini en Flutter" (exposición de Linder).
///
/// La clave NUNCA se escribe en el código: se pasa al ejecutar con
/// `flutter run --dart-define=GEMINI_API_KEY=tu_clave`. Sin clave, la app
/// oculta el asistente y todo sigue como antes. Nunca cierra la app.
class GeminiService {
  /// Clave de Google AI Studio. Vacía si no se pasó al ejecutar.
  /// Las pruebas la cambian.
  static String apiKey = const String.fromEnvironment('GEMINI_API_KEY');

  /// Modelo; se puede cambiar con --dart-define=GEMINI_MODEL=otro si Google
  /// retira este (ver ai.google.dev/gemini-api/docs/models).
  static String model = const String.fromEnvironment('GEMINI_MODEL', defaultValue: 'gemini-3.6-flash');

  /// Crea el cliente HTTP. Las pruebas ponen uno falso (MockClient), así
  /// nunca usan internet.
  static http.Client Function() clientFactory = http.Client.new;

  /// Si la respuesta no empieza a llegar en este tiempo, se avisa.
  static const Duration timeout = Duration(seconds: 30);

  /// true si se puede usar la IA (hay clave).
  static bool get isConfigured => apiKey.trim().isNotEmpty;

  const GeminiService._();

  static Uri _uri(String method, {bool stream = false}) => Uri.https(
        'generativelanguage.googleapis.com',
        '/v1beta/models/$model:$method',
        stream ? {'alt': 'sse'} : null, // sse: la respuesta llega en pedacitos
      );

  static String _body(String systemPrompt, List<GeminiTurn> turns) => jsonEncode({
        'systemInstruction': {
          'parts': [
            {'text': systemPrompt},
          ],
        },
        // La API no recuerda nada: en cada pregunta se reenvía la conversación.
        'contents': [
          for (final turn in turns)
            {
              'role': turn.isUser ? 'user' : 'model',
              'parts': [
                {'text': turn.text},
              ],
            },
        ],
      });

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'x-goog-api-key': apiKey.trim(),
      };

  /// Texto de una respuesta de Gemini (o de un pedacito del streaming).
  @visibleForTesting
  static String textFrom(Object? json) {
    if (json is! Map) return '';
    final candidates = json['candidates'];
    if (candidates is! List || candidates.isEmpty) return '';
    final content = (candidates.first as Map?)?['content'];
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List) return '';
    return parts.map((part) => part is Map ? (part['text'] ?? '') : '').join();
  }

  /// Responde a la conversación [turns] (la última es la pregunta del
  /// usuario). Entrega el texto en pedacitos mientras Gemini lo escribe.
  /// Si algo falla lanza [GeminiException] con un mensaje claro.
  static Stream<String> chat({required String systemPrompt, required List<GeminiTurn> turns}) async* {
    if (!isConfigured) throw const GeminiException('El asistente no está configurado en esta app.');
    final client = clientFactory();
    try {
      final request = http.Request('POST', _uri('streamGenerateContent', stream: true))
        ..headers.addAll(_headers)
        ..body = _body(systemPrompt, turns);
      final response = await client.send(request).timeout(timeout);
      if (response.statusCode != 200) {
        final body = await response.stream.bytesToString();
        debugPrint('Gemini ${response.statusCode}: $body');
        throw GeminiException(message(response.statusCode));
      }
      // Cada línea útil llega como:  data: {"candidates":[...]}
      final lines = response.stream.transform(utf8.decoder).transform(const LineSplitter());
      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        final text = textFrom(jsonDecode(line.substring(5).trim()));
        if (text.isNotEmpty) yield text;
      }
    } on GeminiException {
      rethrow;
    } catch (error) {
      throw GeminiException(_connectionMessage(error));
    } finally {
      client.close();
    }
  }

  /// Una sola respuesta completa, sin conversación (por ejemplo, sugerir la
  /// descripción de un producto). Lanza [GeminiException] si falla.
  static Future<String> generate({required String systemPrompt, required String prompt}) async {
    if (!isConfigured) throw const GeminiException('El asistente no está configurado en esta app.');
    final client = clientFactory();
    try {
      final response = await client
          .post(
            _uri('generateContent'),
            headers: _headers,
            body: _body(systemPrompt, [(isUser: true, text: prompt)]),
          )
          .timeout(timeout);
      if (response.statusCode != 200) {
        debugPrint('Gemini ${response.statusCode}: ${response.body}');
        throw GeminiException(message(response.statusCode));
      }
      final text = textFrom(jsonDecode(utf8.decode(response.bodyBytes))).trim();
      if (text.isEmpty) throw const GeminiException('La IA no pudo generar una respuesta. Inténtalo de nuevo.');
      return text;
    } on GeminiException {
      rethrow;
    } catch (error) {
      throw GeminiException(_connectionMessage(error));
    } finally {
      client.close();
    }
  }

  static String _connectionMessage(Object error) {
    debugPrint('GeminiService: $error');
    if (error is TimeoutException) return 'La IA tardó demasiado en responder. Inténtalo de nuevo.';
    if (error is http.ClientException) return 'Sin conexión a internet. Revisa tu conexión e inténtalo de nuevo.';
    return 'No se pudo hablar con la IA. Inténtalo de nuevo.';
  }

  /// Mensaje claro para cada código de error de la API (los del taller).
  static String message(int statusCode) => switch (statusCode) {
        400 => 'La clave de la IA no es válida. Revisa GEMINI_API_KEY.',
        403 => 'La clave de la IA no tiene permiso. Genera otra en Google AI Studio.',
        404 => 'El modelo de IA ya no existe. Cambia GEMINI_MODEL por uno vigente.',
        429 => 'Se alcanzó el límite gratuito de la IA. Espera un minuto e inténtalo de nuevo.',
        500 || 503 => 'La IA está saturada en este momento. Inténtalo en unos segundos.',
        _ => 'La IA respondió con un error ($statusCode). Inténtalo de nuevo.',
      };
}
