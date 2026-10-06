// lib/models/partner_application.dart

/// Vehículo con el que reparte un repartidor.
enum VehicleType {
  moto('Moto'),
  bicicleta('Bicicleta'),
  aPie('A pie');

  final String label;

  const VehicleType(this.label);
}
