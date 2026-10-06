// lib/widgets/app_drawer.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../screens/about_screen.dart';
import '../screens/categories_screen.dart';
import '../screens/favorites_screen.dart';
import '../screens/help_screen.dart';
import '../screens/orders_screen.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  /// Cierra el drawer y abre la pantalla indicada.
  void _open(BuildContext context, Widget screen) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(MaterialPageRoute(builder: (_) => screen));
  }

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
            onTap: () => _open(context, const OrdersScreen()),
          ),
          _DrawerItem(
            icon: Icons.favorite_border,
            label: 'Favoritos',
            onTap: () => _open(context, const FavoritesScreen()),
          ),
          _DrawerItem(
            icon: Icons.category_outlined,
            label: 'Categorías',
            onTap: () => _open(context, const CategoriesScreen()),
          ),
          const Divider(),
          _DrawerItem(
            icon: Icons.help_outline,
            label: 'Ayuda y Soporte',
            onTap: () => _open(context, const HelpScreen()),
          ),
          _DrawerItem(
            icon: Icons.info_outline,
            label: 'Acerca de QuillaExpress',
            onTap: () => _open(context, const AboutScreen()),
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
      child: Row(
        children: [
          const Icon(Icons.delivery_dining, color: AppColors.textLight, size: 40),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              'QuillaExpress',
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.textLight,
                  ),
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
