// lib/widgets/session_scope.dart

import 'package:flutter/widgets.dart';
import '../models/session.dart';

/// Pone la sesión a disposición de toda la app (igual que CartScope).
///
/// - SessionScope.of(context): lee la sesión y se reconstruye cuando cambia.
/// - SessionScope.read(context): solo lee, sin reconstruir (para botones).
class SessionScope extends InheritedNotifier<Session> {
  const SessionScope({super.key, required Session session, required super.child})
      : super(notifier: session);

  static Session of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SessionScope>();
    assert(scope != null, 'No hay un SessionScope encima de este widget.');
    return scope!.notifier!;
  }

  static Session read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<SessionScope>();
    assert(scope != null, 'No hay un SessionScope encima de este widget.');
    return scope!.notifier!;
  }
}
