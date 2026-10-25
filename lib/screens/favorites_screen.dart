// lib/screens/favorites_screen.dart

import 'package:flutter/material.dart';
import '../widgets/business_card.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';
import 'login_screen.dart';

/// Negocios favoritos del usuario con sesión (tabla favorites).
class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    // Solo los favoritos que siguen aprobados (un suspendido no aparece).
    final favorites = PartnerScope.of(context)
        .approvedBusinesses
        .where((business) => session.isFavorite(business.id))
        .toList();
    final theme = Theme.of(context);
    final noteStyle = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);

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
            if (!session.isLoggedIn) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text('Inicia sesión para ver y guardar tus favoritos.', style: noteStyle),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  ),
                  icon: const Icon(Icons.login),
                  label: const Text('Iniciar Sesión'),
                ),
              ),
            ] else if (favorites.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Todavía no tienes favoritos. Toca el corazón en un negocio para guardarlo.',
                  style: noteStyle,
                ),
              ),
            for (final business in favorites) BusinessCard(business: business),
          ],
        ),
      ),
    );
  }
}
