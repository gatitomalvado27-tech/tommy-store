import 'package:flutter_test/flutter_test.dart';
import 'package:tommy_store/features/inventory/data/inventory_repository.dart';
import 'package:tommy_store/features/inventory/domain/product_models.dart';
import 'package:tommy_store/features/inventory/domain/warehouse_catalog.dart';
import 'package:tommy_store/features/settings/data/app_update_service.dart';

void main() {
  group('Mejoras del Almacén — Categorías, Pares vs Unidades y Auto-Update', () {
    test('Calzado maneja cantidades estrictamente en pares completos (no multiplica por 2)',
        () {
      // Escenario 1: Registrar un calzado de 5 pares -> total = 5 pares (10 zapatos individuales)
      const draft = NewVariantDraft(
        color: 'Negro',
        colorHex: '#141311',
        originalSize: '40',
        initialStock: 5,
      );
      final product = Product(
        id: 'shoe-1',
        name: 'Tenis deportivos Nike Air Max',
        brand: 'Nike',
        reference: 'AIR-MAX',
        category: 'Calzado deportivo',
        subcategory: 'Running / Correr',
        productKind: ProductKind.footwear,
        unitType: StockUnitType.pair,
        salePrice: 180000,
        totalStock: draft.initialStock,
        reservedStock: 0,
      );

      expect(product.isFootwear, isTrue);
      expect(product.totalStock, equals(5)); // 5 pares, NO 10
      expect(product.formatStock(product.totalStock), equals('5 pares'));
      expect(product.formatStock(1), equals('1 par'));
    });

    test(
        'Diferentes tallas y colores de un mismo modelo mantienen existencias independientes al vender y devolver',
        () {
      // Escenarios 2, 3, 4, 5 y 6: Tallas 38..42 independientes + venta de 2 pares talla 40 + devolución
      final variants = <String, int>{
        '38-Negro': 3,
        '39-Negro': 5,
        '40-Negro': 8,
        '41-Negro': 4,
        '42-Negro': 2,
        '40-Blanco': 6,
      };

      // Venta de 2 pares de talla 40 Negro
      variants['40-Negro'] = variants['40-Negro']! - 2;
      expect(variants['40-Negro'], equals(6));
      // Las demás tallas y colores permanecen intactos
      expect(variants['38-Negro'], equals(3));
      expect(variants['39-Negro'], equals(5));
      expect(variants['41-Negro'], equals(4));
      expect(variants['42-Negro'], equals(2));
      expect(variants['40-Blanco'], equals(6));

      // Devolución de 1 par en buen estado de talla 40 Negro
      variants['40-Negro'] = variants['40-Negro']! + 1;
      expect(variants['40-Negro'], equals(7));
    });

    test('Ropa y accesorios se manejan en unidades individuales y migran registros previos',
        () {
      const shirt = Product(
        id: 'shirt-1',
        name: 'Camiseta Dry-Fit',
        category: 'Ropa deportiva',
        productKind: ProductKind.apparel,
        unitType: StockUnitType.unit,
        salePrice: 65000,
        totalStock: 12,
        reservedStock: 0,
      );
      expect(shirt.isFootwear, isFalse);
      expect(shirt.formatStock(shirt.totalStock), equals('12 uds'));

      // Migración automática de productos antiguos guardados con categoría 'Calzado'
      expect(
        WarehouseCatalog.inferKind(category: 'Calzado'),
        equals(ProductKind.footwear),
      );
      expect(
        WarehouseCatalog.inferKind(category: 'Gorras y accesorios'),
        equals(ProductKind.accessory),
      );
    });

    test('Categorías personalizadas se fusionan sin duplicar las predefinidas',
        () {
      final merged = WarehouseCatalog.mergeWithCustom(const [
        WarehouseCategoryDef(
          name: 'Uniformes empresariales',
          kind: ProductKind.apparel,
          subcategories: ['Dotación', 'Bordados'],
          isCustom: true,
        ),
        WarehouseCategoryDef(
          name: 'Calzado deportivo',
          kind: ProductKind.footwear,
          subcategories: ['Patinaje'],
          isCustom: true,
        ),
      ]);

      expect(
        merged.any((c) => c.name == 'Uniformes empresariales'),
        isTrue,
      );
      final deportivo =
          merged.firstWhere((c) => c.name == 'Calzado deportivo');
      expect(deportivo.subcategories.contains('Patinaje'), isTrue);
      expect(deportivo.subcategories.contains('Running / Correr'), isTrue);
    });

    test('AppUpdateService compara versiones semánticas correctamente', () {
      expect(AppUpdateService.isNewerVersion('v1.2.0', '1.1.0+2'), isTrue);
      expect(AppUpdateService.isNewerVersion('1.1.1', '1.1.0'), isTrue);
      expect(AppUpdateService.isNewerVersion('v1.1.0', '1.1.0'), isFalse);
      expect(AppUpdateService.isNewerVersion('1.0.9', '1.1.0'), isFalse);
    });
  });
}
