// lib/widgets/app_drawer.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../screens/about_screen.dart';
import '../screens/admin_panel_screen.dart';
import '../screens/categories_screen.dart';
import '../screens/favorites_screen.dart';
import '../screens/help_screen.dart';
import '../screens/login_screen.dart';
import '../models/user.dart';
import '../screens/orders_screen.dart';
import 'partner_scope.dart';
import 'role_guard.dart';
import 'session_scope.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  /// Cierra el drawer, abre el login y, si el usuario entra, lo lleva a la
  /// pantalla de su rol.
  Future<void> _openLogin(BuildContext context) async {
    final navigator = Navigator.of(context);
    final session = SessionScope.read(context);
    final partners = PartnerScope.read(context);
    navigator.pop();
    final loggedIn = await navigator.push<bool>(MaterialPageRoute(builder: (_) => const LoginScreen()));
    final user = session.currentUser;
    if (loggedIn == true && user != null) openRoleHome(navigator, user, partners);
  }

  /// Cierra el drawer y abre la pantalla indicada.
  void _open(BuildContext context, Widget screen) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const _DrawerHeaderWidget(),
          if (!session.isLoggedIn)
            _DrawerItem(
              icon: Icons.login,
              label: 'Iniciar sesión',
              onTap: () => _openLogin(context),
            ),
          if (session.hasRole({UserRole.superadmin}))
            _DrawerItem(
              icon: Icons.admin_panel_settings_outlined,
              label: 'Panel de administración',
              onTap: () => _open(context, const AdminPanelScreen()),
            ),
          if (session.hasRole({UserRole.negocio, UserRole.repartidor}))
            Builder(builder: (context) {
              // Panel si ya fue aprobado; si no, el estado de la solicitud.
              final home = partnerHome(session.currentUser!, PartnerScope.of(context));
              return _DrawerItem(icon: home.icon, label: home.label, onTap: () => _open(context, home.screen));
            }),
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
          if (session.isLoggedIn) ...[
            const Divider(),
            _DrawerItem(
              icon: Icons.logout,
              label: 'Cerrar sesión',
              onTap: () {
                Navigator.pop(context);
                session.logout();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Cerraste sesión.')),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Encabezado del drawer: muestra al usuario con sesión, o "Invitado".
class _DrawerHeaderWidget extends StatelessWidget {
  const _DrawerHeaderWidget();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final user = SessionScope.of(context).currentUser;

    return DrawerHeader(
      decoration: const BoxDecoration(color: AppColors.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Row(
            children: [
              const Icon(Icons.delivery_dining, color: AppColors.textLight, size: 32),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'QuillaExpress',
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(color: AppColors.textLight),
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.textLight,
                foregroundColor: AppColors.primary,
                child: user == null
                    ? const Icon(Icons.person_outline)
                    : Text(user.firstName.substring(0, 1).toUpperCase()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.name ?? 'Invitado',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleLarge?.copyWith(color: AppColors.textLight),
                    ),
                    Text(
                      user == null ? 'Inicia sesión para hacer pedidos' : '${user.role.label} · ${user.email}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(color: AppColors.textLight),
                    ),
                  ],
                ),
              ),
            ],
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
