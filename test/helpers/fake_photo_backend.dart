// test/helpers/fake_photo_backend.dart
//
// Cámara falsa para las pruebas: decide si hay cámara y qué devuelve cada
// pedido de foto (una ruta, null = canceló, o un error).

import 'package:app_delivey/services/delivery_photo_service.dart';

class FakePhotoBackend implements PhotoBackend {
  @override
  bool supportsCamera;

  /// Lo que devuelve la cámara: una ruta, null (canceló) o un error si [cameraError].
  String? cameraResult;
  Object? cameraError;

  /// Lo que devuelve el selector de archivos.
  String? fileResult;

  int cameraCount = 0;
  int fileCount = 0;

  FakePhotoBackend({this.supportsCamera = false, this.cameraResult, this.cameraError, this.fileResult});

  @override
  Future<String?> takePhoto() async {
    cameraCount++;
    if (cameraError != null) throw cameraError!;
    return cameraResult;
  }

  @override
  Future<String?> pickImageFile() async {
    fileCount++;
    return fileResult;
  }
}
