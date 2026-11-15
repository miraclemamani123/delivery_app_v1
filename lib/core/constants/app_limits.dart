// lib/core/constants/app_limits.dart

/// Límites de pedido (regla del docente): el repartidor no puede llevar
/// cantidades grandes.
class AppLimits {
  /// Máximo de unidades de un mismo producto si el producto no define el suyo.
  static const int defaultMaxPerProduct = 5;

  /// Tope total de unidades en un pedido completo.
  static const int maxPerOrder = 10;

  /// Pedidos que un repartidor lleva a la vez (listos para recoger o en
  /// camino). También está en el trigger trg_orders_courier_assign.
  static const int maxActiveOrdersPerCourier = 2;

  /// Al pagar, si quedan esta cantidad de lugares o menos para repartir, se
  /// avisa "Alta demanda".
  static const int highDemandSlots = 2;

  /// Minutos que un pedido listo puede esperar repartidor antes de que el
  /// negocio lo vea en rojo y el cliente pueda cancelarlo con reembolso.
  static const int maxQueueWaitMinutes = 15;

  /// Batería (en %) por debajo de la cual se avisa al repartidor al ponerse
  /// "Disponible". Solo es un aviso: no le impide trabajar.
  static const int lowBatteryPercent = 20;

  /// Minutos que se considera "reciente" la última posición real (GPS) del
  /// repartidor. Si es más antigua (por ejemplo, cerró el panel), el cliente
  /// ve la posición estimada.
  static const int realPositionMaxAgeMinutes = 2;
}
