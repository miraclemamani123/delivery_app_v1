// lib/screens/register_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';
import 'login_screen.dart';

/// Registro simulado: la cuenta vive solo en memoria y se inicia sesión
/// automáticamente. Al terminar se cierra devolviendo `true`.
class RegisterScreen extends StatefulWidget {
  /// true si se abrió desde LoginScreen (entonces "Inicia sesión" solo vuelve atrás).
  final bool openedFromLogin;

  const RegisterScreen({super.key, this.openedFromLogin = false});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscurePassword = true;
  String? _registerError;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Ingresa tu nombre';
    if (name.length < 3) return 'El nombre es muy corto';
    return null;
  }

  // Celular peruano: 9 dígitos y empieza con 9.
  String? _validatePhone(String? value) {
    final phone = (value ?? '').replaceAll(' ', '');
    if (phone.isEmpty) return 'Ingresa tu celular';
    if (!RegExp(r'^9\d{8}$').hasMatch(phone)) {
      return 'Debe tener 9 dígitos y empezar con 9';
    }
    return null;
  }

  String? _validateConfirm(String? value) {
    if (value == null || value.isEmpty) return 'Repite tu contraseña';
    if (value != _passwordController.text) return 'Las contraseñas no coinciden';
    return null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final session = SessionScope.read(context);
    final error = session.register(
      name: _nameController.text,
      email: _emailController.text,
      phone: _phoneController.text.replaceAll(' ', ''),
      password: _passwordController.text,
    );
    if (error != null) {
      setState(() => _registerError = error);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Cuenta creada. ¡Bienvenido(a), ${session.currentUser!.firstName}!')),
    );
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
          maxWidth: 440,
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
                      'Pide de los negocios de Quillabamba desde tu celular.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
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
                      validator: _validatePhone,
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
                          icon: Icon(
                            _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      validator: LoginScreen.validatePassword,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _confirmController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'Confirmar contraseña',
                        prefixIcon: Icon(Icons.lock_reset),
                      ),
                      validator: _validateConfirm,
                    ),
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
                      onPressed: _submit,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text('Crear cuenta'),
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
}
