// lib/widgets/responsive_center.dart

import 'package:flutter/material.dart';

/// Centra el contenido y limita su ancho máximo.
/// En celular ocupa toda la pantalla; en escritorio no se estira de más.
class ResponsiveCenter extends StatelessWidget {
  final double maxWidth;
  final Widget child;

  const ResponsiveCenter({super.key, this.maxWidth = 900, required this.child});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
