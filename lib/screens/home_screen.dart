// lib/screens/home_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../data/catalog_dao.dart';
import '../models/business.dart';
import '../models/product.dart';
import '../widgets/active_order_banner.dart';
import '../widgets/app_state_scope.dart';
import '../widgets/custom_app_bar.dart';
import '../widgets/business_card.dart';
import '../widgets/app_drawer.dart';
import '../widgets/assistant_sheet.dart';
import '../widgets/category_bar.dart';
import '../widgets/home_header.dart';
import '../widgets/info_banners.dart';
import '../widgets/partner_scope.dart';
import '../widgets/popular_products.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';

/// Inicio: saludo y dirección, buscador, categorías, pedido en curso,
/// banners informativos, lo más pedido y los negocios aprobados de
/// Quillabamba. Cada tarjeta muestra directamente sus productos.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String? _category; // null = todas

  /// Lo más pedido según la base (se vuelve a leer cuando cambian los
  /// pedidos o los negocios).
  List<({String productId, int units})> _bestSellers = const [];

  /// Cuántos productos muestra "Lo más pedido".
  static const int _popularCount = 6;

  /// Ancho máximo del contenido y desde cuánto las tarjetas van en 2 columnas.
  static const double _maxWidth = 1200;
  static const double _twoColumnsWidth = 900;

  _Sort _sort = _Sort.recomendados;

  /// Fila deslizable alineada a la izquierda, con el mismo ancho que el resto.
  static Widget _row(Widget child) =>
      ResponsiveCenter(maxWidth: _maxWidth, child: SizedBox(width: double.infinity, child: child));

  /// Ordena los resultados; con empate, se mantiene el orden original.
  List<(Business, List<Product>?)> _sorted(List<(Business, List<Product>?)> items) {
    int compare((Business, List<Product>?) a, (Business, List<Product>?) b) => switch (_sort) {
          _Sort.recomendados => 0,
          _Sort.rapido => a.$1.minDeliveryMinutes.compareTo(b.$1.minDeliveryMinutes),
          _Sort.envio => a.$1.deliveryFee.compareTo(b.$1.deliveryFee),
          _Sort.calificados => b.$1.rating.compareTo(a.$1.rating),
        };
    final indexed = items.indexed.toList()
      ..sort((a, b) {
        final result = compare(a.$2, b.$2);
        return result != 0 ? result : a.$1.compareTo(b.$1);
      });
    return [for (final (_, item) in indexed) item];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadBestSellers();
  }

  Future<void> _loadBestSellers() async {
    final bestSellers = await CatalogDao(AppStateScope.read(context).database).bestSellers(limit: _popularCount);
    if (mounted) setState(() => _bestSellers = bestSellers);
  }

  /// Los más vendidos de los negocios aprobados; si hay pocos, se completa
  /// con el primer producto de cada negocio.
  List<PopularProduct> _popular(List<Business> businesses) {
    final byId = {
      for (final business in businesses)
        for (final product in business.products) product.id: (product: product, business: business),
    };
    final items = <PopularProduct>[
      for (final seller in _bestSellers)
        if (byId[seller.productId] case final found?)
          (product: found.product, business: found.business, units: seller.units),
    ];
    for (final business in businesses) {
      if (items.length >= _popularCount) break;
      if (business.products.isEmpty) continue;
      final product = business.products.first;
      if (items.any((item) => item.product.id == product.id)) continue;
      items.add((product: product, business: business, units: 0));
    }
    return items;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Minúsculas y sin tildes: "panaderia" encuentra "Panadería".
  static String _normalize(String text) {
    const accents = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n'};
    return text.toLowerCase().split('').map((char) => accents[char] ?? char).join().trim();
  }

  /// Negocios que se muestran según la categoría y la búsqueda. Si el negocio
  /// coincide por un producto, la tarjeta muestra esos productos primero.
  List<(Business, List<Product>?)> _visibleBusinesses(List<Business> businesses) {
    final query = _normalize(_query);
    final results = <(Business, List<Product>?)>[];
    for (final business in businesses) {
      if (_category != null && business.category != _category) continue;
      if (query.isEmpty ||
          _normalize(business.name).contains(query) ||
          _normalize(business.category).contains(query)) {
        results.add((business, null));
        continue;
      }
      final products = [
        for (final product in business.products)
          if (_normalize(product.name).contains(query) || _normalize(product.description).contains(query)) product,
      ];
      if (products.isNotEmpty) results.add((business, products));
    }
    return results;
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _query = '';
      _category = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final partners = PartnerScope.of(context);
    final session = SessionScope.of(context);
    final user = session.currentUser;
    final businesses = partners.approvedBusinesses;
    final visible = _visibleBusinesses(businesses);
    final filtering = _query.trim().isNotEmpty || _category != null;
    final activeOrders = [for (final order in session.currentUserOrders) if (ActiveOrderBanner.isActive(order)) order];
    final popular = _popular(businesses);

    // Dirección del último pedido (sin la referencia entre paréntesis).
    final lastAddress = session.currentUserOrders.isEmpty ? null : session.currentUserOrders.first.address;
    final address = lastAddress?.split(' (').first;
    final showAssistant = AssistantSheet.isAvailableFor(user);

    return Scaffold(
      appBar: CustomAppBar(
        screenWidth: MediaQuery.sizeOf(context).width,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      drawer: const AppDrawer(),
      // Asistente con IA (expo de Linder): solo si la app tiene clave.
      floatingActionButton: showAssistant
          ? FloatingActionButton(
              tooltip: 'Asistente QuillaExpress',
              onPressed: () => AssistantSheet.open(context),
              child: const Icon(Icons.smart_toy_outlined),
            )
          : null,
      // Deslizar hacia abajo vuelve a leer los pedidos y lo más pedido.
      body: RefreshIndicator(
        onRefresh: () async {
          await session.reloadOrders();
          await _loadBestSellers();
        },
        child: ListView(
          // Con el robot, espacio extra para que no tape la última tarjeta.
          padding: EdgeInsets.only(bottom: showAssistant ? 88 : 16),
          children: [
            HomeHeader(
              title: user == null ? 'Delivery en Quillabamba' : '¿Qué pedimos hoy, ${user.name.split(' ').first}?',
              subtitle: address == null ? 'Llevamos lo que necesitas a tu puerta' : 'Entregar en $address',
              searchController: _searchController,
              onSearchChanged: (text) => setState(() => _query = text),
            ),
            const SizedBox(height: 12),
            _row(CategoryBar(
              categories: partners.categoriesWithBusinesses,
              selected: _category,
              onSelected: (category) => setState(() => _category = category),
              scrollable: true,
            )),
            const SizedBox(height: 8),
            if (activeOrders.isNotEmpty)
              ResponsiveCenter(maxWidth: _maxWidth, child: ActiveOrderBanner(orders: activeOrders)),
            // Mientras se busca o filtra, solo se muestran los resultados.
            if (!filtering) ...[
              const SizedBox(height: 8),
              _row(InfoBanners(businesses: businesses)),
              if (popular.isNotEmpty) ...[
                const ResponsiveCenter(
                  maxWidth: _maxWidth,
                  child: _SectionTitle(icon: Icons.local_fire_department, text: 'Lo más pedido'),
                ),
                _row(PopularProducts(items: popular)),
              ],
            ],
            const SizedBox(height: 8),
            ResponsiveCenter(
              maxWidth: _maxWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Text(
                      filtering ? 'Resultados (${visible.length})' : 'Negocios en Quillabamba',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (visible.length > 1)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Row(
                        children: [
                          for (final sort in _Sort.values) ...[
                            ChoiceChip(
                              label: Text(sort.label),
                              avatar: Icon(sort.icon),
                              selected: _sort == sort,
                              onSelected: (_) => setState(() => _sort = sort),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                  if (businesses.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Todavía no hay negocios disponibles.', textAlign: TextAlign.center),
                    )
                  else if (visible.isEmpty)
                    _NoResults(query: _query, onClear: _clearFilters),
                  // En pantalla ancha (laptop), las tarjetas van en 2 columnas.
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cards = [
                        for (final (business, products) in _sorted(visible))
                          BusinessCard(business: business, highlightedProducts: products),
                      ];
                      if (constraints.maxWidth < _twoColumnsWidth) return Column(children: cards);
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final column in [0, 1])
                            Expanded(
                              child: Column(
                                children: [
                                  for (var i = column; i < cards.length; i += 2) cards[i],
                                ],
                              ),
                            ),
                        ],
                      );
                    },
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

/// Orden de los negocios del Inicio.
enum _Sort {
  recomendados('Recomendados', Icons.thumb_up_alt_outlined),
  rapido('Más rápido', Icons.bolt),
  envio('Envío más barato', Icons.savings_outlined),
  calificados('Mejor calificados', Icons.star_outline);

  final String label;
  final IconData icon;

  const _Sort(this.label, this.icon);
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String text;

  const _SectionTitle({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Icon(icon, color: AppColors.secondary),
          const SizedBox(width: 6),
          Text(text, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  final String query;
  final VoidCallback onClear;

  const _NoResults({required this.query, required this.onClear});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(Icons.search_off, size: 48, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(
            query.trim().isEmpty ? 'No hay negocios en esta categoría.' : 'No encontramos "${query.trim()}".',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: onClear, child: const Text('Ver todos los negocios')),
        ],
      ),
    );
  }
}
