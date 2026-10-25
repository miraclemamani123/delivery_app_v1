// lib/widgets/account_menu_button.dart

import 'package:flutter/material.dart';
import '../screens/about_screen.dart';
import 'session_scope.dart';

/// Cierra la sesión y vuelve al inicio: se cierran todas las pantallas
/// abiertas y la pantalla de inicio pasa a ser el Home de cliente (RoleHome).
void logOutAndGoHome(BuildContext context) {
  final messenger = ScaffoldMessenger.of(context);
  Navigator.of(context).popUntil((route) => route.isFirst);
  SessionScope.read(context).logout();
  messenger.showSnackBar(const SnackBar(content: Text('Cerraste sesión.')));
}

/// Menú de cuenta de las pantallas de inicio de cada rol (panel del negocio,
/// del repartidor, del admin y estado de la solicitud): quién inició sesión,
/// Acerca de y Cerrar sesión. Esas pantallas no tienen "atrás" porque son el
/// inicio de su rol.
class AccountMenuButton extends StatelessWidget {
  const AccountMenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).currentUser;
    if (user == null) return const SizedBox.shrink();

    return PopupMenuButton<_AccountAction>(
      tooltip: 'Mi cuenta',
      icon: const Icon(Icons.account_circle_outlined),
      onSelected: (action) => switch (action) {
        _AccountAction.about => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AboutScreen()),
          ),
        _AccountAction.logout => logOutAndGoHome(context),
      },
      itemBuilder: (context) => [
        // No se puede tocar, pero se lee con el color normal (no gris de deshabilitado).
        PopupMenuItem(
          enabled: false,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              user.name,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.onSurface),
            ),
            subtitle: Text(
              '${user.role.label} · ${user.email}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _AccountAction.about,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.info_outline),
            title: Text('Acerca de'),
          ),
        ),
        const PopupMenuItem(
          value: _AccountAction.logout,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout),
            title: Text('Cerrar sesión'),
          ),
        ),
      ],
    );
  }
}

enum _AccountAction { about, logout }
