// lib/main.dart

import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'data/app_database.dart';
import 'models/app_state.dart';
import 'widgets/app_state_scope.dart';
import 'widgets/cart_scope.dart';
import 'widgets/partner_scope.dart';
import 'widgets/role_guard.dart';
import 'widgets/session_scope.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // En Linux y Windows, SQLite se usa a través de FFI (viene incluido en la app).
  AppDatabase.initDesktop();
  runApp(const _StartupApp(message: 'Preparando QuillaExpress...'));

  try {
    final stopwatch = Stopwatch()..start();
    final database = await AppDatabase.open();
    debugPrint('Base de datos abierta en ${stopwatch.elapsedMilliseconds} ms: ${database.path} '
        '(SQLite ${await database.sqliteVersion()})');
    runApp(QuillaExpressApp(state: await AppState.load(database)));
  } catch (error) {
    // Sin base no se puede seguir, pero la app no se cierra: explica qué pasó.
    debugPrint('No se pudo abrir la base de datos: $error');
    runApp(const _StartupApp(
      message: 'No se pudo abrir la base de datos de QuillaExpress. '
          'Cierra la app y vuelve a abrirla.',
      isError: true,
    ));
  }
}

class QuillaExpressApp extends StatefulWidget {
  /// Base de datos, sesión, negocios y carrito, ya cargados (AppState.load).
  final AppState state;

  const QuillaExpressApp({super.key, required this.state});

  @override
  State<QuillaExpressApp> createState() => _QuillaExpressAppState();
}

class _QuillaExpressAppState extends State<QuillaExpressApp> {
  @override
  void dispose() {
    widget.state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AppStateScope(
      state: state,
      child: SessionScope(
        session: state.session,
        child: PartnerScope(
          repository: state.partners,
          child: CartScope(
            cart: state.cart,
            child: MaterialApp(
              title: 'QuillaExpress',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              // Cada rol tiene su propia pantalla de inicio (tienda o panel).
              home: const RoleHome(),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pantalla mientras se abre la base (o si no se pudo abrir).
class _StartupApp extends StatelessWidget {
  final String message;
  final bool isError;

  const _StartupApp({required this.message, this.isError = false});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'QuillaExpress',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isError)
                      Icon(Icons.error_outline, size: 56, color: theme.colorScheme.error)
                    else
                      const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(message, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
