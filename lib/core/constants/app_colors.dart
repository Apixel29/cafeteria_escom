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

  // Superficies (modo claro)
  static const Color background = Color(0xFFF4F8FB);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFEAF1F7);

  // Superficies (modo oscuro: escala de grises neutra con elevación tonal)
  static const Color backgroundDark = Color(0xFF121214);
  static const Color surfaceDark = Color(0xFF1C1D21);
  static const Color surfaceVariantDark = Color(0xFF282A30);
  static const Color surfaceElevatedDark = Color(0xFF32353D);
  static const Color dividerDark = Color(0xFF3A3D45);

  // Acentos adaptados a modo oscuro (contraste WCAG AA sobre gris oscuro)
  static const Color primaryDarkTheme = Color(0xFF4FB3E8);
  static const Color primaryContainerDark = Color(0xFF0B6290);

  // Textos (modo claro)
  static const Color textPrimary = Color(0xFF182B3B);
  static const Color textSecondary = Color(0xFF5F7280);
  static const Color textDisabled = Color(0xFF9AADB9);
  static const Color textOnPrimary = Color(0xFFFFFFFF);

  // Textos (modo oscuro)
  static const Color textPrimaryDark = Color(0xFFF2F4F7);
  static const Color textSecondaryDark = Color(0xFFA9B1BC);
  static const Color textDisabledDark = Color(0xFF6F7782);

  // Estados: los colores de estado mantienen su semántica
  static const Color statusPending = Color(0xFFF59E0B);
  static const Color statusConfirmed = Color(0xFF3B82F6);
  static const Color statusPreparing = Color(0xFFF97316);
  static const Color statusReady = Color(0xFF22C55E);
  static const Color statusDelivered = Color(0xFF6B7280);
  static const Color statusCancelled = Color(0xFFEF4444);

  // Mensajes y separadores (modo claro)
  static const Color error = Color(0xFFDC2626);
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);
  static const Color info = Color(0xFF2563EB);
  static const Color divider = Color(0xFFDFE8EF);
  static const Color shadow = Color(0x1A000000);

  // Mensajes semánticos (modo oscuro)
  static const Color errorDark = Color(0xFFF87171);
  static const Color successDark = Color(0xFF4ADE80);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color infoDark = Color(0xFF60A5FA);

  // Helpers dinámicos según brillo del tema actual
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color primaryOf(BuildContext context) =>
      isDark(context) ? primaryDarkTheme : primary;

  static Color surfaceOf(BuildContext context) =>
      isDark(context) ? surfaceDark : surface;

  static Color surfaceVariantOf(BuildContext context) =>
      isDark(context) ? surfaceVariantDark : surfaceVariant;

  static Color dividerOf(BuildContext context) =>
      isDark(context) ? dividerDark : divider;

  static Color textPrimaryOf(BuildContext context) =>
      isDark(context) ? textPrimaryDark : textPrimary;

  static Color textSecondaryOf(BuildContext context) =>
      isDark(context) ? textSecondaryDark : textSecondary;

  static Color errorOf(BuildContext context) =>
      isDark(context) ? errorDark : error;

  static Color successOf(BuildContext context) =>
      isDark(context) ? successDark : success;

  static Color warningOf(BuildContext context) =>
      isDark(context) ? warningDark : warning;

  static Color infoOf(BuildContext context) =>
      isDark(context) ? infoDark : info;
}
