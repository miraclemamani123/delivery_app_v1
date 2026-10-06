// lib/widgets/custom_app_bar.dart

import 'package:flutter/material.dart';

/// AppBar principal: "QuillaExpress" a la izquierda y los botones
/// "Iniciar Sesión" / "Registrarse" a la derecha.
///
/// Se adapta al ancho de pantalla:
/// - [compactBreakpoint] o más: botones de tamaño normal.
/// - Menos de [compactBreakpoint]: botones compactos en la misma fila.
/// - Menos de [twoRowsBreakpoint]: los botones bajan a una segunda fila
///   para que el título no se corte.
class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  static const double compactBreakpoint = 600;
  // Medido con Roboto: título + botones compactos + carrito necesitan ~460 px.
  static const double twoRowsBreakpoint = 480;
  static const double _bottomRowHeight = 44;

  final double screenWidth;

  const CustomAppBar({super.key, required this.screenWidth});

  bool get _isCompact => screenWidth < compactBreakpoint;
  bool get _useTwoRows => screenWidth < twoRowsBreakpoint;

  @override
  Widget build(BuildContext context) {
    final authButtons = _AuthButtons(compact: _isCompact);

    return AppBar(
      title: const Text(
        'QuillaExpress',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      actions: [
        if (!_useTwoRows) authButtons,
        const SizedBox(width: 8),
      ],
      bottom: _useTwoRows
          ? PreferredSize(
              preferredSize: const Size.fromHeight(_bottomRowHeight),
              child: Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 8),
                child: Align(alignment: Alignment.centerRight, child: authButtons),
              ),
            )
          : null,
    );
  }

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (_useTwoRows ? _bottomRowHeight : 0));
}

class _AuthButtons extends StatelessWidget {
  final bool compact;

  const _AuthButtons({required this.compact});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // En modo compacto: letra más pequeña y menos padding.
    final textStyle = compact ? theme.textTheme.labelMedium : theme.textTheme.labelLarge;
    final padding = EdgeInsets.symmetric(horizontal: compact ? 8 : 16);
    final visualDensity = compact ? VisualDensity.compact : VisualDensity.standard;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton(
          onPressed: () {
            // TODO: navegar a pantalla de Login
          },
          // El TextButton del tema es verde: sobre el AppBar verde se usa onPrimary.
          style: TextButton.styleFrom(
            foregroundColor: theme.colorScheme.onPrimary,
            textStyle: textStyle,
            padding: padding,
            visualDensity: visualDensity,
          ),
          child: const Text('Iniciar Sesión'),
        ),
        const SizedBox(width: 4),
        ElevatedButton(
          onPressed: () {
            // TODO: navegar a pantalla de Registro
          },
          style: ElevatedButton.styleFrom(
            textStyle: textStyle,
            padding: padding,
            visualDensity: visualDensity,
          ),
          child: const Text('Registrarse'),
        ),
      ],
    );
  }
}
