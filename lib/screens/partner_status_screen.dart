// lib/screens/partner_status_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../data/mock_data.dart';
import '../models/partner_application.dart';
import '../models/user.dart';
import '../widgets/account_menu_button.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/role_guard.dart';
import '../widgets/session_scope.dart';
import 'business_panel_screen.dart';
import 'courier_panel_screen.dart';

/// Estado de la solicitud del negocio o repartidor con sesión:
/// en revisión, rechazada (con motivo), aprobada o suspendida.
/// Solo para los roles negocio y repartidor.
class PartnerStatusScreen extends StatelessWidget {
  /// false cuando se abre desde el propio panel ("Datos de mi solicitud"),
  /// para no abrir un panel encima de otro.
  final bool showPanelButton;

  const PartnerStatusScreen({super.key, this.showPanelButton = true});

  @override
  Widget build(BuildContext context) {
    return RoleGuard(
      allowed: const {UserRole.negocio, UserRole.repartidor},
      child: _PartnerStatusView(showPanelButton: showPanelButton),
    );
  }
}

class _PartnerStatusView extends StatelessWidget {
  final bool showPanelButton;

  const _PartnerStatusView({required this.showPanelButton});

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).currentUser!;
    final application = PartnerScope.of(context).applicationOf(user.email);

    return Scaffold(
      appBar: AppBar(
        title: Text(user.role == UserRole.negocio ? 'Mi solicitud de negocio' : 'Mi solicitud de repartidor'),
        // Mientras no esté aprobado, es su inicio: menú de cuenta en vez de "atrás".
        actions: [if (!Navigator.canPop(context)) const AccountMenuButton()],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ResponsiveCenter(
          maxWidth: 560,
          child: application == null
              ? const _StatusMessage(
                  style: StatusStyle(AppColors.secondaryText, Icons.help_outline),
                  title: 'No encontramos tu solicitud',
                  message: 'Comunícate con soporte para revisar tu cuenta.',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _statusMessage(context, application, user.role),
                    if (showPanelButton && application.status == ApplicationStatus.aprobado) ...[
                      const SizedBox(height: 12),
                      ElevatedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => user.role == UserRole.negocio
                                ? const BusinessPanelScreen()
                                : const CourierPanelScreen(),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                        icon: Icon(user.role == UserRole.negocio ? Icons.storefront : Icons.delivery_dining),
                        label: Text(user.role == UserRole.negocio ? 'Abrir panel del negocio' : 'Ver mis entregas'),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _ApplicationSummary(application: application),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _statusMessage(BuildContext context, PartnerApplication application, UserRole role) {
    final style = AppStatusColors.of(context).forApplication(application.status);
    final approvedText = role == UserRole.negocio
        ? 'Tu negocio está activo. Atiende tus pedidos y administra tus productos desde el panel.'
        : 'Tu cuenta está activa. Los negocios te asignan pedidos al enviarlos; míralos en tus entregas.';

    return switch (application.status) {
      ApplicationStatus.pendiente => _StatusMessage(
          style: style,
          title: 'Solicitud en revisión',
          message: 'El equipo de QuillaExpress revisará tus datos. '
              'Vuelve a entrar más tarde para ver la respuesta.',
        ),
      ApplicationStatus.rechazado => _StatusMessage(
          style: style,
          title: 'Solicitud rechazada',
          message: 'Motivo: ${application.rejectionReason ?? 'sin motivo indicado'}',
        ),
      ApplicationStatus.aprobado => _StatusMessage(
          style: style,
          title: '¡Solicitud aprobada!',
          message: approvedText,
        ),
      ApplicationStatus.suspendido => _StatusMessage(
          style: style,
          title: 'Cuenta suspendida',
          message: 'Comunícate con soporte: ${MockData.supportEmail}',
        ),
    };
  }
}

class _StatusMessage extends StatelessWidget {
  final StatusStyle style;
  final String title;
  final String message;

  const _StatusMessage({
    required this.style,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: EdgeInsets.zero,
      color: style.background,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(style.icon, size: 56, color: style.color),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center, style: textTheme.titleLarge?.copyWith(color: style.color)),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

/// Datos enviados en la solicitud.
class _ApplicationSummary extends StatelessWidget {
  final PartnerApplication application;

  const _ApplicationSummary({required this.application});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Datos de tu solicitud', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            for (final entry in application.details.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.key,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    Text(entry.value, style: theme.textTheme.bodyLarge),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
