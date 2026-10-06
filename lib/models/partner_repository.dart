// lib/models/partner_repository.dart

import 'package:flutter/foundation.dart';
import '../data/mock_data.dart';
import 'business.dart';
import 'partner_application.dart';

/// Repositorio en memoria de negocios y repartidores (sus solicitudes y
/// estados). Avisa a la interfaz con notifyListeners(), igual que el carrito
/// y la sesión. Arranca con los datos de ejemplo de mock_data.dart.
class PartnerRepository extends ChangeNotifier {
  final List<BusinessApplication> _businesses;
  final List<CourierApplication> _couriers;

  PartnerRepository({
    List<BusinessApplication>? businesses,
    List<CourierApplication>? couriers,
  })  : _businesses = [...(businesses ?? MockData.businessApplications)],
        _couriers = [...(couriers ?? MockData.courierApplications)];

  List<BusinessApplication> get businessApplications => List.unmodifiable(_businesses);
  List<CourierApplication> get courierApplications => List.unmodifiable(_couriers);

  /// Negocios que se muestran en el Home: solo los aprobados.
  List<Business> get approvedBusinesses => [
        for (final application in _businesses)
          if (application.status == ApplicationStatus.aprobado) application.business,
      ];

  /// false si el negocio fue suspendido (o ya no está aprobado).
  bool isBusinessAvailable(String businessId) =>
      approvedBusinesses.any((business) => business.id == businessId);

  /// Solicitud (de negocio o repartidor) de un usuario, si tiene.
  PartnerApplication? applicationOf(String email) {
    final normalized = email.trim().toLowerCase();
    for (final application in [..._businesses, ..._couriers]) {
      if (application.ownerEmail == normalized) return application;
    }
    return null;
  }

  // ---------- Nuevas solicitudes ----------

  /// Devuelve null si se envió, o un mensaje de error.
  String? submitBusiness({
    required String ownerEmail,
    required String name,
    required String category,
    required String address,
    required String phone,
    required String description,
    String? ruc,
  }) {
    if (applicationOf(ownerEmail) != null) return 'Ya enviaste una solicitud';
    final id = 'b${_businesses.length + 1}';
    _businesses.add(BusinessApplication(
      id: id,
      ownerEmail: ownerEmail.trim().toLowerCase(),
      phone: phone,
      date: _today(),
      status: ApplicationStatus.pendiente,
      ruc: (ruc == null || ruc.trim().isEmpty) ? null : ruc.trim(),
      business: Business(
        id: id,
        name: name.trim(),
        category: category,
        description: description.trim(),
        address: address.trim(),
        deliveryTime: MockData.newBusinessDeliveryTime,
        rating: 0, // sin calificaciones todavía
        deliveryFee: MockData.newBusinessDeliveryFee,
        products: const [],
      ),
    ));
    notifyListeners();
    return null;
  }

  /// Devuelve null si se envió, o un mensaje de error.
  String? submitCourier({
    required String ownerEmail,
    required String name,
    required String phone,
    required VehicleType vehicle,
    String? plate,
  }) {
    if (applicationOf(ownerEmail) != null) return 'Ya enviaste una solicitud';
    _couriers.add(CourierApplication(
      id: 'r${_couriers.length + 1}',
      ownerEmail: ownerEmail.trim().toLowerCase(),
      phone: phone,
      date: _today(),
      status: ApplicationStatus.pendiente,
      name: name.trim(),
      vehicle: vehicle,
      plate: vehicle == VehicleType.moto ? plate?.trim().toUpperCase() : null,
    ));
    notifyListeners();
    return null;
  }

  // ---------- Cambios de estado (super admin) ----------
  // Todos devuelven null si se aplicó, o un mensaje de error.

  String? approve(String id) =>
      _changeStatus(id, from: ApplicationStatus.pendiente, to: ApplicationStatus.aprobado);

  String? reject(String id, String reason) {
    if (reason.trim().isEmpty) return 'Escribe el motivo del rechazo';
    return _changeStatus(
      id,
      from: ApplicationStatus.pendiente,
      to: ApplicationStatus.rechazado,
      reason: reason.trim(),
    );
  }

  String? suspend(String id) =>
      _changeStatus(id, from: ApplicationStatus.aprobado, to: ApplicationStatus.suspendido);

  String? reactivate(String id) =>
      _changeStatus(id, from: ApplicationStatus.suspendido, to: ApplicationStatus.aprobado);

  String? _changeStatus(
    String id, {
    required ApplicationStatus from,
    required ApplicationStatus to,
    String? reason,
  }) {
    final businessIndex = _businesses.indexWhere((application) => application.id == id);
    final courierIndex = _couriers.indexWhere((application) => application.id == id);
    final PartnerApplication? current = businessIndex >= 0
        ? _businesses[businessIndex]
        : courierIndex >= 0
            ? _couriers[courierIndex]
            : null;

    if (current == null) return 'No se encontró la solicitud';
    if (current.status != from) {
      return 'No se puede pasar de "${current.status.label}" a "${to.label}"';
    }

    if (businessIndex >= 0) {
      _businesses[businessIndex] = _businesses[businessIndex].copyWith(status: to, rejectionReason: reason);
    } else {
      _couriers[courierIndex] = _couriers[courierIndex].copyWith(status: to, rejectionReason: reason);
    }
    notifyListeners();
    return null;
  }

  String _today() {
    final now = DateTime.now();
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    return '${twoDigits(now.day)}/${twoDigits(now.month)}/${now.year}';
  }
}
