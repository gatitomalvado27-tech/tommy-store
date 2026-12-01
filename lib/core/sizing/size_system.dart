/// Sistemas globales de visualización de tallas de calzado.
enum GlobalSizeSystem {
  eu('EU', 'Europeo (EU)'),
  us('US', 'Estadounidense (US)'),
  uk('UK', 'Británico (UK)'),
  cm('CM', 'Centímetros (CM)');

  const GlobalSizeSystem(this.code, this.displayName);

  final String code;
  final String displayName;

  static GlobalSizeSystem fromCode(String? code) {
    return GlobalSizeSystem.values.firstWhere(
      (s) => s.code.toUpperCase() == (code ?? '').toUpperCase(),
      orElse: () => GlobalSizeSystem.eu,
    );
  }
}

/// Categoría de tallaje del producto.
enum ProductSizeCategory {
  footwear('footwear', 'Calzado'),
  tops('tops', 'Ropa (Letras)'),
  pants('pants', 'Pantalones (Cintura)'),
  accessories('accessories', 'Accesorios / Talla Única');

  const ProductSizeCategory(this.id, this.label);

  final String id;
  final String label;

  static ProductSizeCategory fromId(String? id) {
    return ProductSizeCategory.values.firstWhere(
      (c) => c.id == id,
      orElse: () => ProductSizeCategory.tops,
    );
  }
}

/// Género del producto (afecta las tablas de equivalencia de calzado y pantalones).
enum ProductGender {
  men('men', 'Hombre'),
  women('women', 'Mujer'),
  kids('kids', 'Niño / Niña'),
  unisex('unisex', 'Unisex');

  const ProductGender(this.id, this.label);

  final String id;
  final String label;

  static ProductGender fromId(String? id) {
    return ProductGender.values.firstWhere(
      (g) => g.id == id,
      orElse: () => ProductGender.unisex,
    );
  }
}
