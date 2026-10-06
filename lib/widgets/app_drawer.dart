// lib/widgets/app_drawer.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const _DrawerHeaderWidget(),
          _DrawerItem(
            icon: Icons.home_outlined,
            label: 'Inicio',
            onTap: () => Navigator.pop(context), // ya estamos aquí
          ),
          _DrawerItem(
            icon: Icons.receipt_long_outlined,
            label: 'Mis Pedidos',
            onTap: () {
              // TODO: navegar a pantalla de Mis Pedidos
            },
          ),
          _DrawerItem(
            icon: Icons.favorite_border,
            label: 'Favoritos',
            onTap: () {
              // TODO: navegar a pantalla de Favoritos
            },
          ),
          _DrawerItem(
            icon: Icons.category_outlined,
            label: 'Categorías',
            onTap: () {
              // TODO: navegar a pantalla de Categorías
            },
          ),
          const Divider(),
          _DrawerItem(
            icon: Icons.help_outline,
            label: 'Ayuda y Soporte',
            onTap: () {
              // TODO: navegar a pantalla de Ayuda
            },
          ),
          _DrawerItem(
            icon: Icons.info_outline,
            label: 'Acerca de QuillaExpress',
            onTap: () {
              // TODO: navegar a pantalla Acerca de
            },
          ),
        ],
      ),
    );
  }
}

class _DrawerHeaderWidget extends StatelessWidget {
  const _DrawerHeaderWidget();

  @override
  Widget build(BuildContext context) {
    return DrawerHeader(
      decoration: const BoxDecoration(color: AppColors.primary),
      child: const Row(
        children: [
          Icon(Icons.delivery_dining, color: AppColors.textLight, size: 40),
          SizedBox(width: 12),
          Text(
            'QuillaExpress',
            style: TextStyle(
              color: AppColors.textLight,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(label),
      onTap: onTap,
    );
  }
}