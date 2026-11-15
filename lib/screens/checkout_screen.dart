// lib/screens/checkout_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/payment_validators.dart';
import '../data/mock_data.dart';
import '../models/cart.dart';
import '../models/geo_point.dart';
import '../models/order.dart';
import '../models/user.dart';
import '../services/biometric_service.dart';
import '../services/location_service.dart';
import '../widgets/app_map.dart';
import '../widgets/cart_scope.dart';
import '../widgets/partner_scope.dart';
import '../widgets/responsive_center.dart';
import '../widgets/role_guard.dart';
import '../widgets/selectable_option_tile.dart';
import '../widgets/session_scope.dart';
import 'payment_processing_screen.dart';
import 'yape_payment_screen.dart';

/// Checkout: dirección de entrega, resumen del pedido y método de pago.
/// Solo se llega aquí con sesión iniciada (ver CartScreen).
///
/// Los datos de tarjeta solo se validan en esta pantalla: no se guardan en
/// el pedido, no se envían a ningún lado y no se imprimen.
/// Pago del pedido. Solo para clientes (negocio, repartidor y admin no compran).
class CheckoutScreen extends StatelessWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const RoleGuard(allowed: {UserRole.cliente}, child: _CheckoutView());
  }
}

class _CheckoutView extends StatefulWidget {
  const _CheckoutView();

