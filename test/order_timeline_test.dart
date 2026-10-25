// test/order_timeline_test.dart
//
// Línea de tiempo del pedido con las horas del historial de estados.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app_delivey/core/theme/app_theme.dart';
import 'package:app_delivey/main.dart';
import 'package:app_delivey/models/order.dart';
import 'package:app_delivey/screens/orders_screen.dart';
import 'package:app_delivey/widgets/order_timeline.dart';

import 'helpers/test_database.dart';

void main() {
  Order order(OrderStatus status, List<(OrderStatus, String)> changes) => Order(
        id: 'QX-2000',
        businessName: 'Negocio',
        date: '03/10/2026',
        items: const [],
        total: 10,
        status: status,
        history: [for (final (s, at) in changes) (status: s, changedAt: at)],
      );

  Future<void> show(WidgetTester tester, Order order) => tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: SizedBox(width: 340, child: OrderTimeline(order: order))),
      ));

  testWidgets('muestra la hora de cada paso alcanzado', (tester) async {
    await show(tester, order(OrderStatus.enCamino, [
      (OrderStatus.enPreparacion, '2026-10-03 12:00:00'),
      (OrderStatus.listo, '2026-10-03 12:15:00'),
      (OrderStatus.enCamino, '2026-10-03 12:25:00'),
    ]));
    for (final text in ['Preparando', 'Listo', 'En camino', 'Entregado', '12:00', '12:15', '12:25', '—']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
  });

  testWidgets('si pasa a otro día, muestra también la fecha', (tester) async {
    await show(tester, order(OrderStatus.listo, [
      (OrderStatus.enPreparacion, '2026-10-03 23:50:00'),
      (OrderStatus.listo, '2026-10-04 00:10:00'),
    ]));
    expect(find.text('04/10 00:10'), findsOneWidget);
  });

  testWidgets('un cancelado muestra en qué paso se canceló', (tester) async {
    await show(tester, order(OrderStatus.cancelado, [
      (OrderStatus.enPreparacion, '2026-10-03 12:00:00'),
      (OrderStatus.listo, '2026-10-03 12:05:00'),
      (OrderStatus.cancelado, '2026-10-03 12:10:00'),
    ]));
    expect(find.text('Cancelado'), findsOneWidget);
    expect(find.text('12:10'), findsOneWidget);
    expect(find.text('Entregado'), findsNothing);
    expect(find.text('En camino'), findsNothing);
  });

  testWidgets('Mis Pedidos muestra la línea de tiempo de los pedidos de ejemplo', (tester) async {
    tester.view.physicalSize = const Size(500, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final state = await openTestAppState();
    await state.session.login('demo@quillaexpress.test', 'demo123');
    await tester.pumpWidget(QuillaExpressApp(state: state));
    Navigator.of(tester.element(find.byType(Scaffold).first))
        .push(MaterialPageRoute(builder: (_) => const OrdersScreen()));
    await tester.pumpAndSettle();

    expect(find.byType(OrderTimeline), findsNWidgets(3));
    expect(find.text('12:45'), findsOneWidget); // QX-1038 entregado a las 12:45
  });
}
