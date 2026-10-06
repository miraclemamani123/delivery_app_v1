// lib/models/partner_application.dart

import 'business.dart';

/// Estado de una solicitud de negocio o repartidor.
///
/// Cambios permitidos (los aplica PartnerRepository):
/// - pendiente → aprobado o rechazado (con motivo)
/// - aprobado → suspendido, y suspendido → aprobado (reactivar)
enum ApplicationStatus {
  pendiente('Pendiente'),
  aprobado('Aprobado'),
  rechazado('Rechazado'),
  suspendido('Suspendido');

  final String label;

  const ApplicationStatus(this.label);
}

/// Vehículo con el que reparte un repartidor.
enum VehicleType {
  moto('Moto'),
  bicicleta('Bicicleta'),
  aPie('A pie');

  final String label;

  const VehicleType(this.label);
}

/// Datos comunes de las solicitudes. Son inmutables: para cambiar el estado,
/// PartnerRepository crea una copia con copyWith.
abstract class PartnerApplication {
  final String id;
  final String ownerEmail;
  final String phone;
  final String date; // dd/mm/aaaa
  final ApplicationStatus status;
  final String? rejectionReason;

  const PartnerApplication({
    required this.id,
    required this.ownerEmail,
    required this.phone,
    required this.date,
    required this.status,
    this.rejectionReason,
  });

  /// Nombre que se muestra en las listas (negocio o repartidor).
  String get displayName;

  PartnerApplication copyWith({ApplicationStatus? status, String? rejectionReason});
}

/// Solicitud de un negocio. Incluye su ficha [business], que aparece en el
/// Home solo cuando la solicitud está aprobada.
class BusinessApplication extends PartnerApplication {
  final Business business;
  final String? ruc; // opcional y ficticio

  const BusinessApplication({
    required super.id,
    required super.ownerEmail,
    required super.phone,
    required super.date,
    required super.status,
    super.rejectionReason,
    required this.business,
    this.ruc,
  });

  @override
  String get displayName => business.name;

  @override
  BusinessApplication copyWith({ApplicationStatus? status, String? rejectionReason}) {
    return BusinessApplication(
      id: id,
      ownerEmail: ownerEmail,
      phone: phone,
      date: date,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      business: business,
      ruc: ruc,
    );
  }
}

/// Solicitud de un repartidor.
class CourierApplication extends PartnerApplication {
  final String name;
  final VehicleType vehicle;
  final String? plate; // solo si es moto (ficticia)

  const CourierApplication({
    required super.id,
    required super.ownerEmail,
    required super.phone,
    required super.date,
    required super.status,
    super.rejectionReason,
    required this.name,
    required this.vehicle,
    this.plate,
  });

  @override
  String get displayName => name;

  @override
  CourierApplication copyWith({ApplicationStatus? status, String? rejectionReason}) {
    return CourierApplication(
      id: id,
      ownerEmail: ownerEmail,
      phone: phone,
      date: date,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      name: name,
      vehicle: vehicle,
      plate: plate,
    );
  }
}
