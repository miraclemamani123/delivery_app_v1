// lib/widgets/order_timeline.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/order.dart';

/// Línea de tiempo del pedido: Preparando → Listo → En camino → Entregado,
/// con la hora de cada paso (de order_status_history). Si se canceló, el
/// paso siguiente aparece como "Cancelado" en rojo; si está listo pero sin
/// repartidor (en cola), "Buscando repartidor".
class OrderTimeline extends StatelessWidget {
  final Order order;

  const OrderTimeline({super.key, required this.order});

  static const List<(OrderStatus, String)> _steps = [
    (OrderStatus.enPreparacion, 'Preparando'),
    (OrderStatus.listo, 'Listo'),
    (OrderStatus.enCamino, 'En camino'),
    (OrderStatus.entregado, 'Entregado'),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = AppStatusColors.of(context);
    final times = {for (final change in order.history) change.status: change.changedAt};
    final cancelled = order.status == OrderStatus.cancelado;
    // Hasta qué paso llegó (en un cancelado, el último antes de cancelar).
    final reached = _steps.lastIndexWhere((step) => times.containsKey(step.$1));
    final firstDate = order.history.isEmpty ? null : order.history.first.changedAt.substring(0, 10);

    final children = <Widget>[];
    for (var i = 0; i < _steps.length; i++) {
      final (status, label) = _steps[i];
      final isCancelStep = cancelled && i == reached + 1;
      if (cancelled && i > reached + 1) break;

      final style = isCancelStep ? palette.cancelled : palette.forOrder(status);
      final time = isCancelStep ? times[OrderStatus.cancelado] : times[status];
      // Listo sin repartidor: espera en la cola.
      final waiting = status == OrderStatus.listo && order.isWaitingForCourier;
      children.add(Expanded(
        child: _Step(
          label: isCancelStep ? 'Cancelado' : (waiting ? 'Buscando repartidor' : label),
          time: time == null ? null : _format(time, firstDate),
          color: style.color,
          icon: style.icon,
          done: time != null,
        ),
      ));
    }

    return Semantics(
      label: 'Estado del pedido: ${order.status.label}',
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }

  /// '2026-10-03 12:15:00' → '12:15' (o '04/10 09:30' si fue otro día).
  static String _format(String changedAt, String? firstDate) {
    final time = changedAt.substring(11, 16);
    if (firstDate == null || changedAt.startsWith(firstDate)) return time;
    return '${changedAt.substring(8, 10)}/${changedAt.substring(5, 7)} $time';
  }
}

class _Step extends StatelessWidget {
  final String label;
  final String? time;
  final Color color;
  final IconData icon;
  final bool done;

  const _Step({required this.label, required this.time, required this.color, required this.icon, required this.done});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.outline;

    return Column(
      children: [
        CircleAvatar(
          radius: 14,
          backgroundColor: done ? color : theme.colorScheme.surfaceContainerHighest,
          child: Icon(icon, size: 16, color: done ? AppColors.textLight : muted),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          style: theme.textTheme.labelSmall?.copyWith(
            color: done ? color : theme.colorScheme.onSurfaceVariant,
            fontWeight: done ? FontWeight.bold : null,
          ),
        ),
        Text(time ?? '—', style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}
