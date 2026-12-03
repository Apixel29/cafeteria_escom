import 'package:flutter/material.dart';

/// Paleta inspirada en el azul del escudo de ESCOM.
/// No pretende ser una especificación oficial de identidad gráfica.
class AppColors {
  AppColors._();

  // Identidad principal: azules ESCOM
  static const Color primary = Color(0xFF076A9B);
  static const Color primaryLight = Color(0xFF3C9AC4);
  static const Color primaryDark = Color(0xFF06466D);

  // Secundario: azul turquesa
  static const Color secondary = Color(0xFF087DA7);
  static const Color secondaryLight = Color(0xFF42B0D0);
  static const Color secondaryDark = Color(0xFF075673);

  // Acento: azul cielo para destacar controles secundarios
  static const Color accent = Color(0xFF2593C6);
  static const Color accentLight = Color(0xFF76C3E4);
  static const Color accentDark = Color(0xFF14628F);

  // Superficies
  static const Color background = Color(0xFFF4F8FB);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFEAF1F7);
  static const Color backgroundDark = Color(0xFF0C1925);
  static const Color surfaceDark = Color(0xFF152536);
  static const Color surfaceVariantDark = Color(0xFF203447);

  // Textos
  static const Color textPrimary = Color(0xFF182B3B);
  static const Color textSecondary = Color(0xFF5F7280);
  static const Color textDisabled = Color(0xFF9AADB9);
  static const Color textOnPrimary = Color(0xFFFFFFFF);

  // Estados: los colores de estado mantienen su semántica
  static const Color statusPending = Color(0xFFF59E0B);
  static const Color statusConfirmed = Color(0xFF3B82F6);
  static const Color statusPreparing = Color(0xFFF97316);
  static const Color statusReady = Color(0xFF22C55E);
  static const Color statusDelivered = Color(0xFF6B7280);
  static const Color statusCancelled = Color(0xFFEF4444);

  // Mensajes y separadores
  static const Color error = Color(0xFFDC2626);
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);
  static const Color info = Color(0xFF2563EB);
  static const Color divider = Color(0xFFDFE8EF);
  static const Color shadow = Color(0x1A000000);
}
