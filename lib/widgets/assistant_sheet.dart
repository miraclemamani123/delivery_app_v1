// lib/widgets/assistant_sheet.dart

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../data/assistant_context.dart';
import '../data/catalog_dao.dart';
import '../models/business.dart';
import '../models/chat_message.dart';
import '../models/user.dart';
import '../screens/business_detail_screen.dart';
import '../screens/product_detail_screen.dart';
import '../services/gemini_service.dart';
import 'active_order_banner.dart';
import 'app_state_scope.dart';
import 'partner_scope.dart';
import 'session_scope.dart';

/// Asistente QuillaExpress: chat con IA (Gemini) que conoce los negocios,
/// productos y pedidos en curso de la base, y muestra botones para abrir lo
/// que recomienda. Nunca agrega al carrito: el cliente lo hace desde el
/// detalle, donde siguen vigentes los límites y la regla de un negocio.
class AssistantSheet extends StatefulWidget {
  const AssistantSheet({super.key});

  /// Solo para clientes o sin sesión, y si la app tiene clave de la IA.
  static bool isAvailableFor(User? user) =>
      GeminiService.isConfigured && (user == null || user.role == UserRole.cliente);

  /// Abre el chat desde abajo. La conversación dura mientras está abierto.
  static Future<void> open(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => const AssistantSheet(),
      );

  @override
  State<AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<AssistantSheet> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <ChatMessage>[];
  bool _loading = false;

  /// Largo máximo de una pregunta (todo se envía en cada mensaje).
  static const int _maxQuestionLength = 300;

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  /// Prompt con los datos de este momento (pueden cambiar entre preguntas:
  /// un pedido que avanzó, un negocio aprobado).
  Future<String> _systemPrompt() async {
    final appState = AppStateScope.read(context);
    final session = SessionScope.read(context);
    final businesses = PartnerScope.read(context).approvedBusinesses;
    var bestSellers = const <({String productId, int units})>[];
    try {
      bestSellers = await CatalogDao(appState.database).bestSellers();
    } catch (error) {
      debugPrint('AssistantSheet: $error'); // sin "lo más pedido" igual responde
    }
    return AssistantContext.systemPrompt(
      businesses: businesses,
      bestSellers: bestSellers,
      user: session.currentUser,
      activeOrders: [
        for (final order in session.currentUserOrders)
          if (ActiveOrderBanner.isActive(order)) order,
      ],
    );
  }

  Future<void> _send([String? suggestion]) async {
    final text = (suggestion ?? _controller.text).trim();
    if (text.isEmpty || _loading) return;
    _controller.clear();

    // La IA recibe la conversación anterior (sin los avisos de error).
    final turns = [
      for (final message in _messages)
        if (!message.isError && message.text.isNotEmpty) (isUser: message.isUser, text: message.text),
      (isUser: true, text: text),
    ];
    final reply = ChatMessage.assistant();
    setState(() {
      _messages.addAll([ChatMessage.user(text), reply]);
      _loading = true;
    });
    _scrollDown();

    try {
      final systemPrompt = await _systemPrompt();
      await for (final chunk in GeminiService.chat(systemPrompt: systemPrompt, turns: turns)) {
        if (!mounted) return; // se cerró el chat: deja de escuchar
        setState(() => reply.text += chunk); // efecto máquina de escribir
        _scrollDown();
      }
      if (reply.text.trim().isEmpty) {
        reply
          ..text = 'No pude generar una respuesta. Intenta preguntarlo de otra forma.'
          ..isError = true;
      }
    } on GeminiException catch (error) {
      reply
        ..text = error.message
        ..isError = true;
    } finally {
      if (mounted) setState(() => _loading = false);
      _scrollDown();
    }
  }

  void _clear() => setState(_messages.clear);

  void _openLink(AssistantLink link) {
    final product = link.product;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => product == null
            ? BusinessDetailScreen(business: link.business)
            : ProductDetailScreen(product: product, business: link.business),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = SessionScope.of(context);
    final businesses = PartnerScope.of(context).approvedBusinesses;
    final name = session.currentUser?.name.split(' ').first;
    final hasActiveOrder = session.currentUserOrders.any(ActiveOrderBanner.isActive);

    final suggestions = [
      if (hasActiveOrder) '¿Cómo va mi pedido?',
      '¿Qué me recomiendas?',
      'Algo rico por menos de S/ 15',
      '¿Cómo pago con Yape?',
    ];

    return Padding(
      // El teclado no tapa el chat.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
              child: Row(
                children: [
                  const Icon(Icons.smart_toy_outlined, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Asistente QuillaExpress',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (_messages.isNotEmpty)
                    IconButton(
                      tooltip: 'Nueva conversación',
                      onPressed: _loading ? null : _clear,
                      icon: const Icon(Icons.restart_alt),
                    ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Responde una IA (Gemini de Google) con los datos de la app. Revisa el precio en el '
                'producto antes de pedir.',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            const Divider(height: 16),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                children: [
                  _Bubble(
                    message: ChatMessage.assistant(
                      '¡Hola${name == null ? '' : ', $name'}! Soy el asistente de QuillaExpress. '
                      'Pregúntame qué pedir, precios, envíos o cómo va tu pedido.',
                    ),
                    businesses: businesses,
                    onLink: _openLink,
                  ),
                  if (_messages.isEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final suggestion in suggestions)
                          ActionChip(
                            avatar: const Icon(Icons.auto_awesome, size: 18),
                            label: Text(suggestion),
                            onPressed: () => _send(suggestion),
                          ),
                      ],
                    ),
                  for (final message in _messages)
                    _Bubble(message: message, businesses: businesses, onLink: _openLink),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      enabled: !_loading,
                      maxLength: _maxQuestionLength,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Escribe tu pregunta...',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    tooltip: 'Enviar',
                    onPressed: _loading ? null : () => _send(),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Burbuja de un mensaje. Las respuestas de la IA muestran debajo los
/// botones de lo que recomendó.
class _Bubble extends StatelessWidget {
  final ChatMessage message;
  final List<Business> businesses;
  final ValueChanged<AssistantLink> onLink;

  const _Bubble({required this.message, required this.businesses, required this.onLink});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.isUser;
    final reply = isUser
        ? (text: message.text, links: const <AssistantLink>[])
        : AssistantContext.parse(message.text, businesses);

    final Color background;
    final Color foreground;
    if (isUser) {
      background = AppColors.primary;
      foreground = AppColors.textLight;
    } else if (message.isError) {
      background = theme.colorScheme.errorContainer;
      foreground = theme.colorScheme.onErrorContainer;
    } else {
      background = theme.colorScheme.surfaceContainerHighest;
      foreground = theme.colorScheme.onSurface;
    }

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(isUser ? 16 : 4),
                    bottomRight: Radius.circular(isUser ? 4 : 16),
                  ),
                ),
                child: reply.text.isEmpty
                    // Todavía no llega el primer pedacito.
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
                      )
                    : Text(reply.text, style: theme.textTheme.bodyMedium?.copyWith(color: foreground)),
              ),
              if (reply.links.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final link in reply.links)
                      ActionChip(
                        avatar: Icon(
                          link.product == null ? Icons.storefront_outlined : Icons.fastfood_outlined,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        label: Text(
                          link.product == null
                              ? link.business.name
                              : '${link.product!.name} · S/ ${link.product!.price.toStringAsFixed(2)}',
                        ),
                        onPressed: () => onLink(link),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
