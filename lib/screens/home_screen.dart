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

    return Scaffold(
      appBar: CustomAppBar(
        screenWidth: MediaQuery.sizeOf(context).width,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      drawer: const AppDrawer(),
      // Deslizar hacia abajo vuelve a leer los pedidos y lo más pedido.
      body: RefreshIndicator(
        onRefresh: () async {
          await session.reloadOrders();
          await _loadBestSellers();
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            HomeHeader(
              title: user == null ? 'Delivery en Quillabamba' : '¿Qué pedimos hoy, ${user.name.split(' ').first}?',
              subtitle: address == null ? 'Llevamos lo que necesitas a tu puerta' : 'Entregar en $address',
              searchController: _searchController,
              onSearchChanged: (text) => setState(() => _query = text),
            ),
            const SizedBox(height: 12),
            ResponsiveCenter(
              child: CategoryBar(
                categories: partners.categoriesWithBusinesses,
                selected: _category,
                onSelected: (category) => setState(() => _category = category),
                scrollable: true,
              ),
            ),
            const SizedBox(height: 8),
            if (activeOrders.isNotEmpty)
              ResponsiveCenter(child: ActiveOrderBanner(orders: activeOrders)),
            // Mientras se busca o filtra, solo se muestran los resultados.
            if (!filtering) ...[
              const SizedBox(height: 8),
              ResponsiveCenter(child: InfoBanners(businesses: businesses)),
              if (popular.isNotEmpty) ...[
                const ResponsiveCenter(
                  child: _SectionTitle(icon: Icons.local_fire_department, text: 'Lo más pedido'),
                ),
                ResponsiveCenter(child: PopularProducts(items: popular)),
              ],
            ],
            const SizedBox(height: 8),
            ResponsiveCenter(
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
                  if (businesses.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Todavía no hay negocios disponibles.', textAlign: TextAlign.center),
                    )
                  else if (visible.isEmpty)
                    _NoResults(query: _query, onClear: _clearFilters),
                  for (final (business, products) in visible)
                    BusinessCard(business: business, highlightedProducts: products),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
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
