import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../../core/sizing/size_system.dart';
import '../domain/product_models.dart';
import '../domain/warehouse_catalog.dart';

/// Entrada para crear una variante nueva junto con su costo inicial privado.
class NewVariantDraft {
  const NewVariantDraft({
    required this.color,
    required this.colorHex,
    required this.originalSize,
    required this.initialStock,
    this.minStock = 2,
    this.barcode = '',
    this.salePriceOverride,
  });

  final String color;
  final String colorHex;
  final String originalSize;
  final int initialStock;
  final int minStock;
  final String barcode;
  final int? salePriceOverride;
}

/// Repositorio real de Inventario en Cloud Firestore.
class InventoryRepository {
  InventoryRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  static const _uuid = Uuid();

  CollectionReference<Map<String, dynamic>> get _productsCol =>
      _firestore.collection('products');

  CollectionReference<Map<String, dynamic>> get _variantCostsCol =>
      _firestore.collection('variant_costs');

  CollectionReference<Map<String, dynamic>> get _movementsCol =>
      _firestore.collection('inventory_movements');

  CollectionReference<Map<String, dynamic>> get _auditLogsCol =>
      _firestore.collection('audit_logs');

  Stream<List<Product>> watchProducts() {
    return _productsCol
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(Product.fromFirestore).toList());
  }

  Stream<Product?> watchProduct(String productId) {
    return _productsCol.doc(productId).snapshots().map((snap) {
      if (!snap.exists) return null;
      return Product.fromFirestore(snap);
    });
  }

  Stream<List<ProductVariant>> watchVariants(String productId) {
    return _productsCol
        .doc(productId)
        .collection('variants')
        .snapshots()
        .map((snap) => snap.docs.map(ProductVariant.fromFirestore).toList());
  }

  /// SOLO debe ser llamado cuando el usuario autenticado es Dueño (`isOwner`).
  Stream<Map<String, VariantCost>> watchVariantCostsForProduct(
    String productId,
  ) {
    return _variantCostsCol
        .where('productId', isEqualTo: productId)
        .snapshots()
        .map((snap) {
      final result = <String, VariantCost>{};
      for (final doc in snap.docs) {
        final cost = VariantCost.fromFirestore(doc);
        result[cost.variantId] = cost;
      }
      return result;
    });
  }

  Stream<List<InventoryMovement>> watchMovementsForProduct(String productId) {
    return _movementsCol
        .where('productId', isEqualTo: productId)
        .orderBy('createdAt', descending: true)
        .limit(30)
        .snapshots()
        .map((snap) => snap.docs.map(InventoryMovement.fromFirestore).toList());
  }

  /// Crea un producto con toda su matriz de variantes, costos privados (solo Dueño)
  /// y movimientos iniciales inmutables.
  ///
  /// Paso 1: crea `products/{productId}` para satisfacer la regla `exists(products/{id})`
  /// al crear sus variantes hijas.
  /// Paso 2: escribe atómicamente todas las `variants`, `variant_costs` e `inventory_movements`.
  Future<String> createProductWithVariants({
    required String name,
    required String brand,
    required String category,
    String subcategory = '',
    required ProductKind productKind,
    required StockUnitType unitType,
    required ProductGender gender,
    required ProductSizeCategory sizeCategory,
    required GlobalSizeSystem baseSizeSystem,
    required String reference,
    required String locationLabel,
    required String description,
    required int salePrice,
    required int acquisitionCost,
    required List<NewVariantDraft> variants,
    required String performedByUid,
    required String performedByName,
    List<String> imageUrls = const [],
  }) async {
    if (variants.isEmpty) {
      throw ArgumentError('Debes agregar al menos una variante (color y talla).');
    }

    final productRef = _productsCol.doc();
    final productId = productRef.id;
    final cleanRef = reference.trim().isEmpty
        ? 'TS-${productId.substring(0, 6).toUpperCase()}'
        : reference.trim().toUpperCase();

    final totalStock = variants.fold<int>(0, (acc, v) => acc + v.initialStock);
    final availableColors =
        variants.map((v) => v.color.trim()).where((c) => c.isNotEmpty).toSet().toList();
    final availableSizes = variants
        .map((v) => v.originalSize.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    final product = Product(
      id: productId,
      name: name,
      salePrice: salePrice,
      totalStock: totalStock,
      reservedStock: 0,
      brand: brand,
      category: category,
      subcategory: subcategory,
      productKind: productKind,
      unitType: unitType,
      gender: gender,
      reference: cleanRef,
      skuPrefix: cleanRef,
      sizeCategory: sizeCategory,
      baseSizeSystem: baseSizeSystem,
      locationLabel: locationLabel,
      description: description,
      availableColors: availableColors.take(25).toList(),
      availableSizes: availableSizes.take(25).toList(),
      imageUrls: imageUrls.take(4).toList(),
    );

    // Paso 1: crear el producto padre primero (requerido por firestore.rules para variantes)
    await productRef.set(product.toCreateMap());

    // Paso 2: crear variantes, costos privados y movimientos iniciales en lote atómico
    final batch = _firestore.batch();

    for (final draft in variants) {
      final variantRef = productRef.collection('variants').doc();
      final variantId = variantRef.id;
      final colorCode = draft.color
          .trim()
          .toUpperCase()
          .replaceAll(RegExp(r'[^A-Z0-9]'), '')
          .padRight(3, 'X')
          .substring(0, 3);
      final sku = '$cleanRef-$colorCode-${draft.originalSize.trim().toUpperCase()}';

      final variant = ProductVariant(
        id: variantId,
        productId: productId,
        color: draft.color,
        colorHex: draft.colorHex,
        originalSize: draft.originalSize,
        sku: sku,
        barcode: draft.barcode.trim().isEmpty ? sku : draft.barcode.trim(),
        stock: draft.initialStock,
        reservedStock: 0,
        minStock: draft.minStock,
        salePriceOverride: draft.salePriceOverride,
      );

      batch.set(variantRef, variant.toCreateMap());

      final cost = VariantCost(
        variantId: variantId,
        productId: productId,
        sku: sku,
        unitCost: acquisitionCost,
        averageCost: acquisitionCost,
        lastPurchaseCost: acquisitionCost,
      );
      batch.set(_variantCostsCol.doc(variantId), cost.toCreateMap());

      if (draft.initialStock > 0) {
        final movRef = _movementsCol.doc(_uuid.v4());
        final movement = InventoryMovement(
          id: movRef.id,
          productId: productId,
          variantId: variantId,
          type: 'initial_stock',
          performedByUid: performedByUid,
          performedByName: performedByName,
          quantityDelta: draft.initialStock,
          previousStock: 0,
          newStock: draft.initialStock,
          sku: sku,
          reason: unitType == StockUnitType.pair
              ? 'Ingreso inicial (${unitType.formatShort(draft.initialStock)} = ${draft.initialStock * 2} zapatos)'
              : 'Ingreso inicial (${unitType.formatShort(draft.initialStock)})',
        );
        batch.set(movRef, movement.toCreateMap());
      }
    }

    await batch.commit();
    return productId;
  }

  /// Agrega una fotografía adicional a la galería del producto (máximo 4 fotos).
  Future<void> addProductPhoto({
    required String productId,
    required List<String> currentImageUrls,
    required String newEncodedImage,
  }) async {
    if (currentImageUrls.length >= 4) {
      throw StateError('Máximo 4 fotografías por producto.');
    }
    await _productsCol.doc(productId).update({
      'imageUrls': [...currentImageUrls, newEncodedImage],
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Elimina una fotografía específica de la galería del producto (Solo Dueño).
  Future<void> deleteProductPhoto({
    required String productId,
    required List<String> currentImageUrls,
    required int index,
  }) async {
    if (index < 0 || index >= currentImageUrls.length) return;
    final updated = [...currentImageUrls]..removeAt(index);
    await _productsCol.doc(productId).update({
      'imageUrls': updated,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Actualiza los datos editables de un producto (Solo Dueño).
  Future<void> updateProduct({
    required String productId,
    required String name,
    required String brand,
    required String category,
    String subcategory = '',
    ProductKind? productKind,
    StockUnitType? unitType,
    required ProductGender gender,
    required String reference,
    required String locationLabel,
    required String description,
    required int salePrice,
    int? promoPrice,
  }) async {
    await _productsCol.doc(productId).update({
      'name': name.trim(),
      'brand': brand.trim(),
      'category': category.trim(),
      'subcategory': subcategory.trim(),
      if (productKind != null) 'productKind': productKind.id,
      if (unitType != null) 'unitType': unitType.id,
      'gender': gender.id,
      'reference': reference.trim().toUpperCase(),
      'locationLabel': locationLabel.trim(),
      'description': description.trim(),
      'salePrice': salePrice,
      'promoPrice': promoPrice,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Elimina un producto junto con sus variantes y costos privados (Solo Dueño).
  /// El historial inmutable `inventory_movements` y ventas pasadas se conservan intactos.
  Future<void> deleteProduct(String productId) async {
    final prodRef = _productsCol.doc(productId);
    final variantsSnap = await prodRef.collection('variants').get();

    final batch = _firestore.batch();
    for (final vDoc in variantsSnap.docs) {
      batch.delete(vDoc.reference);
      batch.delete(_variantCostsCol.doc(vDoc.id));
    }
    batch.delete(prodRef);
    await batch.commit();
  }

  /// Actualiza el costo de adquisición (`variant_costs`) de todas las variantes
  /// de un producto (SOLO DUEÑO) y registra trazabilidad en `audit_logs`.
  Future<void> updateProductAcquisitionCost({
    required String productId,
    required List<ProductVariant> variants,
    required int newCost,
    required String performedByUid,
  }) async {
    final safeCost = newCost < 0 ? 0 : newCost;
    final batch = _firestore.batch();
    for (final v in variants) {
      batch.set(
        _variantCostsCol.doc(v.id),
        {
          'productId': productId,
          'variantId': v.id,
          'sku': v.sku,
          'unitCost': safeCost,
          'averageCost': safeCost,
          'totalUnitCost': safeCost,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    }
    batch.set(_auditLogsCol.doc(), {
      'action': 'edit_product_cost',
      'performedByUid': performedByUid,
      'entityType': 'product',
      'entityId': productId,
      'summary':
          'Costo de adquisición actualizado a $safeCost COP (${variants.length} variantes)',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Ajusta el stock de una variante de forma atómica (Transaction) y registra
  /// un movimiento inmutable en `inventory_movements`. Impide stock negativo.
  Future<void> adjustVariantStock({
    required String productId,
    required String variantId,
    required int quantityDelta,
    required String type,
    required String reason,
    required String performedByUid,
    required String performedByName,
  }) async {
    if (quantityDelta == 0) return;

    final productRef = _productsCol.doc(productId);
    final variantRef = productRef.collection('variants').doc(variantId);
    final movRef = _movementsCol.doc(_uuid.v4());

    await _firestore.runTransaction((tx) async {
      final productSnap = await tx.get(productRef);
      final variantSnap = await tx.get(variantRef);

      if (!productSnap.exists || !variantSnap.exists) {
        throw StateError('Producto o variante no encontrados.');
      }

      final pData = productSnap.data()!;
      final vData = variantSnap.data()!;

      final currentVarStock = (vData['stock'] as num?)?.toInt() ?? 0;
      final reservedVarStock = (vData['reservedStock'] as num?)?.toInt() ?? 0;
      final newVarStock = currentVarStock + quantityDelta;

      if (newVarStock < reservedVarStock) {
        throw StateError(
          'Stock insuficiente: no puede quedar por debajo de las unidades reservadas ($reservedVarStock).',
        );
      }
      if (newVarStock < 0) {
        throw StateError('No se permiten existencias negativas.');
      }

      final currentTotal = (pData['totalStock'] as num?)?.toInt() ?? 0;
      final newTotal = (currentTotal + quantityDelta).clamp(0, 100000000);
      final sku = (vData['sku'] as String?) ?? '';

      tx.update(variantRef, {
        'stock': newVarStock,
        'status': newVarStock <= 0 ? 'out_of_stock' : 'active',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.update(productRef, {
        'totalStock': newTotal,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final movement = InventoryMovement(
        id: movRef.id,
        productId: productId,
        variantId: variantId,
        type: type,
        performedByUid: performedByUid,
        performedByName: performedByName,
        quantityDelta: quantityDelta,
        previousStock: currentVarStock,
        newStock: newVarStock,
        sku: sku,
        reason: reason.trim().isEmpty ? 'Ajuste manual de stock' : reason.trim(),
      );
      tx.set(movRef, movement.toCreateMap());
    });
  }

  /// Busca un producto por referencia, SKU o código de barras (para el escáner QR/barras).
  Future<String?> findProductIdByCode(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty) return null;

    // 1. Formato QR interno: TOMMY:<productId>
    if (code.startsWith('TOMMY:')) {
      final id = code.substring(6).trim();
      final doc = await _productsCol.doc(id).get();
      if (doc.exists) return doc.id;
    }

    // 2. Búsqueda exacta por referencia de producto
    final byRef = await _productsCol
        .where('reference', isEqualTo: code.toUpperCase())
        .limit(1)
        .get();
    if (byRef.docs.isNotEmpty) return byRef.docs.first.id;

    // 3. Búsqueda exacta en variantes (barcode o sku)
    final byBarcode = await _firestore
        .collectionGroup('variants')
        .where('barcode', isEqualTo: code)
        .limit(1)
        .get();
    if (byBarcode.docs.isNotEmpty) {
      return (byBarcode.docs.first.data()['productId'] as String?);
    }

    final bySku = await _firestore
        .collectionGroup('variants')
        .where('sku', isEqualTo: code.toUpperCase())
        .limit(1)
        .get();
    if (bySku.docs.isNotEmpty) {
      return (bySku.docs.first.data()['productId'] as String?);
    }

    return null;
  }
}
