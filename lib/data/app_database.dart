// lib/data/app_database.dart

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../core/utils/password_hasher.dart';
import '../models/geo_point.dart';
import '../models/order.dart';
import '../models/partner_application.dart';
import 'sample_data_loader.dart';

/// Base de datos SQLite de la app. El esquema está en assets/db/schema.sql.
///
/// - Abre (o crea) el archivo en la carpeta de documentos de la app.
/// - Si el archivo es de una versión anterior del esquema, lo migra
///   (`assets/db/migrations/v<N>.sql`) sin perder datos.
/// - Activa las llaves foráneas en cada conexión.
/// - Si la base está vacía, carga los datos de ejemplo de mock_data.dart.
class AppDatabase {
  static const String schemaAsset = 'assets/db/schema.sql';
  static const String fileName = 'quillaexpress.db';

  /// Versión 2: estado "listo" del pedido e historial de estados.
  /// Versión 3: ubicaciones del mapa (negocios y puntos de entrega).
  /// Versión 4: cola de pedidos, botón "Disponible" del repartidor y reembolsos.
  /// Versión 5: posición real del repartidor y evidencia de entrega (Fase 6).
  static const int schemaVersion = 5;

  static String migrationAsset(int version) => 'assets/db/migrations/v$version.sql';

  final Database db;
  final String path;
  final PasswordHasher hasher;
  final String _schemaSql;

  AppDatabase._(this.db, this.path, this.hasher, this._schemaSql);

  /// Carpeta (dentro de [filesDirectory]) con las fotos de evidencia de entrega.
  static const String evidenceFolder = 'evidencias';

  /// Carpeta de la app donde van los archivos que la base menciona por ruta
  /// relativa (las fotos de evidencia): la misma de la base,
  /// `<documentos>/QuillaExpress`. Una base en memoria (pruebas) usa una
  /// carpeta temporal.
  String get filesDirectory => path == inMemoryDatabasePath
      ? p.join(Directory.systemTemp.path, 'quillaexpress_test_files')
      : p.dirname(path);

  /// Inicializa SQLite para escritorio (Linux y Windows). Se llama una vez en main().
  static void initDesktop() {
    if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
  }

  /// Ruta del archivo: `<documentos>/QuillaExpress/quillaexpress.db`.
  static Future<String> defaultPath() async {
    final documents = await getApplicationDocumentsDirectory();
    return p.join(documents.path, 'QuillaExpress', fileName);
  }

