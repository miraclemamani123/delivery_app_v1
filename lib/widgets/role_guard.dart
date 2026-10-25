// lib/widgets/role_guard.dart

import 'package:flutter/material.dart';
import '../models/partner_application.dart';
import '../models/partner_repository.dart';
import '../models/user.dart';
import '../screens/admin_panel_screen.dart';
import '../screens/business_panel_screen.dart';
import '../screens/courier_panel_screen.dart';
import '../screens/partner_status_screen.dart';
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

/// Pantalla de un negocio o repartidor, según el estado de su solicitud:
/// - aprobado: su panel ("Mi negocio" o "Mis entregas");
/// - pendiente, rechazado o suspendido: el estado de su solicitud.
({Widget screen, String label, IconData icon}) partnerHome(User user, PartnerRepository partners) {
  final approved = partners.applicationOf(user.email)?.status == ApplicationStatus.aprobado;
  if (!approved) {
    return (screen: const PartnerStatusScreen(), label: 'Mi solicitud', icon: Icons.assignment_outlined);
  }
  return user.role == UserRole.negocio
      ? (screen: const BusinessPanelScreen(), label: 'Mi negocio', icon: Icons.storefront)
      : (screen: const CourierPanelScreen(), label: 'Mis entregas', icon: Icons.delivery_dining);
}

/// Después de iniciar sesión o registrarse, abre la pantalla que corresponde
/// al rol: negocio y repartidor van a su panel si ya fueron aprobados (si no,
/// ven el estado de su solicitud), y el super admin a su panel. El cliente se
/// queda donde estaba.
void openRoleHome(NavigatorState navigator, User user, PartnerRepository partners) {
  final Widget? screen = switch (user.role) {
    UserRole.negocio || UserRole.repartidor => partnerHome(user, partners).screen,
    UserRole.superadmin => const AdminPanelScreen(),
    UserRole.cliente => null,
  };
  if (screen != null) {
    navigator.push(MaterialPageRoute(builder: (_) => screen));
  }
}
