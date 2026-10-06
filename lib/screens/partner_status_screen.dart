// lib/screens/partner_status_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../data/mock_data.dart';
import '../models/partner_application.dart';
import '../models/user.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/role_guard.dart';
import '../widgets/session_scope.dart';

/// Estado de la solicitud del negocio o repartidor con sesión:
/// en revisión, rechazada (con motivo), aprobada o suspendida.
/// Solo para los roles negocio y repartidor.
class PartnerStatusScreen extends StatelessWidget {
  const PartnerStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleGuard(
      allowed: {UserRole.negocio, UserRole.repartidor},
      child: _PartnerStatusView(),
    );
  }
}

class _PartnerStatusView extends StatelessWidget {
  const _PartnerStatusView();

  @override
  Widget build(BuildContext context) {
    final user = SessionScope.of(context).currentUser!;
    final application = PartnerScope.of(context).applicationOf(user.email);

    return Scaffold(
      appBar: AppBar(title: Text(user.role == UserRole.negocio ? 'Mi negocio' : 'Mi solicitud de repartidor')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ResponsiveCenter(
          maxWidth: 560,
          child: application == null
              ? const _StatusMessage(
                  icon: Icons.help_outline,
                  color: AppColors.secondary,
                  title: 'No encontramos tu solicitud',
                  message: 'Comunícate con soporte para revisar tu cuenta.',
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _statusMessage(context, application, user.role),
                    const SizedBox(height: 16),
                    _ApplicationSummary(application: application),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _statusMessage(BuildContext context, PartnerApplication application, UserRole role) {
    final errorColor = Theme.of(context).colorScheme.error;
    final panelText = role == UserRole.negocio
        ? 'Pronto podrás agregar tus productos y atender tus pedidos desde aquí.'
        : 'Pronto podrás ver y aceptar entregas desde aquí.';

    return switch (application.status) {
      ApplicationStatus.pendiente => const _StatusMessage(
          icon: Icons.hourglass_top,
          color: AppColors.secondary,
          title: 'Solicitud en revisión',
          message: 'El equipo de QuillaExpress revisará tus datos. '
              'Vuelve a entrar más tarde para ver la respuesta.',
        ),
      ApplicationStatus.rechazado => _StatusMessage(
          icon: Icons.cancel_outlined,
          color: errorColor,
          title: 'Solicitud rechazada',
          message: 'Motivo: ${application.rejectionReason ?? 'sin motivo indicado'}',
        ),
      ApplicationStatus.aprobado => _StatusMessage(
          icon: Icons.check_circle_outline,
          color: AppColors.primary,
          title: '¡Solicitud aprobada!',
          message: 'Panel próximamente. $panelText',
        ),
      ApplicationStatus.suspendido => _StatusMessage(
          icon: Icons.block,
          color: errorColor,
          title: 'Cuenta suspendida',
          message: 'Comunícate con soporte: ${MockData.supportEmail}',
        ),
    };
  }
}

class _StatusMessage extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;

  const _StatusMessage({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: EdgeInsets.zero,
      color: color.withValues(alpha: 0.08),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 56, color: color),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center, style: textTheme.titleLarge?.copyWith(color: color)),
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
            for (final entry in applicationDetails(application).entries)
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

/// Datos de una solicitud como pares "etiqueta: valor", para mostrarlos.
Map<String, String> applicationDetails(PartnerApplication application) {
  return switch (application) {
    BusinessApplication(:final business, :final ruc) => {
        'Negocio': business.name,
        'Categoría': business.category,
        'Dirección': business.address,
        'Celular': application.phone,
        'Descripción': business.description,
        'RUC': ruc ?? 'No indicado',
        'Correo del responsable': application.ownerEmail,
        'Fecha de solicitud': application.date,
      },
    CourierApplication(:final name, :final vehicle, :final plate) => {
        'Nombre': name,
        'Celular': application.phone,
        'Vehículo': vehicle.label,
        'Placa': ?plate, // solo si tiene placa (Dart 3.8+)
        'Correo': application.ownerEmail,
        'Fecha de solicitud': application.date,
      },
    _ => {'Solicitud': application.id},
  };
}
