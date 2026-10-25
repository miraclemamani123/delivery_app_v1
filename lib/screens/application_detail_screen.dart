// lib/screens/application_detail_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/partner_application.dart';
import '../models/user.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/role_guard.dart';

/// Detalle de una solicitud para el super admin, con las acciones según su
/// estado: aprobar, rechazar (con motivo), suspender o reactivar.
/// Solo el rol superadmin puede verlo.
class ApplicationDetailScreen extends StatelessWidget {
  final String applicationId;

  const ApplicationDetailScreen({super.key, required this.applicationId});

  @override
  Widget build(BuildContext context) {
    return RoleGuard(
      allowed: const {UserRole.superadmin},
      child: _ApplicationDetailView(applicationId: applicationId),
    );
  }
}

class _ApplicationDetailView extends StatelessWidget {
  final String applicationId;

  const _ApplicationDetailView({required this.applicationId});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final repository = PartnerScope.of(context);
    // Se busca en vivo: al cambiar el estado, la pantalla se actualiza.
    final application = [
      ...repository.businessApplications,
      ...repository.courierApplications,
    ].where((application) => application.id == applicationId).firstOrNull;

    if (application == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Solicitud')),
        body: const Center(child: Text('No se encontró la solicitud.')),
      );
    }

    final isBusiness = application is BusinessApplication;

    return Scaffold(
      appBar: AppBar(title: Text(isBusiness ? 'Solicitud de negocio' : 'Solicitud de repartidor')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ResponsiveCenter(
          maxWidth: 640,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(isBusiness ? Icons.storefront : Icons.delivery_dining, size: 40, color: AppColors.primary),
                  const SizedBox(width: 12),
                  Expanded(child: Text(application.displayName, style: theme.textTheme.titleLarge)),
                ],
              ),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: StatusLabel(status: application.status)),
              if (application.status == ApplicationStatus.rechazado) ...[
                const SizedBox(height: 8),
                Text(
                  'Motivo del rechazo: ${application.rejectionReason ?? '-'}',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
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
              ),
              const SizedBox(height: 20),
              ..._actions(context, application),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _actions(BuildContext context, PartnerApplication application) {
    final errorColor = Theme.of(context).colorScheme.error;
    const padding = EdgeInsets.symmetric(vertical: 14);

    return switch (application.status) {
      ApplicationStatus.pendiente => [
          ElevatedButton.icon(
            onPressed: () => _approve(context, application),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textLight,
              padding: padding,
            ),
            icon: const Icon(Icons.check),
            label: const Text('Aprobar'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _reject(context, application),
            style: OutlinedButton.styleFrom(
              foregroundColor: errorColor,
              side: BorderSide(color: errorColor),
              padding: padding,
            ),
            icon: const Icon(Icons.close),
            label: const Text('Rechazar'),
          ),
        ],
      ApplicationStatus.aprobado => [
          OutlinedButton.icon(
            onPressed: () => suspendWithConfirmation(context, application),
            style: OutlinedButton.styleFrom(
              foregroundColor: errorColor,
              side: BorderSide(color: errorColor),
              padding: padding,
            ),
            icon: const Icon(Icons.block),
            label: const Text('Suspender'),
          ),
        ],
      ApplicationStatus.suspendido => [
          ElevatedButton.icon(
            onPressed: () => reactivateWithConfirmation(context, application),
            style: ElevatedButton.styleFrom(padding: padding),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Reactivar'),
          ),
        ],
      ApplicationStatus.rechazado => const [],
    };
  }

  Future<void> _approve(BuildContext context, PartnerApplication application) async {
    final error = await PartnerScope.read(context).approve(application.id);
    if (!context.mounted) return;
    _showResult(context, error, '${application.displayName} fue aprobado.');
  }

  Future<void> _reject(BuildContext context, PartnerApplication application) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectDialog(),
    );
    if (reason == null || !context.mounted) return;
    final error = await PartnerScope.read(context).reject(application.id, reason);
    if (!context.mounted) return;
    _showResult(context, error, 'Solicitud de ${application.displayName} rechazada.');
  }
}

/// Diálogo para rechazar: el motivo es obligatorio.
class _RejectDialog extends StatefulWidget {
  const _RejectDialog();

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rechazar solicitud'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _reasonController,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Motivo del rechazo',
            hintText: 'Ej. faltan datos de contacto',
          ),
          validator: (value) =>
              (value == null || value.trim().isEmpty) ? 'El motivo es obligatorio' : null,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        ElevatedButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.pop(context, _reasonController.text.trim());
            }
          },
          child: const Text('Rechazar'),
        ),
      ],
    );
  }
}

/// Etiqueta con el color y el ícono del estado de la solicitud.
class StatusLabel extends StatelessWidget {
  final ApplicationStatus status;

  const StatusLabel({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = AppStatusColors.of(context).forApplication(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 14, color: style.color),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: theme.textTheme.labelMedium?.copyWith(color: style.color, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

// ---------- Acciones con confirmación (también las usa el panel) ----------

Future<void> suspendWithConfirmation(BuildContext context, PartnerApplication application) async {
  final isBusiness = application is BusinessApplication;
  final confirmed = await _confirm(
    context,
    title: 'Suspender a ${application.displayName}',
    message: isBusiness
        ? 'El negocio dejará de aparecer en el inicio. Los pedidos ya hechos no se borran.'
        : 'El repartidor no podrá recibir entregas mientras esté suspendido.',
    confirmLabel: 'Suspender',
  );
  if (!confirmed || !context.mounted) return;
  final error = await PartnerScope.read(context).suspend(application.id);
  if (!context.mounted) return;
  _showResult(context, error, '${application.displayName} fue suspendido.');
}

Future<void> reactivateWithConfirmation(BuildContext context, PartnerApplication application) async {
  final confirmed = await _confirm(
    context,
    title: 'Reactivar a ${application.displayName}',
    message: application is BusinessApplication
        ? 'El negocio volverá a aparecer en el inicio.'
        : 'El repartidor volverá a estar activo.',
    confirmLabel: 'Reactivar',
  );
  if (!confirmed || !context.mounted) return;
  final error = await PartnerScope.read(context).reactivate(application.id);
  if (!context.mounted) return;
  _showResult(context, error, '${application.displayName} fue reactivado.');
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancelar')),
        ElevatedButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(confirmLabel)),
      ],
    ),
  );
  return result ?? false;
}

void _showResult(BuildContext context, String? error, String successMessage) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(error ?? successMessage)));
}
