// lib/widgets/role_guard.dart

import 'package:flutter/material.dart';
import '../models/partner_application.dart';
import '../models/partner_repository.dart';
import '../models/user.dart';
import '../screens/admin_panel_screen.dart';
import '../screens/business_panel_screen.dart';
import '../screens/courier_panel_screen.dart';
import '../screens/home_screen.dart';
import '../screens/partner_status_screen.dart';
import 'partner_scope.dart';
import 'responsive_center.dart';
import 'session_scope.dart';

/// Muestra [child] solo si el usuario con sesión tiene uno de los roles
/// [allowed]. Si no, muestra "Acceso restringido".
///
/// Se reconstruye cuando cambia la sesión: si alguien cierra sesión estando
/// dentro de una pantalla protegida, se bloquea al instante.
/// Nota: solo controla la interfaz; no es seguridad real (no hay backend).
class RoleGuard extends StatelessWidget {
  final Set<UserRole> allowed;
  final Widget child;

  const RoleGuard({super.key, required this.allowed, required this.child});

  @override
  Widget build(BuildContext context) {
    if (SessionScope.of(context).hasRole(allowed)) return child;

    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Acceso restringido')),
      body: ResponsiveCenter(
        maxWidth: 480,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline, size: 64, color: theme.colorScheme.error),
              const SizedBox(height: 12),
              Text('Acceso restringido', style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'No tienes permiso para ver esta pantalla.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
                icon: const Icon(Icons.home_outlined),
                label: const Text('Volver al inicio'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pantalla de inicio según quién inició sesión. Cada rol tiene su propia
/// "app", así "atrás" nunca lleva del panel a la tienda del cliente:
/// - sin sesión o cliente: el Home (tienda);
/// - super admin: su panel;
/// - negocio o repartidor: su panel si ya fue aprobado; si no (pendiente,
///   rechazado o suspendido), el estado de su solicitud.
/// Cambia sola al iniciar o cerrar sesión, o cuando el admin aprueba o
/// suspende la cuenta.
class RoleHome extends StatelessWidget {
  const RoleHome({super.key});

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).currentUser;
    final partners = PartnerScope.of(context);
    return switch (user?.role) {
      null || UserRole.cliente => const HomeScreen(),
      UserRole.superadmin => const AdminPanelScreen(),
      UserRole.negocio || UserRole.repartidor => partnerHome(user!, partners),
    };
  }
}

/// Inicio de un negocio o repartidor, según el estado de su solicitud.
Widget partnerHome(User user, PartnerRepository partners) {
  final approved = partners.applicationOf(user.email)?.status == ApplicationStatus.aprobado;
  if (!approved) return const PartnerStatusScreen();
  return user.role == UserRole.negocio ? const BusinessPanelScreen() : const CourierPanelScreen();
}

/// Después de iniciar sesión o registrarse: negocio, repartidor y admin
/// vuelven a la primera pantalla, que ahora es su inicio (RoleHome). El
/// cliente se queda donde estaba (por ejemplo, sigue hacia el pago).
void returnToRoleHome(NavigatorState navigator, User user) {
  if (user.role != UserRole.cliente) navigator.popUntil((route) => route.isFirst);
}
