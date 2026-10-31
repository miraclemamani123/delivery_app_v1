// lib/widgets/category_bar.dart

import 'package:flutter/material.dart';

/// Botones de categoría (de la tabla categories) con su ícono, más "Todas".
/// En el Inicio van en una fila que se desliza; en Categorías, en varias filas.
class CategoryBar extends StatelessWidget {
  static const Map<String, IconData> _icons = {
    'Restaurante': Icons.restaurant,
    'Panadería': Icons.bakery_dining,
    'Frutas y Verduras': Icons.eco,
    'Farmacia': Icons.local_pharmacy,
  };

  /// Ícono de una categoría (las nuevas usan uno genérico).
  static IconData iconFor(String category) => _icons[category] ?? Icons.storefront;

  final List<String> categories;
  final String? selected; // null = todas
  final ValueChanged<String?> onSelected;
  final bool scrollable;

  const CategoryBar({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelected,
    this.scrollable = false,
  });

  @override
  Widget build(BuildContext context) {
    final chips = [
      ChoiceChip(
        label: const Text('Todas'),
        avatar: const Icon(Icons.apps),
        selected: selected == null,
        onSelected: (_) => onSelected(null),
      ),
      for (final category in categories)
        ChoiceChip(
          label: Text(category),
          avatar: Icon(iconFor(category)),
          selected: selected == category,
          onSelected: (_) => onSelected(category),
        ),
    ];

    if (!scrollable) return Wrap(spacing: 8, runSpacing: 8, children: chips);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          for (final chip in chips) ...[chip, const SizedBox(width: 8)],
        ],
      ),
    );
  }
}
