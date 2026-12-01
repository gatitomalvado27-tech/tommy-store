import '../../../core/sizing/size_system.dart';

/// Tipo principal de producto (define formulario inteligente y unidad de medida).
enum ProductKind {
  footwear('footwear', 'Calzado', StockUnitType.pair),
  apparel('apparel', 'Ropa', StockUnitType.unit),
  accessory('accessory', 'Accesorios y Otros', StockUnitType.unit);

  const ProductKind(this.id, this.label, this.defaultUnitType);

  final String id;
  final String label;
  final StockUnitType defaultUnitType;

  static ProductKind fromId(String? id) {
    return ProductKind.values.firstWhere(
      (k) => k.id == id,
      orElse: () => ProductKind.apparel,
    );
  }
}

/// Unidad real de control de existencias: Pares completos vs Unidades individuales.
enum StockUnitType {
  pair('pair', 'par', 'pares'),
  unit('unit', 'ud', 'uds');

  const StockUnitType(this.id, this.singularShort, this.pluralShort);

  final String id;
  final String singularShort;
  final String pluralShort;

  static StockUnitType fromId(String? id) {
    return id == 'pair' ? StockUnitType.pair : StockUnitType.unit;
  }

  /// Ejemplo: `formatShort(5)` -> `'5 pares'` o `'5 uds'`
  String formatShort(int count) {
    if (this == StockUnitType.pair) {
      return count == 1 ? '1 par' : '$count pares';
    }
    return count == 1 ? '1 ud' : '$count uds';
  }

  /// Ejemplo: `formatLong(5)` -> `'5 pares completos'` o `'5 unidades'`
  String formatLong(int count) {
    if (this == StockUnitType.pair) {
      return count == 1 ? '1 par completo' : '$count pares completos';
    }
    return count == 1 ? '1 unidad' : '$count unidades';
  }
}

/// Definición de una categoría del almacén (predefinida o creada por el usuario).
class WarehouseCategoryDef {
  const WarehouseCategoryDef({
    required this.name,
    required this.kind,
    this.subcategories = const [],
    this.isCustom = false,
  });

  final String name;
  final ProductKind kind;
  final List<String> subcategories;
  final bool isCustom;

  ProductSizeCategory get recommendedSizeCategory {
    if (kind == ProductKind.footwear) return ProductSizeCategory.footwear;
    if (kind == ProductKind.accessory) return ProductSizeCategory.accessories;
    final lower = name.toLowerCase();
    if (lower.contains('pantal') || lower.contains('jean')) {
      return ProductSizeCategory.pants;
    }
    return ProductSizeCategory.tops;
  }

