import 'size_system.dart';

/// Entrada de equivalencia de tallas de calzado (tablas estándar, sin fórmulas improvisadas).
class FootwearSizeRow {
  const FootwearSizeRow({
    required this.eu,
    required this.us,
    required this.uk,
    required this.cm,
  });

  final String eu;
  final String us;
  final String uk;
  final String cm;

  String valueFor(GlobalSizeSystem system) {
    return switch (system) {
      GlobalSizeSystem.eu => eu,
      GlobalSizeSystem.us => us,
      GlobalSizeSystem.uk => uk,
      GlobalSizeSystem.cm => cm,
    };
  }
}

/// Motor global de conversión de tallas de Tommy Store.
///
/// Principios obligatorios:
/// 1. La talla original (`originalSize` + `originalSystem`) NUNCA se altera en Firestore.
/// 2. Las conversiones usan tablas diferenciadas por género y categoría (no fórmulas matemáticas).
/// 3. Si el producto tiene `customSizeMap` (excepción de marca), tiene prioridad absoluta.
abstract final class SizeConverter {
  /// Calzado Hombre / Unisex (EU 38..46)
  static const List<FootwearSizeRow> menFootwearTable = [
    FootwearSizeRow(eu: '38', us: '6', uk: '5', cm: '24.0'),
    FootwearSizeRow(eu: '39', us: '6.5', uk: '5.5', cm: '24.5'),
    FootwearSizeRow(eu: '40', us: '7', uk: '6', cm: '25.0'),
    FootwearSizeRow(eu: '40.5', us: '7.5', uk: '6.5', cm: '25.5'),
    FootwearSizeRow(eu: '41', us: '8', uk: '7', cm: '26.0'),
    FootwearSizeRow(eu: '42', us: '8.5', uk: '7.5', cm: '26.5'),
    FootwearSizeRow(eu: '42.5', us: '9', uk: '8', cm: '27.0'),
    FootwearSizeRow(eu: '43', us: '9.5', uk: '8.5', cm: '27.5'),
    FootwearSizeRow(eu: '44', us: '10', uk: '9', cm: '28.0'),
    FootwearSizeRow(eu: '44.5', us: '10.5', uk: '9.5', cm: '28.5'),
    FootwearSizeRow(eu: '45', us: '11', uk: '10', cm: '29.0'),
    FootwearSizeRow(eu: '46', us: '12', uk: '11', cm: '30.0'),
  ];

  /// Calzado Mujer (EU 35..42)
  static const List<FootwearSizeRow> womenFootwearTable = [
    FootwearSizeRow(eu: '35', us: '5', uk: '2.5', cm: '22.0'),
    FootwearSizeRow(eu: '36', us: '5.5', uk: '3', cm: '22.5'),
    FootwearSizeRow(eu: '36.5', us: '6', uk: '3.5', cm: '23.0'),
    FootwearSizeRow(eu: '37', us: '6.5', uk: '4', cm: '23.5'),
    FootwearSizeRow(eu: '38', us: '7', uk: '4.5', cm: '24.0'),
    FootwearSizeRow(eu: '38.5', us: '7.5', uk: '5', cm: '24.5'),
    FootwearSizeRow(eu: '39', us: '8', uk: '5.5', cm: '25.0'),
    FootwearSizeRow(eu: '40', us: '8.5', uk: '6', cm: '25.5'),
    FootwearSizeRow(eu: '40.5', us: '9', uk: '6.5', cm: '26.0'),
    FootwearSizeRow(eu: '41', us: '9.5', uk: '7', cm: '26.5'),
    FootwearSizeRow(eu: '42', us: '10', uk: '7.5', cm: '27.0'),
  ];

  /// Calzado Niños (EU 24..37)
  static const List<FootwearSizeRow> kidsFootwearTable = [
    FootwearSizeRow(eu: '24', us: '8C', uk: '7.5', cm: '14.0'),
    FootwearSizeRow(eu: '25', us: '8.5C', uk: '8', cm: '14.5'),
    FootwearSizeRow(eu: '26', us: '9.5C', uk: '9', cm: '15.5'),
    FootwearSizeRow(eu: '27', us: '10C', uk: '9.5', cm: '16.0'),
    FootwearSizeRow(eu: '28', us: '11C', uk: '10.5', cm: '17.0'),
    FootwearSizeRow(eu: '29', us: '12C', uk: '11.5', cm: '18.0'),
    FootwearSizeRow(eu: '30', us: '12.5C', uk: '12', cm: '18.5'),
    FootwearSizeRow(eu: '31', us: '13.5C', uk: '13', cm: '19.5'),
    FootwearSizeRow(eu: '32', us: '1Y', uk: '13.5', cm: '20.0'),
    FootwearSizeRow(eu: '33', us: '1.5Y', uk: '1', cm: '20.5'),
    FootwearSizeRow(eu: '34', us: '2.5Y', uk: '2', cm: '21.5'),
    FootwearSizeRow(eu: '35', us: '3Y', uk: '2.5', cm: '22.0'),
    FootwearSizeRow(eu: '36', us: '4Y', uk: '3.5', cm: '23.0'),
    FootwearSizeRow(eu: '37', us: '5Y', uk: '4.5', cm: '23.5'),
  ];

