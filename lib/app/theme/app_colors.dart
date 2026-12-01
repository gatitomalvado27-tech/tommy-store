import 'package:flutter/material.dart';

/// Paleta oficial de Tommy Store basada en el sistema "Editorial Warm Minimalism".
/// Referencia: stitch_boutique_fashion_pos_inventory/haute_horlogerie_atelier_erp/DESIGN.md
abstract final class AppColors {
  // Superficies base y capas tonales
  static const Color canvasIvory = Color(0xFFFCF9F3);
  static const Color surfaceCream = Color(0xFFF6F3ED);
  static const Color surfaceContainer = Color(0xFFF0EEE8);
  static const Color surfaceBeige = Color(0xFFE8DDCC);
  static const Color surfaceHighest = Color(0xFFE5E2DC);
  static const Color pureWhite = Color(0xFFFFFFFF);

  // Bordes y divisores hairline
  static const Color borderSand = Color(0xFFD8C7B2);
  static const Color outlineVariant = Color(0xFFCDC5BD);
  static const Color softDivider = Color(0x73D8C7B2); // 45% opacity

  // Tintas y acentos
  static const Color inkPrimary = Color(0xFF141311);
  static const Color charcoal = Color(0xFF292725);
  static const Color onSurface = Color(0xFF1C1C18);
  static const Color onSurfaceVariant = Color(0xFF4B4640);
  static const Color deepAccent = Color(0xFF594B40);
  static const Color secondary = Color(0xFF6A5C50);
  static const Color secondaryContainer = Color(0xFFF4DFD0);
  static const Color taupe = Color(0xFFA89784);

  // Tonos de estado e inventario (baja saturación editorial)
  static const Color inStock = Color(0xFF386641);
  static const Color inStockSurface = Color(0xFFEDF3EE);

  static const Color lowStock = Color(0xFFB08938);
  static const Color lowStockSurface = Color(0xFFFDF7EC);

  static const Color outOfStock = Color(0xFFB85D43);
  static const Color outOfStockSurface = Color(0xFFFAF0ED);

  static const Color error = Color(0xFFBA1A1A);
  static const Color errorContainer = Color(0xFFFFDAD6);
}
