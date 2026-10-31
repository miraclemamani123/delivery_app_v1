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

/// Datos del formulario de registro de un negocio (solicitud nueva).
typedef BusinessDraft = ({
  String name,
  String category,
  String address,
  String phone,
  String description,
  String? ruc,
});

/// Datos del formulario de registro de un repartidor. Nombre y celular son
/// los de su cuenta.
typedef CourierDraft = ({VehicleType vehicle, String? plate});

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

  /// Datos de la solicitud como pares "etiqueta: valor", para mostrarlos.
  Map<String, String> get details;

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
  Map<String, String> get details => {
        'Negocio': business.name,
        'Categoría': business.category,
        'Dirección': business.address,
        'Celular': phone,
        'Descripción': business.description,
        'RUC': ruc ?? 'No indicado',
        'Correo del responsable': ownerEmail,
        'Fecha de solicitud': date,
      };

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

  /// Botón "Disponible" del panel: solo los disponibles reciben pedidos nuevos.
  final bool available;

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
    this.available = true,
  });

  @override
  String get displayName => name;

  @override
  Map<String, String> get details => {
        'Nombre': name,
        'Celular': phone,
        'Vehículo': vehicle.label,
        'Placa': ?plate, // solo si tiene placa (Dart 3.8+)
        'Correo': ownerEmail,
        'Fecha de solicitud': date,
      };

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
      available: available,
    );
  }
}
