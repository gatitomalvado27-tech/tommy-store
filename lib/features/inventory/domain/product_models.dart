import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/sizing/size_system.dart';
import 'warehouse_catalog.dart';

/// Producto padre en `products/{productId}` (visible para Dueño y Vendedor).
/// Incluye `productKind` y `unitType` (`pair` vs `unit`) con retrocompatibilidad
/// automática para productos ya guardados en Firestore.
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.salePrice,
    required this.totalStock,
    required this.reservedStock,
    this.promoPrice,
    this.active = true,
    this.status = 'active',
    this.brand = '',
    this.category = 'Camisetas',
    this.subcategory = '',
    this.gender = ProductGender.unisex,
    this.reference = '',
    this.skuPrefix = '',
    this.productKind = ProductKind.apparel,
    this.unitType = StockUnitType.unit,
    this.sizeCategory = ProductSizeCategory.tops,
    this.baseSizeSystem = GlobalSizeSystem.eu,
    this.locationLabel = '',
    this.description = '',
    this.storeId = 'main',
    this.availableColors = const [],
    this.availableSizes = const [],
    this.tags = const [],
    this.imageUrls = const [],
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final int salePrice;
  final int? promoPrice;
  final int totalStock;
  final int reservedStock;
  final bool active;
  final String status;
  final String brand;
  final String category;
  final String subcategory;
  final ProductGender gender;
  final String reference;
  final String skuPrefix;
  final ProductKind productKind;
  final StockUnitType unitType;
  final ProductSizeCategory sizeCategory;
  final GlobalSizeSystem baseSizeSystem;
  final String locationLabel;
  final String description;
  final String storeId;
  final List<String> availableColors;
  final List<String> availableSizes;
  final List<String> tags;
  final List<String> imageUrls;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isFootwear =>
      unitType == StockUnitType.pair || productKind == ProductKind.footwear;

  int get availableStock => (totalStock - reservedStock).clamp(0, totalStock);

  int get effectiveSalePrice => promoPrice ?? salePrice;

  /// Formatea cualquier cantidad respetando si el producto se maneja en pares o unidades.
  /// Ejemplo: `formatStock(5)` -> `'5 pares'` (calzado) o `'5 uds'` (ropa/accesorios).
  String formatStock(int count) => unitType.formatShort(count);

  factory Product.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final parsedSizeCat = ProductSizeCategory.fromId(d['sizeType'] as String?);
    final categoryStr = (d['category'] as String?) ?? 'Camisetas';
    final inferredKind = WarehouseCatalog.inferKind(
      explicitKind: d['productKind'] as String?,
      category: categoryStr,
      sizeCategory: parsedSizeCat,
    );
    final parsedUnit = d['unitType'] != null
        ? StockUnitType.fromId(d['unitType'] as String?)
        : inferredKind.defaultUnitType;

    return Product(
      id: doc.id,
      name: (d['name'] as String?) ?? '',
      salePrice: (d['salePrice'] as num?)?.toInt() ?? 0,
      promoPrice: (d['promoPrice'] as num?)?.toInt(),
      totalStock: (d['totalStock'] as num?)?.toInt() ?? 0,
      reservedStock: (d['reservedStock'] as num?)?.toInt() ?? 0,
      active: d['active'] != false,
      status: (d['status'] as String?) ?? 'active',
      brand: (d['brand'] as String?) ?? '',
      category: categoryStr,
      subcategory: (d['subcategory'] as String?) ?? '',
      gender: ProductGender.fromId(d['gender'] as String?),
      reference: (d['reference'] as String?) ?? '',
      skuPrefix: (d['skuPrefix'] as String?) ?? '',
      productKind: inferredKind,
      unitType: parsedUnit,
      sizeCategory: parsedSizeCat,
      baseSizeSystem: GlobalSizeSystem.fromCode(d['baseSizeSystem'] as String?),
      locationLabel: (d['locationLabel'] as String?) ?? '',
      description: (d['description'] as String?) ?? '',
      storeId: (d['storeId'] as String?) ?? 'main',
      availableColors: (d['availableColors'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      availableSizes: (d['availableSizes'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      tags: (d['tags'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      imageUrls: (d['imageUrls'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Mapa estricto que cumple `isValidProduct()` en `firestore.rules` (<= 30 llaves).
  Map<String, dynamic> toCreateMap() => {
        'name': name.trim(),
        'salePrice': salePrice,
        if (promoPrice != null) 'promoPrice': promoPrice,
        'totalStock': totalStock,
        'reservedStock': reservedStock,
        'active': active,
        'status': status,
        'brand': brand.trim(),
        'category': category.trim(),
        'subcategory': subcategory.trim(),
        'gender': gender.id,
        'reference': reference.trim(),
        'skuPrefix': skuPrefix.trim(),
        'productKind': productKind.id,
        'unitType': unitType.id,
        'sizeType': sizeCategory.id,
        'baseSizeSystem': baseSizeSystem.code,
        'locationLabel': locationLabel.trim(),
        'description': description.trim(),
        'storeId': storeId,
        'availableColors': availableColors,
        'availableSizes': availableSizes,
        'tags': tags,
        'imageUrls': imageUrls,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Variante Talla × Color en `products/{productId}/variants/{variantId}`.
/// En calzado, `stock` y `reservedStock` representan **pares completos**.
class ProductVariant {
  const ProductVariant({
    required this.id,
    required this.productId,
    required this.color,
    required this.colorHex,
    required this.originalSize,
    required this.sku,
    required this.stock,
    this.reservedStock = 0,
    this.minStock = 2,
    this.barcode = '',
    this.salePriceOverride,
    this.status = 'active',
    this.sizeMap,
    this.imageUrl,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String productId;
  final String color;
  final String colorHex;
  final String originalSize;
  final String sku;
  final String barcode;
  final int stock;
  final int reservedStock;
  final int minStock;
  final int? salePriceOverride;
  final String status;
  final Map<String, String>? sizeMap;
  final String? imageUrl;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  int get availableStock => (stock - reservedStock).clamp(0, stock);
  bool get isOutOfStock => availableStock <= 0;
  bool get isLowStock => availableStock > 0 && availableStock <= minStock;

  factory ProductVariant.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    final rawMap = d['sizeMap'] as Map?;
    return ProductVariant(
      id: doc.id,
      productId: (d['productId'] as String?) ?? '',
      color: (d['color'] as String?) ?? '',
      colorHex: (d['colorHex'] as String?) ?? '#141311',
      originalSize: (d['size'] as String?) ?? '',
      sku: (d['sku'] as String?) ?? '',
      barcode: (d['barcode'] as String?) ?? '',
      stock: (d['stock'] as num?)?.toInt() ?? 0,
      reservedStock: (d['reservedStock'] as num?)?.toInt() ?? 0,
      minStock: (d['minStock'] as num?)?.toInt() ?? 2,
      salePriceOverride: (d['salePriceOverride'] as num?)?.toInt(),
      status: (d['status'] as String?) ?? 'active',
      sizeMap: rawMap?.map((k, v) => MapEntry(k.toString(), v.toString())),
      imageUrl: d['imageUrl'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Mapa estricto que cumple `isValidVariant()` en `firestore.rules`.
  Map<String, dynamic> toCreateMap() => {
        'productId': productId,
        'color': color.trim(),
        'colorHex': colorHex,
        'size': originalSize.trim(),
        'sku': sku.trim(),
        'barcode': barcode.trim(),
        'stock': stock,
        'reservedStock': reservedStock,
        'minStock': minStock,
        if (salePriceOverride != null) 'salePriceOverride': salePriceOverride,
        'status': stock <= 0 ? 'out_of_stock' : 'active',
        if (sizeMap != null && sizeMap!.isNotEmpty) 'sizeMap': sizeMap,
        if (imageUrl != null && imageUrl!.isNotEmpty) 'imageUrl': imageUrl,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Costo privado en `variant_costs/{variantId}` (EXCLUSIVO DUEÑO en Firestore Rules).
class VariantCost {
  const VariantCost({
    required this.variantId,
    required this.productId,
    required this.sku,
    required this.unitCost,
    required this.averageCost,
    required this.lastPurchaseCost,
    this.updatedAt,
  });

  final String variantId;
  final String productId;
  final String sku;
  final int unitCost;
  final int averageCost;
  final int lastPurchaseCost;
  final DateTime? updatedAt;

  factory VariantCost.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return VariantCost(
      variantId: doc.id,
      productId: (d['productId'] as String?) ?? '',
      sku: (d['sku'] as String?) ?? '',
      unitCost: (d['unitCost'] as num?)?.toInt() ?? 0,
      averageCost: (d['averageCost'] as num?)?.toInt() ?? 0,
      lastPurchaseCost: (d['lastPurchaseCost'] as num?)?.toInt() ?? 0,
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toCreateMap() => {
        'productId': productId,
        'variantId': variantId,
        'sku': sku,
        'unitCost': unitCost,
        'averageCost': averageCost,
        'lastPurchaseCost': lastPurchaseCost,
        'totalUnitCost': averageCost,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Movimiento inmutable de inventario en `inventory_movements/{movementId}`.
class InventoryMovement {
  const InventoryMovement({
    required this.id,
    required this.productId,
    required this.variantId,
    required this.type,
    required this.performedByUid,
    required this.performedByName,
    required this.quantityDelta,
    required this.previousStock,
    required this.newStock,
    required this.sku,
    required this.reason,
    this.createdAt,
  });

  final String id;
  final String productId;
  final String variantId;
  final String type;
  final String performedByUid;
  final String performedByName;
  final int quantityDelta;
  final int previousStock;
  final int newStock;
  final String sku;
  final String reason;
  final DateTime? createdAt;

  factory InventoryMovement.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return InventoryMovement(
      id: doc.id,
      productId: (d['productId'] as String?) ?? '',
      variantId: (d['variantId'] as String?) ?? '',
      type: (d['type'] as String?) ?? 'adjustment',
      performedByUid: (d['performedByUid'] as String?) ?? '',
      performedByName: (d['performedByName'] as String?) ?? '',
      quantityDelta: (d['quantityDelta'] as num?)?.toInt() ?? 0,
      previousStock: (d['previousStock'] as num?)?.toInt() ?? 0,
      newStock: (d['newStock'] as num?)?.toInt() ?? 0,
      sku: (d['sku'] as String?) ?? '',
      reason: (d['reason'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toCreateMap() => {
        'productId': productId,
        'variantId': variantId,
        'type': type,
        'performedByUid': performedByUid,
        'performedByName': performedByName,
        'quantityDelta': quantityDelta,
        'quantity': quantityDelta.abs(),
        'previousStock': previousStock,
        'newStock': newStock,
        'sku': sku,
        'reason': reason,
        'createdAt': FieldValue.serverTimestamp(),
      };
}
