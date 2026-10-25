// lib/screens/admin_panel_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/partner_application.dart';
import '../models/user.dart';
import '../widgets/account_menu_button.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/role_guard.dart';
import 'application_detail_screen.dart';

/// Panel del super admin: pestañas Negocios y Repartidores, cada una con
/// sus solicitudes pendientes, activos, suspendidos y rechazados.
/// Solo el rol superadmin puede verlo.
class AdminPanelScreen extends StatelessWidget {
  const AdminPanelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleGuard(
      allowed: {UserRole.superadmin},
      child: _AdminPanelView(),
    );
  }
}

class _AdminPanelView extends StatelessWidget {
  const _AdminPanelView();

  @override
  Widget build(BuildContext context) {
    final repository = PartnerScope.of(context);
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    int pending(List<PartnerApplication> list) =>
        list.where((application) => application.status == ApplicationStatus.pendiente).length;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Panel de administración'),
          // Es el inicio del super admin: sin "atrás", con su menú de cuenta.
          actions: [if (!Navigator.canPop(context)) const AccountMenuButton()],
          bottom: TabBar(
            // Sobre el AppBar verde, las pestañas usan el color de texto del AppBar.
            labelColor: onPrimary,
            unselectedLabelColor: onPrimary.withValues(alpha: 0.92),
            indicatorColor: onPrimary,
            tabs: [
              _TabLabel(
                icon: Icons.storefront,
                text: 'Negocios',
                pending: pending(repository.businessApplications),
              ),
              _TabLabel(
                icon: Icons.delivery_dining,
                text: 'Repartidores',
                pending: pending(repository.courierApplications),
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _ApplicationsList(applications: repository.businessApplications),
            _ApplicationsList(applications: repository.courierApplications),
          ],
        ),
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  final IconData icon;
  final String text;
  final int pending;

  const _TabLabel({required this.icon, required this.text, required this.pending});

  @override
  Widget build(BuildContext context) {
    return Tab(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 6),
          Flexible(child: Text(text, overflow: TextOverflow.ellipsis)),
          if (pending > 0) ...[
            const SizedBox(width: 6),
            Badge(label: Text('$pending')),
          ],
        ],
      ),
    );
  }
}

/// Lista de solicitudes agrupadas por estado.
class _ApplicationsList extends StatelessWidget {
  final List<PartnerApplication> applications;

  const _ApplicationsList({required this.applications});

  static const List<(ApplicationStatus, String)> _sections = [
    (ApplicationStatus.pendiente, 'Pendientes'),
    (ApplicationStatus.aprobado, 'Activos'),
    (ApplicationStatus.suspendido, 'Suspendidos'),
    (ApplicationStatus.rechazado, 'Rechazados'),
  ];

  @override
  Widget build(BuildContext context) {
    return ResponsiveCenter(
      maxWidth: 800,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          for (final (status, title) in _sections) ...[
            _SectionHeader(
              title: title,
              count: applications.where((application) => application.status == status).length,
            ),
            for (final application in applications)
              if (application.status == status) _ApplicationTile(application: application),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int count;

  const _SectionHeader({required this.title, required this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        count == 0 ? '$title (ninguno)' : '$title ($count)',
        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _ApplicationTile extends StatelessWidget {
  final PartnerApplication application;

  const _ApplicationTile({required this.application});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = switch (application) {
      BusinessApplication(:final business) => '${business.category} · ${application.date}',
      CourierApplication(:final vehicle) => '${vehicle.label} · ${application.date}',
      _ => application.date,
    };

    return Card(
      child: ListTile(
        leading: Icon(
          application is BusinessApplication ? Icons.storefront : Icons.delivery_dining,
          color: AppColors.primary,
        ),
        title: Text(application.displayName, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, style: theme.textTheme.bodySmall),
        trailing: _quickAction(context),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ApplicationDetailScreen(applicationId: application.id)),
        ),
      ),
    );
  }

  /// Suspender (activos) o Reactivar (suspendidos) directo desde la lista.
  /// Las pendientes se revisan en su detalle.
  Widget? _quickAction(BuildContext context) {
    return switch (application.status) {
      ApplicationStatus.aprobado => TextButton(
          onPressed: () => suspendWithConfirmation(context, application),
          style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
          child: const Text('Suspender'),
        ),
      ApplicationStatus.suspendido => TextButton(
          onPressed: () => reactivateWithConfirmation(context, application),
          child: const Text('Reactivar'),
        ),
      ApplicationStatus.pendiente || ApplicationStatus.rechazado => const Icon(Icons.chevron_right),
    };
  }
}
