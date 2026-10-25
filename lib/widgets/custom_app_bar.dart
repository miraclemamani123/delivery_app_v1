// lib/widgets/custom_app_bar.dart

import 'package:flutter/material.dart';
import '../screens/login_screen.dart';
import '../models/user.dart';
import '../screens/admin_panel_screen.dart';
import '../screens/orders_screen.dart';
import '../screens/register_screen.dart';
import 'cart_icon_button.dart';
import 'partner_scope.dart';
import 'role_guard.dart';
import 'session_scope.dart';

/// AppBar principal: "QuillaExpress" a la izquierda y, a la derecha,
/// los botones "Iniciar Sesión" / "Registrarse" (sin sesión) o el menú
/// con el nombre del usuario (con sesión).
///
/// Se adapta al ancho de pantalla:
/// - [compactBreakpoint] o más: botones de tamaño normal.
/// - Menos de [compactBreakpoint]: botones compactos en la misma fila.
/// - Menos de [twoRowsBreakpoint]: los botones bajan a una segunda fila
///   para que el título no se corte.
///
/// Si el usuario agrandó la letra del sistema ([textScale] > 1), se usa un
/// ancho "efectivo" menor, así los botones bajan antes a la segunda fila.
class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  static const double compactBreakpoint = 600;
  // Medido con Roboto: título + botones compactos + carrito necesitan ~460 px.
  static const double twoRowsBreakpoint = 480;
  static const double _bottomRowHeight = 44;

  final double screenWidth;
  final double textScale;

  const CustomAppBar({super.key, required this.screenWidth, this.textScale = 1});

  double get _effectiveWidth => screenWidth / textScale;
  bool get _isCompact => _effectiveWidth < compactBreakpoint;
  bool get _useTwoRows => _effectiveWidth < twoRowsBreakpoint;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final authButtons = session.isLoggedIn
        ? const _UserMenu()
        : _AuthButtons(compact: _isCompact);

    return AppBar(
      title: const Text(
        'QuillaExpress',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      actions: [
        if (!_useTwoRows) authButtons,
        const CartIconButton(),
        const SizedBox(width: 4),
      ],
      bottom: _useTwoRows
          ? PreferredSize(
              preferredSize: const Size.fromHeight(_bottomRowHeight),
              child: Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 8),
                // scaleDown: si aun así no entran, se achican en vez de desbordarse.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: authButtons,
                ),
              ),
            )
          : null,
    );
  }

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (_useTwoRows ? _bottomRowHeight : 0));
}

class _AuthButtons extends StatelessWidget {
  final bool compact;

  const _AuthButtons({required this.compact});

  /// Abre Login o Registro y, si el usuario entra, lo lleva a la pantalla
  /// de su rol. Se guardan navigator y sesión antes, porque al iniciar
  /// sesión estos botones desaparecen del AppBar.
  Future<void> _openAuthScreen(BuildContext context, Widget screen) async {
    final navigator = Navigator.of(context);
    final session = SessionScope.read(context);
    final partners = PartnerScope.read(context);
    final loggedIn = await navigator.push<bool>(MaterialPageRoute(builder: (_) => screen));
    final user = session.currentUser;
    if (loggedIn == true && user != null) openRoleHome(navigator, user, partners);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // En modo compacto: letra más pequeña y menos padding.
    final textStyle = compact ? theme.textTheme.labelMedium : theme.textTheme.labelLarge;
    final padding = EdgeInsets.symmetric(horizontal: compact ? 8 : 16);
    final visualDensity = compact ? VisualDensity.compact : VisualDensity.standard;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          onPressed: () => _openAuthScreen(context, const LoginScreen()),
          // El TextButton del tema es verde: sobre el AppBar verde se usa onPrimary.
          style: TextButton.styleFrom(
            foregroundColor: theme.colorScheme.onPrimary,
            textStyle: textStyle,
            padding: padding,
            visualDensity: visualDensity,
          ),
          child: const Text('Iniciar Sesión'),
        ),
        const SizedBox(width: 4),
        ElevatedButton(
          onPressed: () => _openAuthScreen(context, const RegisterScreen()),
          style: ElevatedButton.styleFrom(
            textStyle: textStyle,
            padding: padding,
            visualDensity: visualDensity,
          ),
          child: const Text('Registrarse'),
        ),
      ],
    );
  }
}

enum _UserAction { orders, myApplication, adminPanel, logout }

/// Menú del usuario con sesión: su nombre, las opciones de su rol
/// y "Cerrar sesión".
class _UserMenu extends StatelessWidget {
  const _UserMenu();

  static const double _maxNameWidth = 120;

  void _onSelected(BuildContext context, _UserAction action) {
    switch (action) {
      case _UserAction.orders:
        Navigator.push(context, MaterialPageRoute(builder: (_) => const OrdersScreen()));
      case _UserAction.adminPanel:
        Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPanelScreen()));
      case _UserAction.myApplication:
        final home = partnerHome(SessionScope.read(context).currentUser!, PartnerScope.read(context));
        Navigator.push(context, MaterialPageRoute(builder: (_) => home.screen));
      case _UserAction.logout:
        SessionScope.read(context).logout();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cerraste sesión.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = SessionScope.of(context).currentUser!;
    final color = theme.colorScheme.onPrimary;

    return PopupMenuButton<_UserAction>(
      tooltip: 'Mi cuenta',
      onSelected: (action) => _onSelected(context, action),
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(user.name),
            subtitle: Text('${user.email}\n${user.role.label}'),
            isThreeLine: true,
          ),
        ),
        const PopupMenuDivider(),
        if (user.role == UserRole.cliente)
          const PopupMenuItem(
            value: _UserAction.orders,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.receipt_long_outlined),
              title: Text('Mis Pedidos'),
            ),
          ),
        if (user.role == UserRole.superadmin)
          const PopupMenuItem(
            value: _UserAction.adminPanel,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.admin_panel_settings_outlined),
              title: Text('Panel de administración'),
            ),
          ),
        if (user.role == UserRole.negocio || user.role == UserRole.repartidor)
          // "Mi negocio" / "Mis entregas" si ya fue aprobado; si no, "Mi solicitud".
          PopupMenuItem(
            value: _UserAction.myApplication,
            child: Builder(builder: (context) {
              final home = partnerHome(user, PartnerScope.of(context));
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(home.icon),
                title: Text(home.label),
              );
            }),
          ),
        const PopupMenuItem(
          value: _UserAction.logout,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout),
            title: Text('Cerrar sesión'),
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.account_circle, color: color),
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxNameWidth),
              child: Text(
                user.firstName,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
            ),
            Icon(Icons.arrow_drop_down, color: color),
          ],
        ),
      ),
    );
  }
}
