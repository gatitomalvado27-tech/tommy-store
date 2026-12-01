import 'package:flutter_test/flutter_test.dart';
import 'package:tommy_store/core/sizing/size_converter.dart';
import 'package:tommy_store/core/sizing/size_system.dart';

void main() {
  group('SizeConverter — Motor global de tallas', () {
    test('Convierte calzado Hombre EU -> US / UK / CM por tabla', () {
      expect(
        SizeConverter.formatDisplaySize(
          originalSize: '40',
          category: ProductSizeCategory.footwear,
          gender: ProductGender.men,
          originalSystem: GlobalSizeSystem.eu,
          targetSystem: GlobalSizeSystem.us,
        ),
        equals('7'),
      );
      expect(
        SizeConverter.formatDisplaySize(
          originalSize: '40',
          category: ProductSizeCategory.footwear,
          gender: ProductGender.men,
          originalSystem: GlobalSizeSystem.eu,
          targetSystem: GlobalSizeSystem.cm,
          includeSystemLabel: true,
        ),
        equals('25.0 CM'),
      );
    });

    test('Diferencia tabla de Mujer vs Hombre para la misma talla EU 40', () {
      final menUs = SizeConverter.formatDisplaySize(
        originalSize: '40',
        category: ProductSizeCategory.footwear,
        gender: ProductGender.men,
        targetSystem: GlobalSizeSystem.us,
      );
      final womenUs = SizeConverter.formatDisplaySize(
        originalSize: '40',
        category: ProductSizeCategory.footwear,
        gender: ProductGender.women,
        targetSystem: GlobalSizeSystem.us,
      );
      expect(menUs, equals('7'));
      expect(womenUs, equals('8.5'));
    });

    test('Prioriza excepciones de marca (customSizeMap) sobre la tabla estándar',
        () {
      final nikeOverride = SizeConverter.formatDisplaySize(
        originalSize: '40',
        category: ProductSizeCategory.footwear,
        gender: ProductGender.men,
        targetSystem: GlobalSizeSystem.us,
        productCustomSizeMap: const {
          '40': {'EU': '40', 'US': '7.5', 'UK': '6.5', 'CM': '25.5'},
        },
      );
      expect(nikeOverride, equals('7.5'));
    });

    test('Ropa y pantalones conservan su talla original sin alteraciones', () {
      expect(
        SizeConverter.formatDisplaySize(
          originalSize: 'M',
          category: ProductSizeCategory.tops,
          gender: ProductGender.unisex,
          targetSystem: GlobalSizeSystem.us,
        ),
        equals('M'),
      );
      expect(
        SizeConverter.formatDisplaySize(
          originalSize: '32',
          category: ProductSizeCategory.pants,
          gender: ProductGender.men,
          targetSystem: GlobalSizeSystem.uk,
        ),
        equals('32'),
      );
    });

    test('Búsqueda coincide tanto por talla original como por talla convertida',
        () {
      expect(
        SizeConverter.matchesSearchQuery(
          query: '8.5',
          originalSize: '40',
          category: ProductSizeCategory.footwear,
          gender: ProductGender.women,
          activeSystem: GlobalSizeSystem.us,
        ),
        isTrue,
      );
      expect(
        SizeConverter.matchesSearchQuery(
          query: '40',
          originalSize: '40',
          category: ProductSizeCategory.footwear,
          gender: ProductGender.women,
          activeSystem: GlobalSizeSystem.us,
        ),
        isTrue,
      );
    });
  });
}