  static const List<String> standardTopSizes = [
    'XS',
    'S',
    'M',
    'L',
    'XL',
    'XXL',
  ];

  static const List<String> standardPantSizes = [
    '26',
    '28',
    '30',
    '32',
    '34',
    '36',
    '38',
    '40',
    '42',
  ];

  static List<FootwearSizeRow> tableForGender(ProductGender gender) {
    return switch (gender) {
      ProductGender.women => womenFootwearTable,
      ProductGender.kids => kidsFootwearTable,
      ProductGender.men || ProductGender.unisex => menFootwearTable,
    };
  }

  /// Devuelve la talla convertida para visualización según el sistema global activo.
  ///
  /// [customSizeMap] tiene forma `{ "40": { "EU": "40", "US": "7.5", "UK": "6.5", "CM": "25.5" } }`
  /// o por variante `{ "EU": "40", "US": "7.5" }`.
  static String formatDisplaySize({
    required String originalSize,
    required ProductSizeCategory category,
    required ProductGender gender,
    required GlobalSizeSystem targetSystem,
    GlobalSizeSystem originalSystem = GlobalSizeSystem.eu,
    Map<String, String>? variantCustomMap,
    Map<String, Map<String, String>>? productCustomSizeMap,
    bool includeSystemLabel = false,
  }) {
    final normalized = originalSize.trim();
    if (normalized.isEmpty) return '--';

    // 1. Excepción explícita a nivel variante
    if (variantCustomMap != null) {
      final override = variantCustomMap[targetSystem.code];
      if (override != null && override.isNotEmpty) {
        return includeSystemLabel ? '$override ${targetSystem.code}' : override;
      }
    }

    // 2. Excepción explícita a nivel producto/marca
    if (productCustomSizeMap != null) {
      final mapForSize = productCustomSizeMap[normalized];
      final override = mapForSize?[targetSystem.code];
      if (override != null && override.isNotEmpty) {
        return includeSystemLabel ? '$override ${targetSystem.code}' : override;
      }
    }

    // 3. Ropa, pantalones y accesorios conservan su talla original salvo excepción
    if (category != ProductSizeCategory.footwear) {
      return normalized;
    }

    // 4. Si ya está en el sistema objetivo, mostrar sin alteraciones
    if (originalSystem == targetSystem) {
      return includeSystemLabel
          ? '$normalized ${targetSystem.code}'
          : normalized;
    }

    // 5. Búsqueda exacta en la tabla de equivalencias por género
    final table = tableForGender(gender);
    for (final row in table) {
      if (row.valueFor(originalSystem).toUpperCase() ==
          normalized.toUpperCase()) {
        final converted = row.valueFor(targetSystem);
        return includeSystemLabel
            ? '$converted ${targetSystem.code}'
            : converted;
      }
    }

    // Fallback seguro: conservar la talla original con su sistema de origen
    return '$normalized (${originalSystem.code})';
  }

  /// Verifica si una búsqueda de talla coincide tanto con la talla original
  /// como con su equivalencia en el sistema global activo.
  static bool matchesSearchQuery({
    required String query,
    required String originalSize,
    required ProductSizeCategory category,
    required ProductGender gender,
    required GlobalSizeSystem activeSystem,
    GlobalSizeSystem originalSystem = GlobalSizeSystem.eu,
    Map<String, String>? variantCustomMap,
    Map<String, Map<String, String>>? productCustomSizeMap,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (originalSize.toLowerCase().contains(q)) return true;

    final displayed = formatDisplaySize(
      originalSize: originalSize,
      category: category,
      gender: gender,
      targetSystem: activeSystem,
      originalSystem: originalSystem,
      variantCustomMap: variantCustomMap,
      productCustomSizeMap: productCustomSizeMap,
    );
    return displayed.toLowerCase().contains(q);
  }
}
