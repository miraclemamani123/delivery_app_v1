// lib/screens/login_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../widgets/responsive_center.dart';
import '../widgets/session_scope.dart';
import 'register_screen.dart';

/// Inicio de sesión simulado (usuarios en memoria, sin backend).
///
/// Al iniciar sesión se cierra devolviendo `true`, para que quien la abrió
/// sepa que ya hay sesión (por ejemplo, el carrito para ir al pago).
class LoginScreen extends StatefulWidget {
  /// Aviso opcional arriba del formulario (por ejemplo, desde el carrito).
  final String? message;

  const LoginScreen({super.key, this.message});

  // Validaciones compartidas con RegisterScreen.
  static String? validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Ingresa tu correo';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Ingresa un correo válido';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return 'Ingresa tu contraseña';
    if (password.length < 6) return 'Debe tener al menos 6 caracteres';
    return null;
  }

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  String? _loginError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final session = SessionScope.read(context);
    final error = session.login(_emailController.text, _passwordController.text);
    if (error != null) {
      setState(() => _loginError = error);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('¡Hola, ${session.currentUser!.firstName}!')),
    );
    Navigator.pop(context, true);
  }

  Future<void> _openRegister() async {
    final registered = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const RegisterScreen(openedFromLogin: true)),
    );
    // Si se registró, ya tiene sesión: se cierra el login con éxito.
    if (registered == true && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Iniciar Sesión')),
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
                    if (widget.message != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.secondary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.lock_outline, color: AppColors.secondary),
                            const SizedBox(width: 8),
                            Expanded(child: Text(widget.message!, style: textTheme.bodyMedium)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    const Icon(Icons.delivery_dining, size: 56, color: AppColors.primary),
                    const SizedBox(height: 8),
                    Text(
                      'Bienvenido a QuillaExpress',
                      textAlign: TextAlign.center,
                      style: textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Ingresa para pedir de los negocios de Quillabamba.',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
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
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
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
                    if (_loginError != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _loginError!,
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
                      child: const Text('Ingresar'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _openRegister,
                      child: const Text('¿No tienes cuenta? Regístrate'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Cuenta de prueba: demo@quillaexpress.test / demo123',
                      textAlign: TextAlign.center,
                      style: textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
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
