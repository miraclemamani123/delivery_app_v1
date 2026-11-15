// lib/widgets/app_map.dart

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../core/theme/app_theme.dart';
import '../models/geo_point.dart';

/// Un punto marcado en el mapa (negocio, cliente o repartidor).
class AppMapMarker {
  final GeoPoint point;
  final IconData icon;
  final Color color;
  final String label;

  const AppMapMarker({required this.point, required this.icon, required this.color, required this.label});
}

/// Mapa de la app con OpenStreetMap: marcadores y, si hay, el recorrido.
///
/// - Las calles se descargan de internet (tile.openstreetmap.org). Si no hay
///   conexión, el mapa queda con fondo liso pero igual muestra los puntos y
///   el recorrido, con un aviso.
/// - Las ubicaciones son de ejemplo y el recorrido es en línea recta
///   (no hay servicio de rutas).
class AppMap extends StatefulWidget {
  final List<AppMapMarker> markers;

  /// Recorrido a dibujar (línea punteada), por ejemplo negocio → cliente.
  final List<GeoPoint> route;

  /// Si no es null, tocar el mapa elige un punto (ej. el punto de entrega).
  final ValueChanged<GeoPoint>? onTap;

  final double height;

  /// Si no es null y cambia, el mapa se centra en este punto (por ejemplo,
  /// al usar "Mi ubicación actual").
  final GeoPoint? focus;

  /// false: no descarga calles (las pruebas no usan internet).
  static bool useOnlineTiles = true;

  static const String _tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  // OpenStreetMap pide identificar la app que descarga las calles.
  static const String _userAgentPackage = 'com.example.app_delivey';

  const AppMap({
    super.key,
    required this.markers,
    this.route = const [],
    this.onTap,
    this.height = 220,
    this.focus,
  });

  @override
  State<AppMap> createState() => _AppMapState();
}

class _AppMapState extends State<AppMap> {
  bool _tilesFailed = false;
  final MapController _controller = MapController();

  @override
  void didUpdateWidget(AppMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final focus = widget.focus;
    if (focus != null && focus != oldWidget.focus) {
      // El mapa ya está dibujado: se mueve sin cambiar el zoom.
      _controller.move(_latLng(focus), _controller.camera.zoom);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static LatLng _latLng(GeoPoint point) => LatLng(point.latitude, point.longitude);

  void _onTileError() {
    if (_tilesFailed) return;
    // El error llega mientras se dibuja: se avisa en el siguiente cuadro.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _tilesFailed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final points = [for (final marker in widget.markers) _latLng(marker.point)];
    final online = AppMap.useOnlineTiles;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: points.isEmpty ? _latLng(GeoPoints.quillabamba) : points.first,
                initialZoom: 16,
                // Con dos o más puntos, el mapa se encuadra para mostrarlos todos.
                initialCameraFit: points.length > 1
                    ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(48), maxZoom: 17)
                    : null,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                onTap: widget.onTap == null
                    ? null
                    : (_, point) => widget.onTap!((latitude: point.latitude, longitude: point.longitude)),
              ),
              children: [
                if (online)
                  TileLayer(
                    urlTemplate: AppMap._tileUrl,
                    userAgentPackageName: AppMap._userAgentPackage,
                    errorTileCallback: (_, _, _) => _onTileError(),
                  ),
                if (widget.route.length >= 2)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [for (final point in widget.route) _latLng(point)],
                        color: AppColors.primary,
                        strokeWidth: 4,
                        pattern: StrokePattern.dashed(segments: const [12, 8]),
                      ),
                    ],
                  ),
                MarkerLayer(
                  markers: [
                    for (final marker in widget.markers)
                      Marker(
                        point: _latLng(marker.point),
                        width: 40,
                        height: 40,
                        child: Tooltip(
                          message: marker.label,
                          child: CircleAvatar(
                            backgroundColor: marker.color,
                            child: Icon(marker.icon, size: 22, color: AppColors.textLight),
                          ),
                        ),
                      ),
                  ],
                ),
                if (online) const SimpleAttributionWidget(source: Text('OpenStreetMap contributors')),
              ],
            ),
            if (!online || _tilesFailed)
              Positioned(
                top: 8,
                left: 8,
                right: 8,
                // El aviso deja pasar los toques al mapa.
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Sin conexión: el mapa se muestra sin calles.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Marcadores de siempre, con los mismos colores e íconos en toda la app.
class MapMarkers {
  static AppMapMarker business(GeoPoint point, String name) =>
      AppMapMarker(point: point, icon: Icons.storefront, color: AppColors.primary, label: name);

  static AppMapMarker customer(GeoPoint point, [String label = 'Punto de entrega']) =>
      AppMapMarker(point: point, icon: Icons.home, color: AppColors.statusPreparing, label: label);

  static AppMapMarker courier(GeoPoint point, String name) =>
      AppMapMarker(point: point, icon: Icons.delivery_dining, color: AppColors.secondaryButton, label: name);
}
