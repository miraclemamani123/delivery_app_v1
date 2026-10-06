// lib/main.dart

import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'screens/home_screen.dart';

void main() {
  runApp(const QuillaExpressApp());
}

class QuillaExpressApp extends StatelessWidget {
  const QuillaExpressApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp( 
      title: 'QuillaExpress',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const HomeScreen(),
    );
  }
}