  factory WarehouseCategoryDef.fromMap(Map<String, dynamic> map) {
    return WarehouseCategoryDef(
      name: (map['name'] as String?)?.trim() ?? '',
      kind: ProductKind.fromId(map['kind'] as String?),
      subcategories: (map['subcategories'] as List?)
              ?.map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      isCustom: true,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name.trim(),
        'kind': kind.id,
        'subcategories': subcategories,
      };
}

/// Catálogo maestro de categorías y subcategorías para tienda de ropa, calzado y deportes.
abstract final class WarehouseCatalog {
  static const List<WarehouseCategoryDef> builtInCategories = [
    // CALZADO (siempre en PARES)
    WarehouseCategoryDef(
      name: 'Calzado deportivo',
      kind: ProductKind.footwear,
      subcategories: [
        'Running / Correr',
        'Fútbol / Guayos',
        'Entrenamiento / Gym',
        'Baloncesto',
        'Outdoor / Senderismo',
      ],
    ),
    WarehouseCategoryDef(
      name: 'Calzado casual',
      kind: ProductKind.footwear,
      subcategories: [
        'Tenis urbanos',
        'Mocasines',
        'Botas casuales',
        'Sandalias',
      ],
    ),
    WarehouseCategoryDef(
      name: 'Calzado formal',
      kind: ProductKind.footwear,
      subcategories: [
        'Zapatos de vestir',
        'Tacones',
        'Zapatos colegiales',
      ],
    ),
    // ROPA (por UNIDADES)
    WarehouseCategoryDef(
      name: 'Ropa deportiva',
      kind: ProductKind.apparel,
      subcategories: [
        'Conjuntos deportivos',
        'Licras y leggings',
        'Pantalonetas',
        'Camisetas dry-fit',
        'Tops deportivos',
      ],
    ),
    WarehouseCategoryDef(
      name: 'Camisetas',
      kind: ProductKind.apparel,
      subcategories: [
        'Básicas',
        'Tipo Polo',
        'Estampadas',
        'Manga larga',
        'Esqueleto',
      ],
    ),
    WarehouseCategoryDef(
      name: 'Pantalones y sudaderas',
      kind: ProductKind.apparel,
      subcategories: [
        'Sudaderas / Joggers',
        'Jeans',
        'Pantalones casuales',
        'Bermudas',
      ],
    ),
    WarehouseCategoryDef(
      name: 'Chaquetas y buzos',
      kind: ProductKind.apparel,
      subcategories: [
        'Buzos / Hoodies',
        'Rompevientos',
        'Chaquetas acolchadas',
        'Chaquetas de jean',
      ],
    ),
    // ACCESORIOS Y OTROS (por UNIDADES)
    WarehouseCategoryDef(
      name: 'Accesorios deportivos',
      kind: ProductKind.accessory,
      subcategories: [
        'Maletines y morrales',
        'Guantes',
        'Canilleras',
        'Termos / Hidratación',
        'Balones',
      ],
    ),
    WarehouseCategoryDef(
      name: 'Medias y calcetines',
      kind: ProductKind.accessory,
      subcategories: [
        'Deportivas',
        'Tobilleras',
        'Largas / Fútbol',
        'Invisibles',
      ],
    ),
    WarehouseCategoryDef(
      name: 'Gorras y accesorios',
      kind: ProductKind.accessory,
      subcategories: [
        'Gorras',
        'Canguros / Riñoneras',
        'Cinturones',
        'Billeteras',
        'Bolsos',
      ],
    ),
    WarehouseCategoryDef(
      name: 'Otros productos',
      kind: ProductKind.accessory,
      subcategories: [
        'Limpieza y cuidado',
        'Cordones y plantillas',
        'General',
      ],
    ),
  ];

  /// Une las categorías base con las categorías personalizadas creadas por la tienda
  /// sin duplicar nombres.
  static List<WarehouseCategoryDef> mergeWithCustom(
    List<WarehouseCategoryDef> custom,
  ) {
    final map = <String, WarehouseCategoryDef>{
      for (final c in builtInCategories) c.name.toLowerCase(): c,
    };
    for (final c in custom) {
      if (c.name.trim().isEmpty) continue;
      final key = c.name.trim().toLowerCase();
      if (map.containsKey(key)) {
        final existing = map[key]!;
        final mergedSubs = {
          ...existing.subcategories,
          ...c.subcategories,
        }.toList();
        map[key] = WarehouseCategoryDef(
          name: existing.name,
          kind: existing.kind,
          subcategories: mergedSubs,
          isCustom: existing.isCustom,
        );
      } else {
        map[key] = c;
      }
    }
    return map.values.toList();
  }

  /// Infiere `ProductKind` para migración transparente de productos ya registrados.
  static ProductKind inferKind({
    String? explicitKind,
    String? category,
    ProductSizeCategory? sizeCategory,
  }) {
    if (explicitKind != null && explicitKind.isNotEmpty) {
      return ProductKind.fromId(explicitKind);
    }
    if (sizeCategory == ProductSizeCategory.footwear) {
      return ProductKind.footwear;
    }
    final catLower = (category ?? '').toLowerCase();
    if (catLower.contains('calzado') ||
        catLower.contains('zapato') ||
        catLower.contains('tenis')) {
      return ProductKind.footwear;
    }
    if (catLower.contains('accesorio') ||
        catLower.contains('gorra') ||
        catLower.contains('media') ||
        catLower.contains('otro')) {
      return ProductKind.accessory;
    }
    return ProductKind.apparel;
  }
}
