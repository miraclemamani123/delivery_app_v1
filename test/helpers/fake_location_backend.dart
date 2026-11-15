// test/helpers/fake_location_backend.dart
//
// GPS falso para las pruebas: se configura el estado del celular (GPS
// encendido, permiso, precisión) y anota qué pidió la app.

import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'package:app_delivey/models/geo_point.dart';
import 'package:app_delivey/services/location_service.dart';

class FakeLocationBackend implements LocationBackend {
  @override
  bool isSupportedPlatform;
  bool serviceEnabled;
  LocationPermission permission;

  /// Lo que responde el sistema al pedir el permiso.
  LocationPermission permissionAfterRequest;
  LocationAccuracyStatus accuracyStatus;
  GeoPoint position;

  /// Si no es null, toda llamada lanza este error (plugin que falla).
  Object? throwError;

  int requestCount = 0;
  int openLocationSettingsCount = 0;
  int openAppSettingsCount = 0;

  /// Streams de posiciones abiertos (cada uno se quita al cancelarlo).
  final List<StreamController<GeoPoint>> _streams = [];

  /// Cuántos streams de posición siguen abiertos.
  int get streamListeners => _streams.length;

  FakeLocationBackend({
    this.isSupportedPlatform = true,
    this.serviceEnabled = true,
    this.permission = LocationPermission.whileInUse,
    this.permissionAfterRequest = LocationPermission.whileInUse,
    this.accuracyStatus = LocationAccuracyStatus.precise,
    this.position = (latitude: -12.8650, longitude: -72.6900),
    this.throwError,
  });

  void _maybeThrow() {
    if (throwError != null) throw throwError!;
  }

  /// El GPS informa una posición nueva a todos los streams abiertos.
  void emit(GeoPoint point) {
    for (final stream in [..._streams]) {
      stream.add(point);
    }
  }

  @override
  Future<bool> isServiceEnabled() async {
    _maybeThrow();
    return serviceEnabled;
  }

  @override
  Future<LocationPermission> checkPermission() async {
    _maybeThrow();
    return permission;
  }

  @override
  Future<LocationPermission> requestPermission() async {
    _maybeThrow();
    requestCount++;
    permission = permissionAfterRequest;
    return permission;
  }

  @override
  Future<LocationAccuracyStatus> accuracy() async {
    _maybeThrow();
    return accuracyStatus;
  }

  @override
  Future<bool> openLocationSettings() async {
    openLocationSettingsCount++;
    return true;
  }

  @override
  Future<bool> openAppSettings() async {
    openAppSettingsCount++;
    return true;
  }

  @override
  Future<GeoPoint> currentPosition() async {
    _maybeThrow();
    return position;
  }

  @override
  Stream<GeoPoint> positionStream() {
    _maybeThrow();
    late final StreamController<GeoPoint> controller;
    controller = StreamController<GeoPoint>(onCancel: () => _streams.remove(controller));
    _streams.add(controller);
    return controller.stream;
  }
}