  /// Abre la base. Las pruebas pasan [path] = inMemoryDatabasePath, su
  /// propio [factory], el [schemaSql] y las migraciones leídos del archivo
  /// ([loadMigration]) y un [hasher] rápido.
  static Future<AppDatabase> open({
    String? path,
    DatabaseFactory? factory,
    String? schemaSql,
    Future<String> Function(int version)? loadMigration,
    PasswordHasher hasher = const PasswordHasher(),
  }) async {
    final sql = schemaSql ?? await rootBundle.loadString(schemaAsset);
    final dbFactory = factory ?? databaseFactory;
    final dbPath = path ?? await defaultPath();
    if (dbPath != inMemoryDatabasePath) {
      await Directory(p.dirname(dbPath)).create(recursive: true);
    }

    final db = await dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        // sqflite reutiliza la conexión de una misma ruta; una base en memoria
        // (pruebas) debe empezar siempre nueva.
        singleInstance: dbPath != inMemoryDatabasePath,
        onConfigure: (db) async {
          // Si hay que migrar, las llaves foráneas se activan después: al
          // reconstruir una tabla, borrarla activaría los ON DELETE CASCADE.
          final version = (await db.rawQuery('PRAGMA user_version')).first.values.first as int;
          if (version == 0 || version >= schemaVersion) await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) => _createSchema(db, sql),
        onUpgrade: (db, oldVersion, newVersion) async {
          final load = loadMigration ?? (version) => rootBundle.loadString(migrationAsset(version));
          // Permite renombrar la tabla reconstruida aunque otros triggers la
          // mencionen (ver assets/db/migrations/v2.sql).
          await db.execute('PRAGMA legacy_alter_table = ON');
          for (var version = oldVersion + 1; version <= newVersion; version++) {
            await _createSchema(db, await load(version));
          }
        },
      ),
    );
    await db.execute('PRAGMA legacy_alter_table = OFF');
    await db.execute('PRAGMA foreign_keys = ON');
    // Después de una migración, ningún dato puede quedar huérfano.
    final orphans = await db.rawQuery('PRAGMA foreign_key_check');
    if (orphans.isNotEmpty) {
      await db.close();
      throw StateError('La base de datos tiene referencias rotas: $orphans');
    }

    final database = AppDatabase._(db, dbPath, hasher, sql);
    if (await database.isEmpty()) await SampleDataLoader(database).load();
    return database;
  }

  /// Versión de SQLite que usa la app (la que viene incluida).
  Future<String> sqliteVersion() async =>
      (await db.rawQuery('SELECT sqlite_version() AS v')).first['v'] as String;

  Future<bool> isEmpty() async {
    final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM users');
    return (rows.first['n'] as int) == 0;
  }

  /// Borra todo y vuelve a cargar los datos de ejemplo
  /// (opción oculta de la pantalla Acerca de).
  Future<void> resetToSampleData() async {
    // Sin llaves foráneas mientras se borran las tablas (no se puede
    // cambiar dentro de una transacción).
    await db.execute('PRAGMA foreign_keys = OFF');
    try {
      await db.transaction((txn) async {
        final tables = await txn.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
        );
        for (final table in tables) {
          await txn.execute('DROP TABLE IF EXISTS "${table['name']}"');
        }
        await _createSchema(txn, _schemaSql);
      });
    } finally {
      await db.execute('PRAGMA foreign_keys = ON');
    }
    // Las fotos de evidencia eran de pedidos que ya no existen.
    final evidence = Directory(p.join(filesDirectory, evidenceFolder));
    try {
      // Síncrono: es una carpeta pequeña y se usa en una opción oculta.
      if (evidence.existsSync()) evidence.deleteSync(recursive: true);
    } on FileSystemException {
      // Si no se pudieron borrar, solo ocupan espacio: la base ya está limpia.
    }
    await SampleDataLoader(this).load();
  }

  Future<void> close() => db.close();

  static Future<void> _createSchema(DatabaseExecutor db, String sql) async {
    for (final statement in splitStatements(sql)) {
      await db.execute(statement);
    }
  }

  /// Separa el script en sentencias. Respeta los bloques BEGIN ... END de los
  /// triggers y omite los PRAGMA (la versión y las llaves foráneas las maneja
  /// la app al abrir la base).
  static List<String> splitStatements(String sql) {
    final statements = <String>[];
    final current = StringBuffer();
    var inTrigger = false;

    for (final rawLine in const LineSplitter().convert(sql)) {
      final commentStart = rawLine.indexOf('--');
      final line = (commentStart >= 0 ? rawLine.substring(0, commentStart) : rawLine).trimRight();
      if (line.trim().isEmpty) continue;

      current.writeln(line);
      final upper = line.trim().toUpperCase();
      if (upper.startsWith('CREATE TRIGGER')) inTrigger = true;

      final ends = inTrigger ? upper == 'END;' : upper.endsWith(';');
      if (ends) {
        final statement = current.toString().trim();
        if (!statement.toUpperCase().startsWith('PRAGMA')) statements.add(statement);
        current.clear();
        inTrigger = false;
      }
    }
    return statements;
  }
}

/// Convierte un error de SQLite en un mensaje claro para el usuario.
/// Los triggers ya traen su mensaje en español (RAISE).
class DbErrors {
  static const String generic = 'No se pudo guardar. Revisa los datos e inténtalo de nuevo.';

  static const Map<String, String> _uniqueMessages = {
    'users.email': 'Ya existe una cuenta con ese correo',
    'users.role': 'No se puede crear otra cuenta de administrador',
    'businesses.ruc': 'Ese RUC ya está registrado',
    'businesses.owner_user_id': 'Ya enviaste una solicitud',
    'couriers.plate': 'Esa placa ya está registrada',
    'couriers.user_id': 'Ya enviaste una solicitud',
    'payments.order_id': 'Este pedido ya fue pagado',
    'products.business_id, products.name': 'Ya tienes un producto con ese nombre',
    'favorites.user_id, favorites.business_id': 'Ese negocio ya está en tus favoritos',
  };

