// lib/screens/about_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../data/app_database.dart';
import '../widgets/cart_scope.dart';
import '../widgets/database_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';

/// Información de la app y del proyecto.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const String _version = '1.0.0';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Acerca de QuillaExpress')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ResponsiveCenter(
          maxWidth: 640,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const CircleAvatar(
                radius: 44,
                backgroundColor: AppColors.primary,
                child: Icon(Icons.delivery_dining, size: 52, color: AppColors.textLight),
              ),
              const SizedBox(height: 12),
              Text('QuillaExpress', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              // Opción oculta para la demo: pulsación larga sobre la versión.
              GestureDetector(
                onLongPress: () => _confirmReset(context),
                child: Text(
                  'Versión $_version',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'QuillaExpress conecta a los vecinos de Quillabamba con los '
                'restaurantes, panaderías, fruterías y farmacias de la ciudad, '
                'para recibir sus pedidos en casa sin salir bajo el sol de la selva.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              const Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.storefront, color: AppColors.primary),
                      title: Text('Negocios locales'),
                      subtitle: Text('Apoyamos al comercio de La Convención.'),
                    ),
                    ListTile(
                      leading: Icon(Icons.payments_outlined, color: AppColors.primary),
                      title: Text('Precios en soles'),
                      subtitle: Text('Ves el costo de envío antes de confirmar.'),
                    ),
                    ListTile(
                      leading: Icon(Icons.school_outlined, color: AppColors.primary),
                      title: Text('Proyecto académico'),
                      subtitle: Text(
                        'Proyecto final integrador universitario. Esta versión es '
                        'un prototipo visual: los datos son de ejemplo y no se '
                        'realizan pagos ni pedidos reales.',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: 'QuillaExpress',
                  applicationVersion: _version,
                ),
                icon: const Icon(Icons.description_outlined),
                label: const Text('Ver licencias'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Borra lo que se haya creado (cuentas, solicitudes, pedidos) y vuelve a
  /// cargar los datos de ejemplo de mock_data.dart.
  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restablecer datos de ejemplo'),
        content: const Text(
          'Se borrarán las cuentas, solicitudes y pedidos creados, y se cargarán '
          'otra vez los datos de ejemplo. ¿Quieres continuar?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Restablecer')),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final database = DatabaseScope.read(context);
    final session = SessionScope.read(context);
    final cart = CartScope.read(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Expanded(child: Text('Restableciendo datos...')),
            ],
          ),
        ),
      ),
    );

    String message = 'Datos de ejemplo restablecidos';
    try {
      await database.resetToSampleData();
      session.logout();
      cart.clear();
    } catch (error) {
      message = DbErrors.message(error);
    }
    navigator.pop(); // cierra el diálogo de progreso
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}
