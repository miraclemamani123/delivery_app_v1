// lib/widgets/delivery_evidence_view.dart

import 'dart:io';

import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/order.dart';
import 'app_map.dart';

/// Evidencia de entrega de un pedido: la foto que tomó el repartidor, la
/// fecha y hora, y en el mapa dónde lo entregó (si tenía GPS).
class DeliveryEvidenceView extends StatelessWidget {
  final Order order;

  const DeliveryEvidenceView({super.key, required this.order});

  /// Abre la evidencia en una hoja desde abajo.
  static Future<void> show(BuildContext context, Order order) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, controller) => SingleChildScrollView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: DeliveryEvidenceView(order: order),
      ),
    ),
  );

  /// "15/11/2026 a las 14:32".
  static String formatTakenAt(DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(at.day)}/${two(at.month)}/${at.year} a las ${two(at.hour)}:${two(at.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final evidence = order.deliveryEvidence;
    if (evidence == null) return const Text('Este pedido no tiene evidencia de entrega.');
    final photo = evidence.photoPath;
    final location = evidence.location;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Evidencia de entrega · ${order.id}',
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        _Line(icon: Icons.schedule, text: 'Entregado el ${formatTakenAt(evidence.takenAt)}'),
        if (order.courierName != null) _Line(icon: Icons.delivery_dining, text: 'Por ${order.courierName}'),
        const SizedBox(height: 12),
        if (photo == null)
          const _Line(icon: Icons.no_photography_outlined, text: 'El repartidor entregó sin foto.')
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(photo),
              fit: BoxFit.cover,
              width: double.infinity,
              semanticLabel: 'Foto de la entrega del pedido ${order.id}',
              errorBuilder: (_, _, _) => Container(
                height: 120,
                alignment: Alignment.center,
                color: theme.colorScheme.surfaceContainerHighest,
                child: const _Line(icon: Icons.broken_image_outlined, text: 'No se encontró la foto en este equipo.'),
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (location == null)
          const _Line(icon: Icons.location_off_outlined, text: 'Sin ubicación: el repartidor no tenía GPS activo.')
        else ...[
          const _Line(icon: Icons.place_outlined, text: 'Dónde se entregó (GPS del repartidor):'),
          const SizedBox(height: 6),
          AppMap(
            height: 200,
            markers: [
              if (order.deliveryLocation != null) MapMarkers.customer(order.deliveryLocation!, 'Tu dirección'),
              MapMarkers.courier(location, 'Lugar de la entrega'),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Line({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
