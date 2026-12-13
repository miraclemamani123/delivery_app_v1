// lib/data/assistant_context.dart

import '../core/constants/app_limits.dart';
import '../models/business.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../models/user.dart';
import 'mock_data.dart';

/// Un botón debajo de la respuesta del asistente: abre el detalle del
/// producto (si [product] no es null) o del negocio.
typedef AssistantLink = ({Business business, Product? product});

/// Respuesta del asistente lista para mostrar: el texto sin las marcas y
/// los botones de lo que recomendó.
typedef AssistantReply = ({String text, List<AssistantLink> links});

/// Lo que el Asistente QuillaExpress sabe de la app: arma el prompt con los
/// datos reales de la base y convierte las marcas [[p12]] / [[b3]] de su
/// respuesta en botones.
///
/// A Google solo se envía el catálogo (público) y, de los pedidos en curso
/// del usuario, número, negocio, productos, estado y total. Nunca teléfono,
/// dirección, claves ni datos de pago.
class AssistantContext {
  const AssistantContext._();

  /// Máximo de botones debajo de una respuesta.
  static const int maxLinks = 4;

  static String _soles(double amount) => 'S/ ${amount.toStringAsFixed(2)}';

  /// Prompt de sistema: rol, reglas y datos actuales de la app.
  static String systemPrompt({
    required List<Business> businesses,
    List<({String productId, int units})> bestSellers = const [],
    User? user,
    List<Order> activeOrders = const [],
  }) {
    final productNames = {
      for (final business in businesses)
        for (final product in business.products) product.id: product.name,
    };
    final buffer = StringBuffer()
      ..writeln('Eres el Asistente de QuillaExpress, una app de delivery de Quillabamba (Cusco, Perú).')
      ..writeln()
      ..writeln('REGLAS')
      ..writeln('- Responde en español, amable y breve: máximo 4 frases o una lista corta.')
      ..writeln('- Escribe texto plano, sin Markdown (nada de asteriscos ni almohadillas).')
      ..writeln('- Usa SOLO los negocios, productos y precios de los DATOS. Nunca inventes productos, '
          'precios, ofertas, descuentos ni horarios. Si algo no está en los datos, dilo.')
      ..writeln('- Cada vez que menciones un producto escribe su código justo después del nombre, '
          'así: Chicharrón [[p3]]. Para un negocio: Panadería [[b2]]. La app los convierte en botones.')
      ..writeln('- No puedes agregar al carrito, pagar ni cancelar pedidos: indica que toque el botón '
          'del producto para verlo y agregarlo.')
      ..writeln('- Si preguntan algo ajeno a QuillaExpress, di amablemente que solo ayudas con la app.')
      ..writeln()
      ..writeln('CÓMO FUNCIONA LA APP')
      ..writeln('- Un pedido es de un solo negocio. Si el carrito tiene productos de otro negocio, '
          'la app ofrece vaciarlo.')
      ..writeln('- Cada producto tiene su máximo de unidades y el pedido completo un tope de '
          '${AppLimits.maxPerOrder} unidades (el repartidor no puede llevar más). Para más, '
          '"Pedido especial".')
      ..writeln('- Para pagar hay que iniciar sesión con una cuenta de cliente. Pagos: efectivo '
          '(con vuelto), Yape/Plin o tarjeta. En el celular se confirma con huella o PIN.')
      ..writeln('- El punto de entrega se marca en el mapa del pago o con "Usar mi ubicación actual".')
      ..writeln('- Los pedidos se ven en el menú lateral, "Mis Pedidos", con "Seguir mi pedido" '
          'para ver al repartidor en el mapa.')
      ..writeln('- Estados: En preparación, Listo para recoger, En camino, Entregado o Cancelado. Si '
          'un pedido espera repartidor más de ${AppLimits.maxQueueWaitMinutes} min, el cliente puede '
          'cancelarlo desde Mis Pedidos (con Yape/Plin o tarjeta se reembolsa).')
      ..writeln('- Favoritos: corazón en el detalle del negocio (requiere sesión).');
    for (final faq in MockData.faqs) {
      buffer.writeln('- ${faq.question} ${faq.answer}');
    }

    buffer
      ..writeln()
      ..writeln('DATOS: NEGOCIOS ABIERTOS Y SUS PRODUCTOS');
    if (businesses.isEmpty) buffer.writeln('(Ahora no hay negocios disponibles.)');
    for (final business in businesses) {
      buffer.writeln('[[${business.id}]] ${business.name} · ${business.category} · '
          'envío ${_soles(business.deliveryFee)} · ${business.deliveryTime} · '
          'calificación ${business.ratingLabel} · ${business.description}');
      if (business.products.isEmpty) buffer.writeln('  (todavía sin productos)');
      for (final product in business.products) {
        buffer.writeln('  [[${product.id}]] ${product.name} · ${_soles(product.price)} · '
            'máx. ${product.maxPerOrder} por pedido · ${product.description}');
      }
    }

    final popular = [
      for (final seller in bestSellers)
        if (productNames[seller.productId] case final name?) '$name [[${seller.productId}]]',
    ];
    if (popular.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('LO MÁS PEDIDO: ${popular.join(', ')}');
    }

    buffer
      ..writeln()
      ..writeln('USUARIO');
    if (user == null) {
      buffer.writeln('No ha iniciado sesión. Para ver sus pedidos o pagar debe iniciar sesión.');
    } else {
      buffer.writeln('Se llama ${user.name.split(' ').first}.');
      if (activeOrders.isEmpty) buffer.writeln('No tiene pedidos en curso.');
      for (final order in activeOrders) {
        buffer.writeln('Pedido en curso ${order.id} de ${order.businessName}: ${order.items.join(', ')} · '
            'total ${_soles(order.total)} · estado ${order.status.label}'
            '${order.estimatedTime == null ? '' : ' · tiempo estimado ${order.estimatedTime}'}.');
      }
    }
    return buffer.toString();
  }

