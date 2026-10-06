// lib/core/constants/app_limits.dart

/// Límites de pedido (regla del docente): el repartidor no puede llevar
/// cantidades grandes.
class AppLimits {
  /// Máximo de unidades de un mismo producto si el producto no define el suyo.
  static const int defaultMaxPerProduct = 5;

  /// Tope total de unidades en un pedido completo.
  static const int maxPerOrder = 10;
}
