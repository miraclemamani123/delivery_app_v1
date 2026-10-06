// lib/widgets/custom_app_bar.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';


class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  const CustomAppBar({super.key});

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: const Text(
        'QuillaExpress',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      actions: [
        TextButton(
          onPressed: () {
            // TODO: navegar a pantalla de Login
          },
          style: TextButton.styleFrom(foregroundColor: AppColors.textLight),
          child: const Text('Iniciar Sesión'),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 12.0),
          child: ElevatedButton(
            onPressed: () {
              // TODO: navegar a pantalla de Registro
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondary,
              foregroundColor: AppColors.textLight,
            ),
            child: const Text('Registrarse'),
          ),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}