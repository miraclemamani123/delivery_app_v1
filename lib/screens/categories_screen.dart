// lib/screens/categories_screen.dart

import 'package:flutter/material.dart';
import '../widgets/business_card.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';

/// Filtra los negocios por categoría.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  String? _selected; // null = todas las categorías

  static const Map<String, IconData> _icons = {
    'Restaurante': Icons.restaurant,
    'Panadería': Icons.bakery_dining,
    'Frutas y Verduras': Icons.eco,
    'Farmacia': Icons.local_pharmacy,
  };

  @override
  Widget build(BuildContext context) {
    final repository = PartnerScope.of(context);
    final approved = repository.approvedBusinesses;
    // Categorías de la base que tienen negocios aprobados.
    final categories = repository.categoriesWithBusinesses;
    final businesses = approved
        .where((business) => _selected == null || business.category == _selected)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Categorías')),
      body: ResponsiveCenter(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Todas'),
                    avatar: const Icon(Icons.apps),
                    selected: _selected == null,
                    onSelected: (_) => setState(() => _selected = null),
                  ),
                  for (final category in categories)
                    ChoiceChip(
                      label: Text(category),
                      avatar: Icon(_icons[category] ?? Icons.storefront),
                      selected: _selected == category,
                      onSelected: (_) => setState(() => _selected = category),
                    ),
                ],
              ),
            ),
            for (final business in businesses) BusinessCard(business: business),
          ],
        ),
      ),
    );
  }
}
