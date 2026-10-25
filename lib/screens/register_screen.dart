// lib/screens/register_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/partner_validators.dart';
import '../core/utils/payment_validators.dart';
import '../data/mock_data.dart';
import '../models/partner_application.dart';
import '../models/user.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/selectable_option_tile.dart';
import '../widgets/session_scope.dart';
import 'login_screen.dart';

/// Registro simulado: la cuenta vive solo en memoria y se inicia sesión
/// automáticamente. Al terminar se cierra devolviendo `true`.
///
/// Se puede registrar un cliente, un negocio o un repartidor. El super admin
/// nunca se crea desde aquí.
class RegisterScreen extends StatefulWidget {
  /// true si se abrió desde LoginScreen (entonces "Inicia sesión" solo vuelve atrás).
  final bool openedFromLogin;

  /// true para ocultar el selector y registrar solo clientes
  /// (por ejemplo, cuando se llega desde el carrito para pagar).
  final bool clientOnly;

  const RegisterScreen({super.key, this.openedFromLogin = false, this.clientOnly = false});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  // Datos de la cuenta
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  // Datos del negocio
  final _businessNameController = TextEditingController();
  final _businessAddressController = TextEditingController();
  final _businessPhoneController = TextEditingController();
  final _businessDescriptionController = TextEditingController();
  final _rucController = TextEditingController();
  String? _businessCategory;
  // Datos del repartidor
  VehicleType _vehicle = VehicleType.moto;
  final _plateController = TextEditingController();

  UserRole _role = UserRole.cliente;
  bool _obscurePassword = true;
  String? _registerError;
  // Mientras se guarda la cuenta el botón queda deshabilitado.
  bool _submitting = false;

