// lib/services/delivery_photo_service.dart

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../data/app_database.dart';

/// Qué pasó al pedir una foto.
enum PhotoStatus {
  /// Hay foto ([PhotoResult.path]).
  taken,

  /// La persona cerró la cámara o el selector sin elegir.
  cancelled,

  /// La cámara o el selector fallaron (o la plataforma no los tiene).
  failed,
}

typedef PhotoResult = ({PhotoStatus status, String? path});

/// Cámara y selector de archivos. La implementación real usa image_picker;
/// las pruebas ponen una falsa en [DeliveryPhotoService.backend].
abstract class PhotoBackend {
  /// true si se puede tomar una foto con la cámara (Android e iOS; en
  /// Windows y Linux image_picker no tiene cámara).
  bool get supportsCamera;

  /// Ruta temporal de la foto, o null si se canceló.
  Future<String?> takePhoto();

  /// Ruta de la imagen elegida desde un archivo, o null si se canceló.
  Future<String?> pickImageFile();
}

/// Implementación real con el paquete image_picker.
class ImagePickerBackend implements PhotoBackend {
  ImagePickerBackend();

  final ImagePicker _picker = ImagePicker();

  /// Calidad JPEG de la foto (0-100): ~70 se ve bien y pesa poco.
  static const int imageQuality = 70;

  /// Ancho máximo: suficiente para ver la puerta y el paquete.
  static const double maxWidth = 1600;

  @override
  bool get supportsCamera {
    if (kIsWeb) return false;
    try {
      return _picker.supportsImageSource(ImageSource.camera);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> takePhoto() async {
    final photo = await _picker.pickImage(
      source: ImageSource.camera,
      imageQuality: imageQuality,
      maxWidth: maxWidth,
      // No hace falta la ubicación de la foto (EXIF): la da el GPS aparte.
      requestFullMetadata: false,
    );
    return photo?.path;
  }

  @override
  Future<String?> pickImageFile() async {
    final image = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: imageQuality,
      maxWidth: maxWidth,
      requestFullMetadata: false,
    );
    return image?.path;
  }
}

/// Foto de evidencia de entrega: la toma (o la elige de un archivo donde no
/// hay cámara) y guarda una copia en la carpeta de la app.
///
/// Nunca cierra la app: si la cámara o el plugin fallan
/// (MissingPluginException, PlatformException u otro), responde
/// [PhotoStatus.failed] y la pantalla ofrece otra opción.
class DeliveryPhotoService {
  /// Se reemplaza en las pruebas por uno falso.
  static PhotoBackend backend = ImagePickerBackend();

  const DeliveryPhotoService._();

  static bool get hasCamera {
    try {
      return backend.supportsCamera;
    } catch (_) {
      return false;
    }
  }

  static Future<PhotoResult> takePhoto() => _pick(backend.takePhoto, 'takePhoto');

  static Future<PhotoResult> pickImageFile() => _pick(backend.pickImageFile, 'pickImageFile');

  static Future<PhotoResult> _pick(Future<String?> Function() pick, String name) async {
    try {
      final path = await pick();
      return path == null ? (status: PhotoStatus.cancelled, path: null) : (status: PhotoStatus.taken, path: path);
    } catch (error) {
      debugPrint('DeliveryPhotoService.$name: $error');
      return (status: PhotoStatus.failed, path: null);
    }
  }

  /// Copia la foto [source] a `<carpeta de la app>/evidencias/` con el número
  /// del pedido y la hora, y devuelve su ruta RELATIVA a la carpeta de la app
  /// (lo que se guarda en la base). Lanza FileSystemException si no se pudo.
  static Future<String> saveCopy(AppDatabase database, String source, String orderId) async {
    final folder = Directory(p.join(database.filesDirectory, AppDatabase.evidenceFolder));
    await folder.create(recursive: true);
    final extension = p.extension(source).isEmpty ? '.jpg' : p.extension(source).toLowerCase();
    final name = '$orderId-${DateTime.now().millisecondsSinceEpoch}$extension';
    await File(source).copy(p.join(folder.path, name));
    // Siempre con "/" en la base, también en Windows.
    return p.posix.join(AppDatabase.evidenceFolder, name);
  }

  /// Borra una copia guardada con [saveCopy] (si el pedido no se pudo marcar).
  static Future<void> deleteCopy(AppDatabase database, String relativePath) async {
    try {
      final file = File(p.join(database.filesDirectory, relativePath));
      if (await file.exists()) await file.delete();
    } on FileSystemException catch (error) {
      debugPrint('DeliveryPhotoService.deleteCopy: $error');
    }
  }
}
