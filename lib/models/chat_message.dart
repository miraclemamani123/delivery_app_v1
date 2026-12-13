// lib/models/chat_message.dart

/// Un mensaje del chat con el Asistente QuillaExpress. Solo vive en memoria
/// mientras el chat está abierto (no se guarda en la base).
class ChatMessage {
  final bool isUser;

  /// No es final: la respuesta de la IA crece mientras llegan los pedacitos.
  /// En las respuestas guarda el texto original, con las marcas [[p12]].
  String text;

  /// true si es un aviso de error (no se reenvía a la IA como conversación).
  bool isError;

  ChatMessage.user(this.text)
      : isUser = true,
        isError = false;

  ChatMessage.assistant([this.text = ''])
      : isUser = false,
        isError = false;
}
