// lib/widgets/database_scope.dart

import 'package:flutter/widgets.dart';
import '../data/app_database.dart';

/// Pone la base de datos a disposición de toda la app (igual que CartScope y
/// SessionScope). La base no cambia, así que no avisa cambios: las pantallas
/// se actualizan a través de Session y PartnerRepository.
class DatabaseScope extends InheritedWidget {
  final AppDatabase database;

  const DatabaseScope({super.key, required this.database, required super.child});

  static AppDatabase read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<DatabaseScope>();
    assert(scope != null, 'No hay un DatabaseScope encima de este widget.');
    return scope!.database;
  }

  @override
  bool updateShouldNotify(DatabaseScope oldWidget) => database != oldWidget.database;
}