  @override
  void dispose() {
    for (final controller in [
      _nameController,
      _phoneController,
      _emailController,
      _passwordController,
      _confirmController,
      _businessNameController,
      _businessAddressController,
      _businessPhoneController,
      _businessDescriptionController,
      _rucController,
      _plateController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Ingresa tu nombre';
    if (name.length < 3) return 'El nombre es muy corto';
    return null;
  }

  String? _validateConfirm(String? value) {
    if (value == null || value.isEmpty) return 'Repite tu contraseña';
    if (value != _passwordController.text) return 'Las contraseñas no coinciden';
    return null;
  }

  Future<void> _submit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;

    final session = SessionScope.read(context);
    final partners = PartnerScope.read(context);
    setState(() {
      _submitting = true;
      _registerError = null;
    });

    // Negocios y repartidores quedan como solicitud pendiente: la cuenta y la
    // solicitud se guardan juntas (si una falla, no se guarda ninguna).
    final error = await session.register(
      name: _nameController.text,
      email: _emailController.text,
      phone: PaymentValidators.digitsOnly(_phoneController.text),
      password: _passwordController.text,
      role: _role,
      business: _role == UserRole.negocio
          ? (
              name: _businessNameController.text,
              category: _businessCategory!,
              address: _businessAddressController.text,
              phone: PaymentValidators.digitsOnly(_businessPhoneController.text),
              description: _businessDescriptionController.text,
              ruc: _rucController.text,
            )
          : null,
      courier: _role == UserRole.repartidor ? (vehicle: _vehicle, plate: _plateController.text) : null,
    );
    if (error == null && _role != UserRole.cliente) await partners.load();
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error != null) {
      setState(() => _registerError = error);
      return;
    }

    final message = _role == UserRole.cliente
        ? 'Cuenta creada. ¡Bienvenido(a), ${session.currentUser!.firstName}!'
        : 'Solicitud enviada. Te avisaremos cuando sea revisada.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Registrarse')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ResponsiveCenter(
          maxWidth: 480,
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.person_add_alt_1, size: 56, color: AppColors.primary),
                    const SizedBox(height: 8),
                    Text('Crea tu cuenta', textAlign: TextAlign.center, style: textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text(
                      'Pide, vende o reparte en Quillabamba.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 20),
                    if (!widget.clientOnly) ...[
                      _buildRoleSelector(),
                      const SizedBox(height: 12),
                    ],
                    ..._buildAccountFields(),
                    if (_role == UserRole.negocio) ..._buildBusinessFields(),
                    if (_role == UserRole.repartidor) ..._buildCourierFields(),
                    if (_registerError != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _registerError!,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.textLight),
                            )
                          : Text(_role == UserRole.cliente ? 'Crear cuenta' : 'Enviar solicitud'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => widget.openedFromLogin
                          ? Navigator.pop(context)
                          : Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(builder: (_) => const LoginScreen()),
                            ),
                      child: const Text('¿Ya tienes cuenta? Inicia sesión'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoleSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SelectableOptionTile(
          icon: Icons.shopping_bag_outlined,
          title: 'Soy cliente',
          subtitle: 'Pide de los negocios de Quillabamba',
          selected: _role == UserRole.cliente,
          onTap: () => setState(() => _role = UserRole.cliente),
        ),
        SelectableOptionTile(
          icon: Icons.storefront,
          title: 'Tengo un negocio',
          subtitle: 'Vende tus productos (requiere aprobación)',
          selected: _role == UserRole.negocio,
          onTap: () => setState(() => _role = UserRole.negocio),
        ),
        SelectableOptionTile(
          icon: Icons.delivery_dining,
          title: 'Quiero ser repartidor',
          subtitle: 'Reparte pedidos (requiere aprobación)',
          selected: _role == UserRole.repartidor,
          onTap: () => setState(() => _role = UserRole.repartidor),
        ),
      ],
    );
  }

  List<Widget> _buildAccountFields() {
    return [
      TextFormField(
        controller: _nameController,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
          labelText: 'Nombre completo',
          prefixIcon: Icon(Icons.person_outline),
        ),
        validator: _validateName,
      ),
      const SizedBox(height: 16),
      TextFormField(
        controller: _phoneController,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
          labelText: 'Celular',
          hintText: '9XX XXX XXX',
          prefixIcon: Icon(Icons.phone_android),
        ),
        validator: PaymentValidators.validatePhone,
      ),
      const SizedBox(height: 16),
      TextFormField(
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
          labelText: 'Correo electrónico',
          prefixIcon: Icon(Icons.email_outlined),
        ),
        validator: LoginScreen.validateEmail,
      ),
      const SizedBox(height: 16),
      TextFormField(
        controller: _passwordController,
        obscureText: _obscurePassword,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(
          labelText: 'Contraseña',
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            tooltip: _obscurePassword ? 'Mostrar' : 'Ocultar',
            icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
          ),
        ),
        validator: LoginScreen.validatePassword,
      ),
      const SizedBox(height: 16),
      TextFormField(
        controller: _confirmController,
        obscureText: _obscurePassword,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
          labelText: 'Confirmar contraseña',
          prefixIcon: Icon(Icons.lock_reset),
        ),
        validator: _validateConfirm,
      ),
    ];
  }

  List<Widget> _buildBusinessFields() {
    return [
      const _SectionTitle(icon: Icons.storefront, text: 'Datos del negocio'),
      TextFormField(
        controller: _businessNameController,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: 'Nombre del negocio'),
        validator: PartnerValidators.validateBusinessName,
      ),
      const SizedBox(height: 16),
      FormField<String>(
        initialValue: _businessCategory,
        validator: PartnerValidators.validateCategory,
        builder: (field) => _ChipGroup<String>(
          label: 'Categoría',
          options: {for (final category in MockData.businessCategories) category: category},
          selected: field.value,
          errorText: field.errorText,
          onSelected: (category) {
            field.didChange(category);
            _businessCategory = category;
          },
        ),
      ),
      const SizedBox(height: 16),
      TextFormField(
        controller: _businessAddressController,
        decoration: const InputDecoration(labelText: 'Dirección del negocio'),
        validator: PaymentValidators.validateAddress,
      ),
      const SizedBox(height: 16),
      TextFormField(
        controller: _businessPhoneController,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'Celular del negocio', hintText: '9XX XXX XXX'),
        validator: PaymentValidators.validatePhone,
      ),
      const SizedBox(height: 16),
      TextFormField(
        controller: _businessDescriptionController,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(labelText: 'Descripción', hintText: '¿Qué vendes?'),
        validator: PartnerValidators.validateDescription,
      ),
      const SizedBox(height: 16),
      TextFormField(
        controller: _rucController,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'RUC (opcional)',
          hintText: '20XXXXXXXXX (dato ficticio para la demo)',
        ),
        validator: PartnerValidators.validateRuc,
      ),
    ];
  }

  List<Widget> _buildCourierFields() {
    return [
      const _SectionTitle(icon: Icons.delivery_dining, text: 'Datos del repartidor'),
      _ChipGroup<VehicleType>(
        label: 'Vehículo',
        options: {for (final vehicle in VehicleType.values) vehicle: vehicle.label},
        selected: _vehicle,
        onSelected: (vehicle) => setState(() => _vehicle = vehicle),
      ),
      if (_vehicle == VehicleType.moto) ...[
        const SizedBox(height: 16),
        TextFormField(
          controller: _plateController,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Placa de la moto',
            hintText: '0000-XX (dato ficticio para la demo)',
          ),
          validator: PartnerValidators.validatePlate,
        ),
      ],
    ];
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String text;

  const _SectionTitle({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

/// Grupo de chips para elegir una opción (categoría o vehículo).
class _ChipGroup<T> extends StatelessWidget {
  final String label;
  final Map<T, String> options;
  final T? selected;
  final String? errorText;
  final ValueChanged<T> onSelected;

  const _ChipGroup({
    required this.label,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in options.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: entry.key == selected,
                onSelected: (_) => onSelected(entry.key),
              ),
          ],
        ),
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(errorText!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
        ],
      ],
    );
  }
}
