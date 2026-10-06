// lib/screens/favorites_screen.dart

import 'package:flutter/material.dart';
import '../data/mock_data.dart';
import '../widgets/business_card.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';

/// Negocios marcados como favoritos (datos de ejemplo).
class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Solo los favoritos que siguen aprobados (un suspendido no aparece).
    final favorites = PartnerScope.of(context)
        .approvedBusinesses
        .where((business) => MockData.favoriteBusinessIds.contains(business.id))
        .toList();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Favoritos')),
      body: ResponsiveCenter(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                'Tus negocios favoritos de Quillabamba',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            for (final business in favorites) BusinessCard(business: business),
          ],
        ),
      ),
    );
  }
}
