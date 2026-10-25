// lib/core/theme/app_theme.dart

import 'package:flutter/material.dart';
import '../../models/order.dart';
import '../../models/partner_application.dart';

class AppColors {
  static const Color primary = Color(0xFF2E7D32); // Verde Selva
  static const Color secondary = Color(0xFFEF6C00); // Naranja Tropical
  // #EF6C00 no llega al contraste AA como texto (3.1:1 sobre blanco).
  // Para texto naranja (precios, títulos) y botones con texto blanco se usan tonos más oscuros.
  static const Color secondaryText = Color(0xFFB34D00); // 5.3:1 sobre blanco
  static const Color secondaryButton = Color(0xFFC25400); // 4.6:1 con texto blanco
  static const Color background = Color(0xFFFAFAF7);
  static const Color surface = Colors.white;
  static const Color textDark = Color(0xFF212121);
  static const Color textLight = Colors.white;

  // Estados (todos ≥ 4.5:1 sobre blanco y sobre su propio tinte).
  static const Color statusApproved = Color(0xFF1B5E20);
  static const Color statusPending = Color(0xFF8A5300);
  static const Color statusRejected = Color(0xFFB71C1C);
  static const Color statusSuspended = Color(0xFF455A64);
  static const Color statusPreparing = Color(0xFF1565C0);
  static const Color statusReady = Color(0xFF6A1B9A); // 9.4:1 sobre blanco
  static const Color statusOnTheWay = secondaryText;
}

/// Color e ícono con los que se muestra un estado.
class StatusStyle {
  final Color color;
  final IconData icon;

  const StatusStyle(this.color, this.icon);

  /// Fondo suave de los chips de estado.
  Color get background => color.withValues(alpha: 0.10);
}

/// Paleta de estados de solicitudes y pedidos, disponible en el tema.
class AppStatusColors extends ThemeExtension<AppStatusColors> {
  final StatusStyle approved;
  final StatusStyle pending;
  final StatusStyle rejected;
  final StatusStyle suspended;
  final StatusStyle preparing;
  final StatusStyle ready;
  final StatusStyle onTheWay;
  final StatusStyle delivered;
  final StatusStyle cancelled;

  const AppStatusColors({
    required this.approved,
    required this.pending,
    required this.rejected,
    required this.suspended,
    required this.preparing,
    required this.ready,
    required this.onTheWay,
    required this.delivered,
    required this.cancelled,
  });

  static const AppStatusColors light = AppStatusColors(
    approved: StatusStyle(AppColors.statusApproved, Icons.check_circle_outline),
    pending: StatusStyle(AppColors.statusPending, Icons.hourglass_top),
    rejected: StatusStyle(AppColors.statusRejected, Icons.cancel_outlined),
    suspended: StatusStyle(AppColors.statusSuspended, Icons.block),
    preparing: StatusStyle(AppColors.statusPreparing, Icons.restaurant),
    ready: StatusStyle(AppColors.statusReady, Icons.takeout_dining),
    onTheWay: StatusStyle(AppColors.statusOnTheWay, Icons.delivery_dining),
    delivered: StatusStyle(AppColors.statusApproved, Icons.check_circle_outline),
    cancelled: StatusStyle(AppColors.statusRejected, Icons.cancel_outlined),
  );

  static AppStatusColors of(BuildContext context) =>
      Theme.of(context).extension<AppStatusColors>() ?? light;

  StatusStyle forApplication(ApplicationStatus status) => switch (status) {
        ApplicationStatus.pendiente => pending,
        ApplicationStatus.aprobado => approved,
        ApplicationStatus.rechazado => rejected,
        ApplicationStatus.suspendido => suspended,
      };

  StatusStyle forOrder(OrderStatus status) => switch (status) {
        OrderStatus.enPreparacion => preparing,
        OrderStatus.listo => ready,
        OrderStatus.enCamino => onTheWay,
        OrderStatus.entregado => delivered,
        OrderStatus.cancelado => cancelled,
      };

  @override
  AppStatusColors copyWith({
    StatusStyle? approved,
    StatusStyle? pending,
    StatusStyle? rejected,
    StatusStyle? suspended,
    StatusStyle? preparing,
    StatusStyle? ready,
    StatusStyle? onTheWay,
    StatusStyle? delivered,
    StatusStyle? cancelled,
  }) {
    return AppStatusColors(
      approved: approved ?? this.approved,
      pending: pending ?? this.pending,
      rejected: rejected ?? this.rejected,
      suspended: suspended ?? this.suspended,
      preparing: preparing ?? this.preparing,
      ready: ready ?? this.ready,
      onTheWay: onTheWay ?? this.onTheWay,
      delivered: delivered ?? this.delivered,
      cancelled: cancelled ?? this.cancelled,
    );
  }

  // Solo hay un tema claro: no se interpola entre paletas.
  @override
  AppStatusColors lerp(AppStatusColors? other, double t) => this;
}

class AppTheme {
  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      secondary: AppColors.secondary,
      brightness: Brightness.light,
    ).copyWith(
      // Superficies blancas para que diálogos, drawer y menús coincidan con las tarjetas
      // (fromSeed las tiñe de verde).
      surface: AppColors.surface,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.surface,
      surfaceContainer: AppColors.surface,
    );
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: colorScheme.outlineVariant),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.background,
      extensions: const [AppStatusColors.light],
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.textLight,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.secondaryButton,
          foregroundColor: AppColors.textLight,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: cardShape,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        // outline (no outlineVariant) para que el borde del campo llegue a 3:1.
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
      listTileTheme: const ListTileThemeData(iconColor: AppColors.primary),
      dividerTheme: DividerThemeData(color: colorScheme.outlineVariant),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: cardShape,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
      ),
      badgeTheme: const BadgeThemeData(
        backgroundColor: AppColors.secondaryButton,
        textColor: AppColors.textLight,
      ),
      chipTheme: ChipThemeData(
        selectedColor: AppColors.primary.withValues(alpha: 0.15),
        checkmarkColor: AppColors.primary,
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      // Solo pesos y colores: los tamaños siguen siendo los de Material 3.
      textTheme: TextTheme(
        headlineSmall: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textDark),
        titleLarge: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textDark),
        titleMedium: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textDark),
        titleSmall: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textDark),
        bodyLarge: const TextStyle(color: AppColors.textDark),
        bodyMedium: const TextStyle(color: AppColors.textDark),
        bodySmall: TextStyle(color: colorScheme.onSurfaceVariant),
      ),
    );
  }
}
