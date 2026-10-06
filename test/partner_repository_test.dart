// test/partner_repository_test.dart
//
// Cambios de estado de las solicitudes de negocios y repartidores.

import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/models/partner_application.dart';
import 'package:app_delivey/models/partner_repository.dart';

void main() {
  late PartnerRepository repository;

  // Datos de ejemplo de mock_data.dart:
  // b1..b4 negocios aprobados, b5 negocio pendiente,
  // r1 repartidor aprobado, r2 repartidor pendiente.
  setUp(() => repository = PartnerRepository());

  ApplicationStatus statusOf(String id) => [
        ...repository.businessApplications,
        ...repository.courierApplications,
      ].firstWhere((application) => application.id == id).status;

  group('solicitudes nuevas', () {
    test('un negocio nuevo queda pendiente y sin productos', () {
      final error = repository.submitBusiness(
        ownerEmail: 'rosa@correo.test',
        name: 'Juguería Nueva',
        category: 'Juguería',
        address: 'Jr. Libertad 200, Quillabamba',
        phone: '900000030',
        description: 'Jugos naturales del valle',
      );
      expect(error, isNull);

      final application = repository.applicationOf('rosa@correo.test') as BusinessApplication;
      expect(application.status, ApplicationStatus.pendiente);
      expect(application.business.products, isEmpty);
      expect(application.ruc, isNull);
    });

    test('un repartidor guarda la placa solo si va en moto', () {
      repository.submitCourier(
        ownerEmail: 'pedro@correo.test',
        name: 'Pedro Demo',
        phone: '900000031',
        vehicle: VehicleType.bicicleta,
        plate: '0000-XX',
      );
      final application = repository.applicationOf('pedro@correo.test') as CourierApplication;
      expect(application.status, ApplicationStatus.pendiente);
      expect(application.plate, isNull);
    });

    test('un mismo correo no puede enviar dos solicitudes', () {
      final error = repository.submitCourier(
        ownerEmail: 'repartidor@quillaexpress.test', // ya tiene r2
        name: 'Luis Demo',
        phone: '900000020',
        vehicle: VehicleType.aPie,
      );
      expect(error, isNotNull);
    });
  });

  group('aprobar y rechazar', () {
    test('aprobar una solicitud pendiente', () {
      expect(repository.approve('b5'), isNull);
      expect(statusOf('b5'), ApplicationStatus.aprobado);
      expect(repository.approve('r2'), isNull);
      expect(statusOf('r2'), ApplicationStatus.aprobado);
    });

    test('rechazar exige un motivo y lo guarda', () {
      expect(repository.reject('b5', '   '), isNotNull);
      expect(statusOf('b5'), ApplicationStatus.pendiente);

      expect(repository.reject('b5', 'Faltan datos de contacto'), isNull);
      final application = repository.applicationOf('negocio@quillaexpress.test')!;
      expect(application.status, ApplicationStatus.rechazado);
      expect(application.rejectionReason, 'Faltan datos de contacto');
    });

    test('no se puede aprobar ni rechazar algo que no está pendiente', () {
      expect(repository.approve('b1'), isNotNull); // ya aprobado
      repository.reject('r2', 'Placa no legible');
      expect(repository.approve('r2'), isNotNull); // rechazado
      expect(statusOf('r2'), ApplicationStatus.rechazado);
    });

    test('una solicitud que no existe devuelve error', () {
      expect(repository.approve('x99'), isNotNull);
    });
  });

  group('suspender y reactivar', () {
    test('suspender un activo y luego reactivarlo', () {
      expect(repository.suspend('b1'), isNull);
      expect(statusOf('b1'), ApplicationStatus.suspendido);
      expect(repository.reactivate('b1'), isNull);
      expect(statusOf('b1'), ApplicationStatus.aprobado);
    });

    test('solo se suspende lo aprobado y solo se reactiva lo suspendido', () {
      expect(repository.suspend('b5'), isNotNull); // pendiente
      expect(repository.reactivate('b1'), isNotNull); // activo, no suspendido
      expect(repository.reactivate('r2'), isNotNull); // pendiente
    });
  });

  test('avisa a la interfaz en cada cambio', () {
    var notifications = 0;
    repository.addListener(() => notifications++);

    repository.approve('b5');
    repository.suspend('b5');
    repository.approve('b1'); // inválido: no avisa
    expect(notifications, 2);
  });
}
