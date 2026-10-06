// lib/widgets/cart_icon_button.dart

import 'package:flutter/material.dart';
import '../screens/cart_screen.dart';
import 'cart_scope.dart';

/// Ícono del carrito con un contador de unidades. Abre el carrito.
class CartIconButton extends StatelessWidget {
  const CartIconButton({super.key});

  @override
  Widget build(BuildContext context) {
    final count = CartScope.of(context).totalQuantity;

    return IconButton(
      tooltip: 'Carrito',
      onPressed: () {
        // Cierra el aviso "Agregado al carrito" para que no tape el botón de confirmar.
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CartScreen()),
        );
      },
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        child: const Icon(Icons.shopping_cart_outlined),
      ),
    );
  }
}
