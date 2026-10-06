// lib/screens/home_screen.dart

import 'package:flutter/material.dart';
import '../data/mock_data.dart';
import '../widgets/custom_app_bar.dart';
import '../widgets/business_card.dart';
import '../widgets/app_drawer.dart';
import '../widgets/responsive_center.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final businesses = MockData.businesses;

    return Scaffold(
      appBar: CustomAppBar(
        screenWidth: MediaQuery.sizeOf(context).width,
        textScale: MediaQuery.textScalerOf(context).scale(1),
      ),
      drawer: const AppDrawer(),
      body: ResponsiveCenter(
        child: ListView.builder(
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