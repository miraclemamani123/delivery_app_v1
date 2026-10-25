// lib/widgets/app_state_scope.dart

import 'package:flutter/widgets.dart';
import '../models/app_state.dart';

/// Pone el estado de toda la app (base de datos, sesión, negocios y carrito)
/// a disposición de las pantallas que lo necesitan completo, como Acerca de.
/// No avisa cambios: las pantallas se actualizan con SessionScope,
/// PartnerScope y CartScope.
class AppStateScope extends InheritedWidget {
  final AppState state;

  const AppStateScope({super.key, required this.state, required super.child});

  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppStateScope>();
    assert(scope != null, 'No hay un AppStateScope encima de este widget.');
    return scope!.state;
  }

  @override
  bool updateShouldNotify(AppStateScope oldWidget) => state != oldWidget.state;
}
