// test/partner_repository_test.dart
//
// Solicitudes de negocios y repartidores guardadas en la base: registro
// (cuenta + solicitud en una transacción) y cambios de estado.

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/models/app_state.dart';
import 'package:app_delivey/models/partner_application.dart';
import 'package:app_delivey/models/partner_repository.dart';
import 'package:app_delivey/models/session.dart';
import 'package:app_delivey/models/user.dart';

import 'helpers/test_database.dart';

void main() {
  late AppState state;
  late PartnerRepository repository;
  late Session session;

  // Datos de ejemplo de mock_data.dart:
  // b1..b4 negocios aprobados, b5 negocio pendiente,
  // r1 repartidor aprobado, r2 repartidor pendiente.
  setUp(() async {
    state = await openTestAppState();
    repository = state.partners;
    session = state.session;
  });
  tearDown(() => state.database.close());

  ApplicationStatus statusOf(String id) => [
        ...repository.businessApplications,
        ...repository.courierApplications,
      ].firstWhere((application) => application.id == id).status;

  /// Estado leído directamente de la base (no de la copia en memoria).
  Future<String> statusInDatabase(String table, int id) async =>
      (await state.database.db.query(table, columns: ['status'], where: 'id = ?', whereArgs: [id]))
          .single['status'] as String;

  BusinessDraft businessDraft({String? ruc}) => (
        name: 'Juguería Nueva',
        category: 'Juguería',
        address: 'Jr. Libertad 200, Quillabamba',
        phone: '900000030',
        description: 'Jugos naturales del valle',
        ruc: ruc,
      );

  group('solicitudes nuevas', () {
    test('un negocio nuevo queda pendiente y sin productos', () async {
      final error = await session.register(
        name: 'Rosa Huamán',
        email: 'rosa@correo.test',
        phone: '900000002',
        password: 'secreto1',
        role: UserRole.negocio,
        business: businessDraft(),
      );
      expect(error, isNull);
      await repository.load();

      final application = repository.applicationOf('rosa@correo.test') as BusinessApplication;
      expect(application.status, ApplicationStatus.pendiente);
      expect(application.business.products, isEmpty);
      expect(application.ruc, isNull);
      expect(application.id, 'b6');
      expect(repository.approvedBusinesses.map((business) => business.id), isNot(contains('b6')));
    });

    test('un repartidor guarda la placa solo si va en moto', () async {
      await session.register(
        name: 'Pedro Demo',
        email: 'pedro@correo.test',
        phone: '900000031',
        password: 'secreto1',
        role: UserRole.repartidor,
        courier: (vehicle: VehicleType.bicicleta, plate: '0000-XX'),
      );
      await repository.load();
      final application = repository.applicationOf('pedro@correo.test') as CourierApplication;
      expect(application.status, ApplicationStatus.pendiente);
      expect(application.plate, isNull);
      expect(application.name, 'Pedro Demo');
    });

    test('si la solicitud es rechazada por la base, tampoco se crea la cuenta', () async {
      // El RUC 20000000001 ya es del Fogón (UNIQUE).
      final error = await session.register(
        name: 'Rosa Huamán',
        email: 'rosa@correo.test',
        phone: '900000002',
        password: 'secreto1',
        role: UserRole.negocio,
        business: businessDraft(ruc: '20000000001'),
      );
      expect(error, 'Ese RUC ya está registrado');
      expect(session.isLoggedIn, isFalse);
      expect(await state.database.db.query('users', where: "email = 'rosa@correo.test'"), isEmpty);
    });

    test('una placa repetida se rechaza con un mensaje claro', () async {
      final error = await session.register(
        name: 'Pedro Demo',
        email: 'pedro@correo.test',
        phone: '900000031',
        password: 'secreto1',
        role: UserRole.repartidor,
        courier: (vehicle: VehicleType.moto, plate: '0000-xx'), // la de Luis (r2)
      );
      expect(error, 'Esa placa ya está registrada');
    });
  });

  group('aprobar y rechazar', () {
    test('aprobar una solicitud pendiente queda guardado en la base', () async {
      expect(await repository.approve('b5'), isNull);
      expect(statusOf('b5'), ApplicationStatus.aprobado);
      expect(await statusInDatabase('businesses', 5), 'aprobado');
      expect(await repository.approve('r2'), isNull);
      expect(await statusInDatabase('couriers', 2), 'aprobado');
    });

    test('rechazar exige un motivo y lo guarda', () async {
      expect(await repository.reject('b5', '   '), isNotNull);
      expect(statusOf('b5'), ApplicationStatus.pendiente);

      expect(await repository.reject('b5', 'Faltan datos de contacto'), isNull);
      final application = repository.applicationOf('negocio@quillaexpress.test')!;
      expect(application.status, ApplicationStatus.rechazado);
      expect(application.rejectionReason, 'Faltan datos de contacto');
      final row = await state.database.db.query('businesses', where: 'id = 5');
      expect(row.single['rejection_reason'], 'Faltan datos de contacto');
    });

    test('no se puede aprobar ni rechazar algo que no está pendiente', () async {
      expect(await repository.approve('b1'), isNotNull); // ya aprobado
      await repository.reject('r2', 'Placa no legible');
      expect(await repository.approve('r2'), isNotNull); // rechazado
      expect(statusOf('r2'), ApplicationStatus.rechazado);
    });

    test('una solicitud que no existe devuelve error', () async {
      expect(await repository.approve('x99'), isNotNull);
    });
  });

  group('suspender y reactivar', () {
    test('suspender un activo y luego reactivarlo', () async {
      expect(await repository.suspend('b1'), isNull);
      expect(statusOf('b1'), ApplicationStatus.suspendido);
      expect(await statusInDatabase('businesses', 1), 'suspendido');
      expect(await repository.reactivate('b1'), isNull);
      expect(statusOf('b1'), ApplicationStatus.aprobado);
    });

    test('solo se suspende lo aprobado y solo se reactiva lo suspendido', () async {
      expect(await repository.suspend('b5'), isNotNull); // pendiente
      expect(await repository.reactivate('b1'), isNotNull); // activo, no suspendido
      expect(await repository.reactivate('r2'), isNotNull); // pendiente
    });
  });

  test('los cambios siguen ahí al volver a leer la base', () async {
    await repository.suspend('b2');
    await repository.reject('b5', 'Datos incompletos');
    await repository.load();
    expect(statusOf('b2'), ApplicationStatus.suspendido);
    expect(statusOf('b5'), ApplicationStatus.rechazado);
  });

  test('avisa a la interfaz en cada cambio', () async {
    var notifications = 0;
    repository.addListener(() => notifications++);

    await repository.approve('b5');
    await repository.suspend('b5');
    await repository.approve('b1'); // inválido: no avisa
    expect(notifications, 2);
  });
}