  @override
  State<_CheckoutView> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<_CheckoutView> {
  // En pantallas de al menos este ancho, el resumen va en una columna aparte.
  static const double _wideBreakpoint = 900;
  // Billetes sugeridos para "¿Con cuánto pagas?".
  static const List<int> _bills = [10, 20, 50, 100, 200];

  final _formKey = GlobalKey<FormState>();
  final _addressController = TextEditingController(text: MockData.sampleAddress);
  final _referenceController = TextEditingController(text: MockData.sampleReference);
  final _phoneController = TextEditingController();
  final _cashController = TextEditingController();
  final _cardNumberController = TextEditingController();
  final _cardExpiryController = TextEditingController();
  final _cardCvvController = TextEditingController();
  final _cardHolderController = TextEditingController();

  PaymentMethod _method = PaymentMethod.efectivo;

  // Repartidores disponibles y lugares libres (null mientras se consulta).
  DeliveryCapacity? _capacity;

  @override
  void initState() {
    super.initState();
    _loadCapacity();
  }

  /// Revisa si hay repartidores para llevar el pedido. Devuelve el motivo si
  /// no se puede pagar ahora, o null.
  Future<String?> _loadCapacity() async {
    final capacity = await SessionScope.read(context).deliveryCapacity();
    if (mounted) setState(() => _capacity = capacity);
    return capacity.blockReason;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Celular precargado con el del usuario con sesión.
    if (_phoneController.text.isEmpty) {
      _phoneController.text = SessionScope.read(context).currentUser?.phone ?? '';
    }
  }

  @override
  void dispose() {
    _clearCardFields();
    for (final controller in [
      _addressController,
      _referenceController,
      _phoneController,
      _cashController,
      _cardNumberController,
      _cardExpiryController,
      _cardCvvController,
      _cardHolderController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  // Mientras se guarda el pedido, el botón de pagar queda deshabilitado.
  bool _placing = false;

  // Punto de entrega en el mapa; empieza en el de ejemplo (ficticio).
  GeoPoint _deliveryPoint = MockData.sampleDeliveryLocation;

  // Punto donde centrar el mapa (cambia solo con "Usar mi ubicación actual").
  GeoPoint? _mapFocus;

  // Mientras se busca la ubicación del GPS.
  bool _locating = false;

  /// "Usar mi ubicación actual": pide el permiso (si falta) y mueve el
  /// marcador a la posición del GPS. Si no se puede, el punto queda igual y
  /// se puede seguir tocando el mapa.
  Future<void> _useMyLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    final messenger = ScaffoldMessenger.of(context);
    final access = await LocationService.ensurePermission(context, purpose: 'marcar dónde entregar tu pedido');
    final point = access == LocationAccess.granted ? await LocationService.currentPosition() : null;
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (point != null) _deliveryPoint = _mapFocus = point;
    });
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(point != null
          ? 'Listo: marcamos tu ubicación actual. Puedes ajustarla tocando el mapa.'
          : access == LocationAccess.granted
              ? 'No pudimos obtener tu ubicación. Marca el punto tocando el mapa.'
              : '${LocationService.message(access) ?? 'No se pudo usar la ubicación.'} Marca el punto tocando el mapa.'),
    ));
  }

  void _clearCardFields() {
    _cardNumberController.clear();
    _cardExpiryController.clear();
    _cardCvvController.clear();
    _cardHolderController.clear();
  }

  Future<void> _confirmAndPay() async {
    if (_placing) return;
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Revisa los datos marcados en rojo.')),
      );
      return;
    }

    final cart = CartScope.read(context);
    final session = SessionScope.read(context);

    // Un negocio pudo ser suspendido mientras se llenaba el checkout.
    final partners = PartnerScope.read(context);
    if (!cart.items.every((item) => partners.isBusinessAvailable(item.business.id))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Un negocio de tu pedido ya no está disponible. Revisa tu carrito.')),
      );
      return;
    }

    // Antes de cobrar: que haya un repartidor para llevarlo (pudo cambiar
    // mientras se llenaba el formulario).
    final blocked = await _loadCapacity();
    if (!mounted) return;
    if (blocked != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(blocked)));
      return;
    }

    // Antes de registrar el pago: huella, rostro o PIN del celular (solo si
    // tiene biometría registrada; si no, el pago sigue como siempre).
    setState(() => _placing = true);
    final auth = await BiometricService.confirmPayment(cart.total);
    if (!mounted) return;
    setState(() => _placing = false);
    if (!auth.canPay) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(auth.message!)));
      return;
    }

    if (_method == PaymentMethod.yapePlin) {
      final paid = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => YapePaymentScreen(amount: cart.total)),
      );
      if (paid != true || !mounted) return;
    }

    // Pedido, detalle y pago se guardan juntos. Si la base rechaza algo, se
    // muestra el motivo y el carrito queda igual. Nunca se envían datos de tarjeta.
    setState(() => _placing = true);
    final result = await session.placeOrder(
      cart: cart,
      address: _addressController.text,
      reference: _referenceController.text,
      method: _method,
      cashGiven: _method == PaymentMethod.efectivo ? PaymentValidators.parseAmount(_cashController.text) : null,
      deliveryLocation: _deliveryPoint,
    );
    if (!mounted) return;
    setState(() => _placing = false);
    final order = result.order;
    if (order == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo confirmar el pedido: ${result.error}')),
      );
      return;
    }

    _clearCardFields();
    // Se reemplaza todo hasta el inicio: "atrás" ya no vuelve a pagar.
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => PaymentProcessingScreen(order: order)),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = CartScope.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Pago')),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: ResponsiveCenter(
            maxWidth: 1100,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final address = _AddressSection(
                  addressController: _addressController,
                  referenceController: _referenceController,
                  phoneController: _phoneController,
                  deliveryPoint: _deliveryPoint,
                  businessPoint: cart.business?.location ?? GeoPoints.quillabamba,
                  businessName: cart.business?.name ?? 'Negocio',
                  onDeliveryPointChanged: (point) => setState(() => _deliveryPoint = point),
                  mapFocus: _mapFocus,
                  // Solo donde hay GPS (Android/iOS); en escritorio se toca el mapa.
                  onUseMyLocation: LocationService.backend.isSupportedPlatform ? _useMyLocation : null,
                  locating: _locating,
                );
                final payment = _buildPaymentSection(cart);
                final summary = _OrderSummary(cart: cart);
                final blocked = _capacity?.blockReason != null;
                final confirm = Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_capacity != null) _CapacityNotice(capacity: _capacity!, onRetry: _loadCapacity),
                      ElevatedButton.icon(
                        onPressed: cart.isEmpty || _placing || blocked ? null : _confirmAndPay,
                        style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                        icon: const Icon(Icons.lock_outline),
                        label: Text('Confirmar y pagar · S/ ${cart.total.toStringAsFixed(2)}'),
                      ),
                    ],
                  ),
                );

                if (constraints.maxWidth >= _wideBreakpoint) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: Column(children: [address, payment])),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [summary, confirm],
                        ),
                      ),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [address, summary, payment, confirm],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentSection(Cart cart) {
    final theme = Theme.of(context);

    return _Section(
      title: 'Método de pago',
      icon: Icons.payments_outlined,
      children: [
        SelectableOptionTile(
          icon: Icons.payments_outlined,
          title: PaymentMethod.efectivo.label,
          subtitle: 'Pagas al repartidor al recibir',
          selected: _method == PaymentMethod.efectivo,
          onTap: () => setState(() => _method = PaymentMethod.efectivo),
        ),
        SelectableOptionTile(
          icon: Icons.qr_code_2,
          title: PaymentMethod.yapePlin.label,
          subtitle: 'Pago simulado con número ficticio',
          selected: _method == PaymentMethod.yapePlin,
          onTap: () => setState(() => _method = PaymentMethod.yapePlin),
        ),
        SelectableOptionTile(
          icon: Icons.credit_card,
          title: PaymentMethod.tarjeta.label,
          subtitle: 'Formulario de demostración',
          selected: _method == PaymentMethod.tarjeta,
          onTap: () => setState(() => _method = PaymentMethod.tarjeta),
        ),
        const SizedBox(height: 12),
        switch (_method) {
          PaymentMethod.efectivo => _buildCashFields(cart),
          PaymentMethod.yapePlin => Text(
              'Al confirmar verás el número para pagar el monto exacto '
              '(S/ ${cart.total.toStringAsFixed(2)}).',
              style: theme.textTheme.bodyMedium,
            ),
          PaymentMethod.tarjeta => _buildCardFields(),
        },
      ],
    );
  }

  Widget _buildCashFields(Cart cart) {
    final theme = Theme.of(context);
    final paid = PaymentValidators.parseAmount(_cashController.text);
    final isValid = PaymentValidators.validateCashAmount(_cashController.text, cart.total) == null;
    final suggestions = [
      cart.total,
      ..._bills.map((bill) => bill.toDouble()).where((bill) => bill > cart.total).take(3),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _cashController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          decoration: const InputDecoration(
            labelText: '¿Con cuánto pagas?',
            prefixText: 'S/ ',
            prefixIcon: Icon(Icons.payments_outlined),
          ),
          onChanged: (_) => setState(() {}),
          validator: (value) => PaymentValidators.validateCashAmount(value, cart.total),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final amount in suggestions)
              ActionChip(
                label: Text(amount == cart.total ? 'Monto exacto' : 'S/ ${amount.toStringAsFixed(0)}'),
                onPressed: () => setState(() => _cashController.text = amount.toStringAsFixed(2)),
              ),
          ],
        ),
        if (isValid && paid != null) ...[
          const SizedBox(height: 12),
          Text(
            'Tu vuelto: S/ ${PaymentValidators.changeFor(paid, cart.total).toStringAsFixed(2)}',
            style: theme.textTheme.titleMedium?.copyWith(color: AppColors.primary, fontWeight: FontWeight.bold),
          ),
        ],
      ],
    );
  }

  Widget _buildCardFields() {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                  'Pago simulado: no se guardan ni se envían los datos de tu tarjeta.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _cardNumberController,
          keyboardType: TextInputType.number,
          inputFormatters: [_CardNumberFormatter()],
          decoration: const InputDecoration(
            labelText: 'Número de tarjeta',
            hintText: '0000 0000 0000 0000',
            prefixIcon: Icon(Icons.credit_card),
          ),
          validator: PaymentValidators.validateCardNumber,
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _cardExpiryController,
                keyboardType: TextInputType.number,
                inputFormatters: [_ExpiryFormatter()],
                decoration: const InputDecoration(labelText: 'Vence', hintText: 'MM/AA'),
                validator: (value) => PaymentValidators.validateExpiry(value),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _cardCvvController,
                keyboardType: TextInputType.number,
                obscureText: true,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(labelText: 'CVV'),
                validator: PaymentValidators.validateCvv,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _cardHolderController,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Titular de la tarjeta',
            prefixIcon: Icon(Icons.person_outline),
          ),
          validator: PaymentValidators.validateCardHolder,
        ),
      ],
    );
  }
}