  static String message(Object error) {
    if (error is! DatabaseException) return generic;
    final text = error.toString();

    final unique = RegExp(r'UNIQUE constraint failed: ([\w., ]+?)(?:\s*\(|,? constraint|\)|$)')
        .firstMatch(text);
    if (unique != null) return _uniqueMessages[unique.group(1)!.trim()] ?? generic;
    if (text.contains('CHECK constraint failed')) return 'Algún dato no es válido. Revísalo e inténtalo de nuevo.';
    if (text.contains('FOREIGN KEY constraint failed')) {
      return 'No se puede completar: el dato está relacionado con otros registros.';
    }

    // Mensaje de un trigger (RAISE): es el texto entre la sentencia y el código.
    final trigger = _triggerMessage(text);
    return trigger ?? generic;
  }

  static String? _triggerMessage(String text) {
    // Formato de sqflite_common_ffi:
    // "SqliteException(1811): while executing statement, <mensaje>, constraint failed (code 1811)"
    final match = RegExp(r'while executing(?: statement)?, (.+?), constraint failed').firstMatch(text);
    return match?.group(1);
  }
}

/// Conversión entre los ids numéricos de la base y los de la interfaz
/// ("b1", "p1", "r1", "QX-1043"), para tocar poco las pantallas.
class DbIds {
  static String business(int id) => 'b$id';
  static String product(int id) => 'p$id';
  static String courier(int id) => 'r$id';
  static String order(int id) => 'QX-$id';

  /// "b12" → 12. null si no tiene el formato esperado.
  static int? parse(String id, String prefix) =>
      id.startsWith(prefix) ? int.tryParse(id.substring(prefix.length)) : null;
}

/// Conversiones de montos y fechas entre la base y los modelos.
class DbFormat {
  /// S/ 18.50 → 1850 céntimos.
  static int toCents(double amount) => (amount * 100).round();
  static double fromCents(int cents) => cents / 100;

  /// '2026-10-03' o '2026-10-03 13:10:00' → '03/10/2026'.
  static String displayDate(String iso) {
    final date = iso.substring(0, 10).split('-');
    return '${date[2]}/${date[1]}/${date[0]}';
  }

  /// '03/10/2026' → '2026-10-03'.
  static String isoDate(String display) {
    final parts = display.split('/');
    return '${parts[2]}-${parts[1]}-${parts[0]}';
  }

  /// '30-40 min' → (30, 40).
  static (int, int) minutes(String deliveryTime) {
    final numbers = RegExp(r'\d+').allMatches(deliveryTime).map((m) => int.parse(m.group(0)!)).toList();
    if (numbers.isEmpty) return (30, 45);
    return (numbers.first, numbers.last);
  }

  /// Punto del mapa desde dos columnas (null si no tiene ubicación).
  static GeoPoint? point(Object? latitude, Object? longitude) => latitude == null || longitude == null
      ? null
      : (latitude: (latitude as num).toDouble(), longitude: (longitude as num).toDouble());

  /// (30, 40) → '30-40 min'.
  static String deliveryTime(int min, int max) => '$min-$max min';

  static String now() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)} '
        '${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
  }
}

// ---------- Valores de los enums en la base ----------

String vehicleToDb(VehicleType vehicle) => switch (vehicle) {
      VehicleType.moto => 'moto',
      VehicleType.bicicleta => 'bicicleta',
      VehicleType.aPie => 'a_pie',
    };

VehicleType vehicleFromDb(String value) =>
    VehicleType.values.firstWhere((vehicle) => vehicleToDb(vehicle) == value);

String orderStatusToDb(OrderStatus status) => switch (status) {
      OrderStatus.enPreparacion => 'en_preparacion',
      OrderStatus.listo => 'listo',
      OrderStatus.enCamino => 'en_camino',
      OrderStatus.entregado => 'entregado',
      OrderStatus.cancelado => 'cancelado',
    };

OrderStatus orderStatusFromDb(String value) =>
    OrderStatus.values.firstWhere((status) => orderStatusToDb(status) == value);

String paymentMethodToDb(PaymentMethod method) => switch (method) {
      PaymentMethod.efectivo => 'efectivo',
      PaymentMethod.yapePlin => 'yape_plin',
      PaymentMethod.tarjeta => 'tarjeta',
    };

PaymentMethod paymentMethodFromDb(String value) =>
    PaymentMethod.values.firstWhere((method) => paymentMethodToDb(method) == value);
