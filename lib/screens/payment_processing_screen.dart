// lib/screens/payment_processing_screen.dart

import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/order.dart';
import '../widgets/cart_scope.dart';
import '../widgets/session_scope.dart';
import 'order_success_screen.dart';

/// "Procesando pago..." con un retardo simulado. Luego registra el pedido
/// en "Mis Pedidos", vacía el carrito y pasa a la pantalla de éxito.
/// No se puede volver atrás mientras procesa.
class PaymentProcessingScreen extends StatefulWidget {
  /// Duración simulada del pago.
  static const Duration processingTime = Duration(seconds: 2);

  final Order order;

  const PaymentProcessingScreen({super.key, required this.order});

  @override
  State<PaymentProcessingScreen> createState() => _PaymentProcessingScreenState();
}

class _PaymentProcessingScreenState extends State<PaymentProcessingScreen> {
  @override
  void initState() {
    super.initState();
    _process();
  }

  Future<void> _process() async {
    await Future<void>.delayed(PaymentProcessingScreen.processingTime);
    if (!mounted) return;

    SessionScope.read(context).addOrder(widget.order);
    CartScope.read(context).clear();

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => OrderSuccessScreen(order: widget.order)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 56,
                  height: 56,
                  child: CircularProgressIndicator(color: AppColors.primary, strokeWidth: 5),
                ),
                const SizedBox(height: 20),
                Text('Procesando pago...', style: textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Pago simulado: no se realiza ningún cobro.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