  // ---------- Descripción de un producto (panel del negocio) ----------

  /// Largo máximo de la descripción sugerida.
  static const int maxDescriptionLength = 200;

  static const String descriptionSystemPrompt =
      'Escribes descripciones de productos para QuillaExpress, una app de delivery de Quillabamba '
      '(Cusco, Perú). Responde SOLO con la descripción: una o dos frases en español, máximo 25 '
      'palabras, apetitosas y sencillas. Sin precio, sin comillas, sin Markdown y sin promociones, '
      'descuentos ni datos que no se puedan deducir del nombre.';

  /// Pedido a la IA con el nombre del producto, su precio y el negocio.
  static String descriptionPrompt({required String productName, double? price, Business? business}) {
    final buffer = StringBuffer('Producto: ${productName.trim()}.');
    if (price != null) buffer.write(' Precio: ${_soles(price)}.');
    if (business != null) buffer.write(' Negocio: ${business.name} (${business.category}).');
    return buffer.toString();
  }

  /// Limpia la descripción que devolvió la IA (comillas, Markdown, saltos)
  /// y la recorta a [maxDescriptionLength] caracteres.
  static String cleanDescription(String raw) {
    var text = raw
        .replaceAll('**', '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .replaceAll(RegExp(r'^["“«]+|["”»]+$'), '')
        .trim();
    if (text.length > maxDescriptionLength) {
      text = text.substring(0, maxDescriptionLength);
      final lastSpace = text.lastIndexOf(' ');
      text = '${(lastSpace > 0 ? text.substring(0, lastSpace) : text).trim()}…';
    }
    return text;
  }

  static final RegExp _tag = RegExp(r'\s*\[\[([pb]\d+)\]\]');

  /// Separa el texto de las marcas. Mientras la respuesta llega a pedacitos
  /// se oculta una marca a medio escribir ("[[p1"). Los códigos que no
  /// existen se descartan: nunca hay botón de algo inventado.
  static AssistantReply parse(String raw, List<Business> businesses) {
    final products = {
      for (final business in businesses)
        for (final product in business.products) product.id: (business: business, product: product),
    };
    final byId = {for (final business in businesses) business.id: business};

    final links = <AssistantLink>[];
    for (final match in _tag.allMatches(raw)) {
      final id = match.group(1)!;
      final AssistantLink? link = id.startsWith('p')
          ? products[id]
          : (byId[id] == null ? null : (business: byId[id]!, product: null));
      if (link == null) continue;
      final repeated =
          links.any((other) => other.business.id == link.business.id && other.product?.id == link.product?.id);
      if (!repeated && links.length < maxLinks) links.add(link);
    }

    final text = raw
        .replaceAll(_tag, '')
        .replaceAll(RegExp(r'\s*\[\[[^\]]*\]?$'), '') // marca incompleta al final
        .replaceAll('**', '')
        .replaceAllMapped(RegExp(r'^\s*[*-]\s+', multiLine: true), (_) => '• ')
        .trim();
    return (text: text, links: links);
  }
}
