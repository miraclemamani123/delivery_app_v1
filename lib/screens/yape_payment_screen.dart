// lib/screens/yape_payment_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../data/mock_data.dart';
import '../widgets/responsive_center.dart';

/// Pago simulado con Yape / Plin. Muestra un número claramente ficticio.
/// Al tocar "Ya pagué" se cierra devolviendo `true`.
class YapePaymentScreen extends StatelessWidget {
  final double amount;

  const YapePaymentScreen({super.key, required this.amount});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Pagar con Yape / Plin')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ResponsiveCenter(
          maxWidth: 480,
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Monto a pagar', textAlign: TextAlign.center, style: textTheme.bodyLarge),
                  Text(
                    'S/ ${amount.toStringAsFixed(2)}',
                    textAlign: TextAlign.center,
                    style: textTheme.headlineMedium?.copyWith(
                      color: AppColors.secondaryText,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  // QR de relleno: no hay imágenes de internet ni QR real.
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.qr_code_2, size: 160, color: AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Número', textAlign: TextAlign.center, style: textTheme.bodyMedium),
                  Text(
                    MockData.yapeNumber,
                    textAlign: TextAlign.center,
                    style: textTheme.titleLarge,
                  ),
                  Text(MockData.yapeHolder, textAlign: TextAlign.center, style: textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.secondary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, color: AppColors.secondary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Número ficticio de demostración. No envíes dinero real.',
                            style: textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _Step(number: 1, text: 'Abre tu app de Yape o Plin.'),
                  const _Step(number: 2, text: 'Escanea el código o escribe el número.'),
                  const _Step(number: 3, text: 'Paga el monto exacto.'),
                  const _Step(number: 4, text: 'Vuelve aquí y toca "Ya pagué".'),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.pop(context, true),
                    style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                    icon: const Icon(Icons.check),
                    label: const Text('Ya pagué'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final int number;
  final String text;

  const _Step({required this.number, required this.text});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.textLight,
            child: Text('$number', style: textTheme.labelMedium?.copyWith(color: AppColors.textLight)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: textTheme.bodyMedium)),
        ],
      ),
    );
  }
}
