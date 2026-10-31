// lib/widgets/info_banners.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/business.dart';

/// Banners informativos del Inicio. Solo dicen cosas verdaderas, calculadas
/// de los negocios aprobados (no hay ofertas ni descuentos inventados).
class InfoBanners extends StatelessWidget {
  final List<Business> businesses;

  const InfoBanners({super.key, required this.businesses});

  @override
  Widget build(BuildContext context) {
    if (businesses.isEmpty) return const SizedBox.shrink();
    final cheapestFee = businesses.map((b) => b.deliveryFee).reduce((a, b) => a < b ? a : b);
    final fastest = businesses.map((b) => b.minDeliveryMinutes).reduce((a, b) => a < b ? a : b);

    final banners = [
      (
        icon: Icons.delivery_dining,
        title: cheapestFee == 0 ? 'Envío gratis' : 'Envío desde S/ ${cheapestFee.toStringAsFixed(2)}',
        text: 'Repartimos en todo Quillabamba',
        color: AppColors.primary,
      ),
      (
        icon: Icons.timer_outlined,
        title: 'Llega desde $fastest min',
        text: 'Sigue a tu repartidor en el mapa',
        color: AppColors.secondaryText,
      ),
      (
        icon: Icons.payments_outlined,
        title: 'Paga como prefieras',
        text: 'Efectivo, Yape / Plin o tarjeta',
        color: AppColors.primary,
      ),
    ];

    final theme = Theme.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (final banner in banners)
            Container(
              width: 250,
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: banner.color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: banner.color.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: banner.color,
                    child: Icon(banner.icon, color: AppColors.textLight),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          banner.title,
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold, color: banner.color),
                        ),
                        Text(banner.text, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
