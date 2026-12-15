import 'package:cloud_firestore/cloud_firestore.dart';

import '../../inventory/domain/warehouse_catalog.dart';

/// Ítem en el carrito del Punto de Venta (POS).
class PosCartItem {
  const PosCartItem({
    required this.productId,
    required this.variantId,
    required this.productName,
    required this.reference,
    required this.color,
    required this.originalSize,
    required this.displaySize,
    required this.sku,
    required this.unitSalePrice,
    required this.maxAvailableStock,
    required this.quantity,
    this.unitType = StockUnitType.unit,
    this.imageUrl,
  });

  final String productId;
  final String variantId;
  final String productName;
  final String reference;
  final String color;
  final String originalSize;
  final String displaySize;
  final String sku;
  final int unitSalePrice;
  final int maxAvailableStock;
  final int quantity;
  final StockUnitType unitType;
  final String? imageUrl;

  int get lineTotal => unitSalePrice * quantity;

  PosCartItem copyWith({int? quantity}) {
    return PosCartItem(
      productId: productId,
      variantId: variantId,
      productName: productName,
      reference: reference,
      color: color,
      originalSize: originalSize,
      displaySize: displaySize,
      sku: sku,
      unitSalePrice: unitSalePrice,
      maxAvailableStock: maxAvailableStock,
      quantity: quantity ?? this.quantity,
      unitType: unitType,
      imageUrl: imageUrl,
    );
  }

  Map<String, dynamic> toSaleItemMap() => {
        'productId': productId,
        'variantId': variantId,
        'name': productName,
        'reference': reference,
        'color': color,
        'originalSize': originalSize,
        'displaySize': displaySize,
        'sku': sku,
        'qty': quantity,
        'unitType': unitType.id,
        'unitSalePrice': unitSalePrice,
        'lineTotal': lineTotal,
      };
}

/// Pago individual dentro de una venta (soporta pago único o pago mixto).
class SalePaymentEntry {
  const SalePaymentEntry({
    required this.method,
    required this.label,
    required this.amount,
  });

  /// 'cash' | 'transfer' | 'card'
  final String method;
  final String label;
  final int amount;

  Map<String, dynamic> toMap() => {
        'method': method,
        'label': label,
        'amount': amount,
      };
}

/// Venta operativa en `sales/{saleId}` (NO contiene costos ni utilidades).
class SaleRecord {
  const SaleRecord({
    required this.id,
    required this.saleNumber,
    required this.sellerUid,
    required this.sellerName,
    required this.subtotal,
    required this.discountTotal,
    required this.netTotal,
    required this.amountPaid,
    required this.cashAmount,
    required this.transferAmount,
    required this.cardAmount,
    required this.status,
    required this.items,
    required this.payments,
    required this.financialsSynced,
    this.customerId,
    this.customerName,
    this.notes = '',
    this.createdAt,
  });

  final String id;
  final String saleNumber;
  final String sellerUid;
  final String sellerName;
  final int subtotal;
  final int discountTotal;
  final int netTotal;
  final int amountPaid;
  final int cashAmount;
  final int transferAmount;
  final int cardAmount;
  final String status;
  final List<Map<String, dynamic>> items;
  final List<Map<String, dynamic>> payments;
  final bool financialsSynced;
  final String? customerId;
  final String? customerName;
  final String notes;
  final DateTime? createdAt;

  int get totalPieces =>
      items.fold<int>(0, (acc, i) => acc + ((i['qty'] as num?)?.toInt() ?? 0));

  factory SaleRecord.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return SaleRecord(
      id: doc.id,
      saleNumber: (d['saleNumber'] as String?) ?? doc.id.substring(0, 8),
      sellerUid: (d['sellerUid'] as String?) ?? '',
      sellerName: (d['sellerName'] as String?) ?? '',
      subtotal: (d['subtotal'] as num?)?.toInt() ?? 0,
      discountTotal: (d['discountTotal'] as num?)?.toInt() ?? 0,
      netTotal: (d['netTotal'] as num?)?.toInt() ?? 0,
      amountPaid: (d['amountPaid'] as num?)?.toInt() ?? 0,
      cashAmount: (d['cashAmount'] as num?)?.toInt() ?? 0,
      transferAmount: (d['transferAmount'] as num?)?.toInt() ?? 0,
      cardAmount: (d['cardAmount'] as num?)?.toInt() ?? 0,
      status: (d['status'] as String?) ?? 'completed',
      items: (d['items'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      payments: (d['payments'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      financialsSynced: d['financialsSynced'] == true,
      customerId: d['customerId'] as String?,
      customerName: d['customerName'] as String?,
      notes: (d['notes'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
