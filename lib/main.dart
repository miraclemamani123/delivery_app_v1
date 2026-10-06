// lib/main.dart

import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'models/cart.dart';
import 'screens/home_screen.dart';
import 'widgets/cart_scope.dart';

void main() {
  runApp(const QuillaExpressApp());
}

class QuillaExpressApp extends StatefulWidget {
  const QuillaExpressApp({super.key});

  @override
  State<QuillaExpressApp> createState() => _QuillaExpressAppState();
}

class _QuillaExpressAppState extends State<QuillaExpressApp> {
  // Un solo carrito para toda la app.
  final Cart _cart = Cart();

  @override
  void dispose() {
    _cart.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CartScope(
      cart: _cart,
      child: MaterialApp(
        title: 'QuillaExpress',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const HomeScreen(),
      ),
    );
  }
}
