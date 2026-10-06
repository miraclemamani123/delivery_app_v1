// lib/screens/home_screen.dart

import 'package:flutter/material.dart';
import '../widgets/custom_app_bar.dart';
import '../widgets/business_card.dart';
import '../widgets/app_drawer.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';

/// Inicio: negocios aprobados de Quillabamba (del repositorio en memoria).
/// Cada tarjeta muestra directamente sus productos principales.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final businesses = PartnerScope.of(context).approvedBusinesses;

    return Scaffold(
      appBar: CustomAppBar(
        screenWidth: MediaQuery.sizeOf(context).width,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      drawer: const AppDrawer(),
      body: ResponsiveCenter(
        child: businesses.isEmpty
            ? const Center(child: Text('Todavía no hay negocios disponibles.'))
            : ListView.builder(
                padding: const EdgeInsets.only(top: 8, bottom: 16),
                itemCount: businesses.length,
                itemBuilder: (context, index) {
                  return BusinessCard(business: businesses[index]);
                },
              ),
      ),
    );
  }
}
