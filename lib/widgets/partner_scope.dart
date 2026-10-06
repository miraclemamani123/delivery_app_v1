// lib/widgets/partner_scope.dart

import 'package:flutter/widgets.dart';
import '../models/partner_repository.dart';

/// Pone el repositorio de negocios y repartidores a disposición de toda la app
/// (igual que CartScope y SessionScope).
///
/// - PartnerScope.of(context): lee y se reconstruye cuando cambia.
/// - PartnerScope.read(context): solo lee, sin reconstruir (para botones).
class PartnerScope extends InheritedNotifier<PartnerRepository> {
  const PartnerScope({super.key, required PartnerRepository repository, required super.child})
      : super(notifier: repository);

  static PartnerRepository of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PartnerScope>();
    assert(scope != null, 'No hay un PartnerScope encima de este widget.');
    return scope!.notifier!;
  }

  static PartnerRepository read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<PartnerScope>();
    assert(scope != null, 'No hay un PartnerScope encima de este widget.');
    return scope!.notifier!;
  }
}
