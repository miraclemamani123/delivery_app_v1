// lib/screens/product_form_screen.dart

import 'package:flutter/material.dart';
import '../core/constants/app_limits.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/payment_validators.dart';
import '../data/assistant_context.dart';
import '../models/business_panel.dart';
import '../models/product.dart';
import '../services/gemini_service.dart';
import '../widgets/responsive_center.dart';

/// Formulario para agregar o editar un producto del panel del negocio.
/// Si [product] es null, agrega uno nuevo (sin foto: se muestra un ícono).
class ProductFormScreen extends StatefulWidget {
  final BusinessPanel panel;
  final Product? product;

  const ProductFormScreen({super.key, required this.panel, this.product});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _priceController;
  late int _maxPerOrder;
  String? _saveError;
  bool _saving = false;
  bool _suggesting = false;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _nameController = TextEditingController(text: product?.name ?? '');
    _descriptionController = TextEditingController(text: product?.description ?? '');
    _priceController = TextEditingController(text: product?.price.toStringAsFixed(2) ?? '');
    _maxPerOrder = product?.maxPerOrder ?? AppLimits.defaultMaxPerProduct;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  static String? _validateName(String? value) =>
      (value?.trim() ?? '').isEmpty ? 'Escribe el nombre del producto' : null;

  static String? _validateDescription(String? value) =>
      (value?.trim() ?? '').isEmpty ? 'Escribe una descripción' : null;

  static String? _validatePrice(String? value) {
    final price = PaymentValidators.parseAmount(value);
    if (price == null) return 'Escribe el precio (ej. 12.50)';
    if (price <= 0) return 'El precio debe ser mayor que S/ 0.00';
    return null;
  }

  /// Pide a la IA (expo de Linder) una descripción a partir del nombre y el
  /// precio. El dueño la revisa antes de guardar; "Deshacer" la devuelve.
  Future<void> _suggestDescription() async {
    final messenger = ScaffoldMessenger.of(context);
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('Primero escribe el nombre del producto.')));
      return;
    }
    setState(() => _suggesting = true);
    final previous = _descriptionController.text;
    try {
      final text = await GeminiService.generate(
        systemPrompt: AssistantContext.descriptionSystemPrompt,
        prompt: AssistantContext.descriptionPrompt(
          productName: name,
          price: PaymentValidators.parseAmount(_priceController.text),
          business: widget.panel.business,
        ),
      );
      if (!mounted) return;
      _descriptionController.text = AssistantContext.cleanDescription(text);
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Descripción sugerida por IA. Revísala antes de guardar.'),
          action: SnackBarAction(label: 'Deshacer', onPressed: () => _descriptionController.text = previous),
        ),
      );
    } on GeminiException catch (error) {
      if (mounted) messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _suggesting = false);
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    final ProductDraft draft = (
      name: _nameController.text,
      description: _descriptionController.text,
      price: PaymentValidators.parseAmount(_priceController.text)!,
      maxPerOrder: _maxPerOrder,
    );
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final error = _isEditing
        ? await widget.panel.updateProduct(widget.product!.id, draft)
        : await widget.panel.addProduct(draft);
    if (!mounted) return;
    setState(() => _saving = false);
    if (error != null) {
      setState(() => _saveError = error);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_isEditing ? 'Producto actualizado' : 'Producto agregado')),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(_isEditing ? 'Editar producto' : 'Nuevo producto')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ResponsiveCenter(
          maxWidth: 560,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Nombre del producto'),
                  validator: _validateName,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _descriptionController,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(labelText: 'Descripción'),
                  validator: _validateDescription,
                ),
                // Solo si la app tiene clave de la IA.
                if (GeminiService.isConfigured)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _suggesting || _saving ? null : _suggestDescription,
                      icon: _suggesting
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.auto_awesome),
                      label: const Text('Sugerir descripción con IA'),
                    ),
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _priceController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Precio', prefixText: 'S/ '),
                  validator: _validatePrice,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<int>(
                  initialValue: _maxPerOrder,
                  decoration: const InputDecoration(
                    labelText: 'Máximo por pedido',
                    helperText: 'Regla de reparto: el pedido completo tiene un tope de '
                        '${AppLimits.maxPerOrder} unidades.',
                    helperMaxLines: 2,
                  ),
                  items: [
                    for (var units = 1; units <= AppLimits.maxPerOrder; units++)
                      DropdownMenuItem(value: units, child: Text('$units ${units == 1 ? 'unidad' : 'unidades'}')),
                  ],
                  onChanged: (value) => setState(() => _maxPerOrder = value ?? _maxPerOrder),
                ),
                if (!_isEditing) ...[
                  const SizedBox(height: 12),
                  Text(
                    'El producto se muestra con un ícono hasta que tenga foto.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (_saveError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _saveError!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.textLight),
                        )
                      : Text(_isEditing ? 'Guardar cambios' : 'Agregar producto'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
