// lib/models/partner_repository.dart

import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/app_database.dart';
import '../data/catalog_dao.dart';
import '../data/partners_dao.dart';
import 'business.dart';
import 'partner_application.dart';

/// Negocios y repartidores (sus solicitudes y estados), leídos de la base de
/// datos. Guarda una copia en memoria para que las pantallas la lean al
/// instante, y avisa a la interfaz con notifyListeners() cuando cambia.
class PartnerRepository extends ChangeNotifier {
  final PartnersDao _dao;
  final CatalogDao _catalog;
  List<BusinessApplication> _businesses = const [];
  List<CourierApplication> _couriers = const [];
  List<String> _categories = const [];

  PartnerRepository(AppDatabase database)
      : _dao = PartnersDao(database),
        _catalog = CatalogDao(database);

  /// Vuelve a leer de la base las solicitudes (con sus negocios y productos)
  /// y las categorías.
  Future<void> load() async {
    _businesses = await _dao.businessApplications();
    _couriers = await _dao.courierApplications();
    _categories = await _catalog.categoryNames();
    notifyListeners();
  }

  /// Categorías que puede elegir un negocio al registrarse (tabla categories).
  List<String> get categories => List.unmodifiable(_categories);

  /// Categorías que tienen al menos un negocio aprobado (pantalla Categorías).
  List<String> get categoriesWithBusinesses {
    final used = approvedBusinesses.map((business) => business.category).toSet();
    return [for (final category in _categories) if (used.contains(category)) category];
  }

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

  // ---------- Cambios de estado (super admin) ----------
  // Todos devuelven null si se aplicó, o un mensaje de error.
  // Las solicitudes nuevas se crean al registrarse (Session.register).

  Future<String?> approve(String id) =>
      _changeStatus(id, from: ApplicationStatus.pendiente, to: ApplicationStatus.aprobado);

  Future<String?> reject(String id, String reason) async {
    if (reason.trim().isEmpty) return 'Escribe el motivo del rechazo';
    return _changeStatus(
      id,
      from: ApplicationStatus.pendiente,
      to: ApplicationStatus.rechazado,
      reason: reason.trim(),
    );
  }

  Future<String?> suspend(String id) =>
      _changeStatus(id, from: ApplicationStatus.aprobado, to: ApplicationStatus.suspendido);

  Future<String?> reactivate(String id) =>
      _changeStatus(id, from: ApplicationStatus.suspendido, to: ApplicationStatus.aprobado);

  Future<String?> _changeStatus(
    String id, {
    required ApplicationStatus from,
    required ApplicationStatus to,
    String? reason,
  }) async {
    PartnerApplication? current;
    for (final application in [..._businesses, ..._couriers]) {
      if (application.id == id) current = application;
    }

    // Se revisa aquí para dar un mensaje claro; la base lo vuelve a revisar (trigger).
    if (current == null) return 'No se encontró la solicitud';
    if (current.status != from) {
      return 'No se puede pasar de "${current.status.label}" a "${to.label}"';
    }

    try {
      final updated = await _dao.changeStatus(id, to, reason: reason);
      if (!updated) return 'No se encontró la solicitud';
      // Un repartidor aprobado o reactivado recibe los pedidos en cola.
      if (current is CourierApplication && to == ApplicationStatus.aprobado) await _dao.assignWaitingOrders();
    } on DatabaseException catch (error) {
      return DbErrors.message(error);
    }
    await load();
    return null;
  }

  // ---------- Disponibilidad del repartidor ----------

  /// Botón "Disponible" del panel del repartidor. Al ponerse disponible
  /// recibe los pedidos en cola. Devuelve null, o un mensaje de error.
  Future<String?> setCourierAvailable(String courierEmail, bool available) async {
    try {
      final updated = await _dao.setCourierAvailable(courierEmail, available);
      if (!updated) return 'No se encontró tu cuenta de repartidor';
    } on DatabaseException catch (error) {
      return DbErrors.message(error);
    }
    await load();
    return null;
  }
}