/// Tarjeta con título para cada sección del checkout.
class _Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _Section({required this.title, required this.icon, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _AddressSection extends StatelessWidget {
  final TextEditingController addressController;
  final TextEditingController referenceController;
  final TextEditingController phoneController;

  /// Punto de entrega en el mapa y dónde está el negocio.
  final GeoPoint deliveryPoint;
  final GeoPoint businessPoint;
  final String businessName;
  final ValueChanged<GeoPoint> onDeliveryPointChanged;
  final GeoPoint? mapFocus;

  /// null: la plataforma no tiene GPS y no se muestra el botón.
  final VoidCallback? onUseMyLocation;
  final bool locating;

  const _AddressSection({
    required this.addressController,
    required this.referenceController,
    required this.phoneController,
    required this.deliveryPoint,
    required this.businessPoint,
    required this.businessName,
    required this.onDeliveryPointChanged,
    this.mapFocus,
    this.onUseMyLocation,
    this.locating = false,
  });

  @override
  Widget build(BuildContext context) {
    return _Section(
      title: 'Dirección de entrega',
      icon: Icons.place_outlined,
      children: [
        TextFormField(
          controller: addressController,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Dirección',
            prefixIcon: Icon(Icons.home_outlined),
          ),
          validator: PaymentValidators.validateAddress,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: referenceController,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Referencia',
            prefixIcon: Icon(Icons.signpost_outlined),
          ),
          validator: PaymentValidators.validateReference,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: phoneController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Celular de contacto',
            hintText: '9XX XXX XXX',
            prefixIcon: Icon(Icons.phone_android),
          ),
          validator: PaymentValidators.validatePhone,
        ),
        const SizedBox(height: 16),
        Text('Toca el mapa para marcar dónde entregar.', style: Theme.of(context).textTheme.bodySmall),
        if (onUseMyLocation != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: locating ? null : onUseMyLocation,
            icon: locating
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.my_location),
            label: Text(locating ? 'Buscando tu ubicación…' : 'Usar mi ubicación actual'),
          ),
        ],
        const SizedBox(height: 8),
        AppMap(
          markers: [
            MapMarkers.business(businessPoint, businessName),
            MapMarkers.customer(deliveryPoint),
          ],
          onTap: onDeliveryPointChanged,
          focus: mapFocus,
        ),
      ],
    );
  }
}

