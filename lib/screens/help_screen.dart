// lib/screens/help_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../data/mock_data.dart';
import '../widgets/responsive_center.dart';

/// Preguntas frecuentes y datos de contacto (de ejemplo).
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Ayuda y Soporte')),
      body: ResponsiveCenter(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                'Preguntas frecuentes',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            for (final faq in MockData.faqs)
              Card(
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  title: Text(faq.question, style: theme.textTheme.titleSmall),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text(faq.answer, style: theme.textTheme.bodyMedium)],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'Contáctanos',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            Card(
              child: Column(
                children: [
                  const ListTile(
                    leading: Icon(Icons.phone_in_talk_outlined, color: AppColors.primary),
                    title: Text('Llámanos o escríbenos por WhatsApp'),
                    subtitle: Text(MockData.supportPhone),
                  ),
                  const ListTile(
                    leading: Icon(Icons.email_outlined, color: AppColors.primary),
                    title: Text('Correo'),
                    subtitle: Text(MockData.supportEmail),
                  ),
                  const ListTile(
                    leading: Icon(Icons.schedule, color: AppColors.primary),
                    title: Text('Horario de atención'),
                    subtitle: Text('Lunes a domingo, de 8:00 a. m. a 10:00 p. m.'),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text(
                      'Datos de contacto de ejemplo.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