class _OrderSummary extends StatelessWidget {
  final Cart cart;

  const _OrderSummary({required this.cart});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return _Section(
      title: 'Resumen del pedido',
      icon: Icons.receipt_long_outlined,
      children: [
        for (final item in cart.items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text('${item.quantity} x ${item.product.name}', style: theme.textTheme.bodyMedium),
                ),
                Text('S/ ${item.subtotal.toStringAsFixed(2)}', style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        const Divider(height: 20),
        _AmountRow(label: 'Subtotal', value: cart.subtotal),
        _AmountRow(label: 'Envío', value: cart.deliveryFee),
        _AmountRow(
          label: 'Total',
          value: cart.total,
          style: theme.textTheme.titleLarge?.copyWith(color: AppColors.secondaryText),
        ),
        if (cart.estimatedDeliveryTime.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.schedule, size: 18, color: AppColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Llega en aprox. ${cart.estimatedDeliveryTime}',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _AmountRow extends StatelessWidget {
  final String label;
  final double value;
  final TextStyle? style;

  const _AmountRow({required this.label, required this.value, this.style});

  @override
  Widget build(BuildContext context) {
    final textStyle = style ?? Theme.of(context).textTheme.bodyLarge;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(label, style: textStyle)),
          Text('S/ ${value.toStringAsFixed(2)}', style: textStyle),
        ],
      ),
    );
  }
}

/// Agrupa el número de tarjeta de 4 en 4 (máximo 19 dígitos).
class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = PaymentValidators.digitsOnly(newValue.text);
    if (digits.length > 19) digits = digits.substring(0, 19);
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && i % 4 == 0) buffer.write(' ');
      buffer.write(digits[i]);
    }
    final text = buffer.toString();
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Escribe el vencimiento como MM/AA agregando la barra automáticamente.
class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = PaymentValidators.digitsOnly(newValue.text);
    if (digits.length > 4) digits = digits.substring(0, 4);
    final text = digits.length > 2 ? '${digits.substring(0, 2)}/${digits.substring(2)}' : digits;
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Aviso sobre los repartidores antes de pagar: no hay lugar (no se puede
/// pagar) o hay alta demanda (se puede, pero puede demorar).
class _CapacityNotice extends StatelessWidget {
  final DeliveryCapacity capacity;
  final Future<void> Function() onRetry;

  const _CapacityNotice({required this.capacity, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blockReason = capacity.blockReason;
    if (blockReason == null && !capacity.highDemand) return const SizedBox.shrink();

    final blocked = blockReason != null;
    final color = blocked ? theme.colorScheme.error : AppColors.secondaryText;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: blocked ? theme.colorScheme.errorContainer : AppColors.secondary.withValues(alpha: 0.12),
      child: ListTile(
        leading: Icon(blocked ? Icons.delivery_dining_outlined : Icons.schedule, color: color),
        title: Text(
          blocked ? blockReason : 'Alta demanda: tu pedido puede demorar un poco más.',
          style: theme.textTheme.bodyMedium?.copyWith(color: blocked ? theme.colorScheme.onErrorContainer : null),
        ),
        subtitle: blocked
            ? const Text('No se te cobrará nada. Tu carrito se queda guardado.')
            : const Text('Si todos los repartidores están ocupados, tu pedido espera al primero que se libere.'),
        trailing: blocked
            ? TextButton(onPressed: onRetry, child: const Text('Volver a revisar'))
            : null,
      ),
    );
  }
}
