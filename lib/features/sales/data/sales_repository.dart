import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../domain/sale_models.dart';

/// Repositorio transaccional de Ventas en Cloud Firestore.
class SalesRepository {
  SalesRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  static const _uuid = Uuid();

  CollectionReference<Map<String, dynamic>> get _salesCol =>
      _firestore.collection('sales');
  CollectionReference<Map<String, dynamic>> get _productsCol =>
      _firestore.collection('products');
  CollectionReference<Map<String, dynamic>> get _variantCostsCol =>
      _firestore.collection('variant_costs');
  CollectionReference<Map<String, dynamic>> get _saleFinancialsCol =>
      _firestore.collection('sale_financials');
  CollectionReference<Map<String, dynamic>> get _movementsCol =>
      _firestore.collection('inventory_movements');
  CollectionReference<Map<String, dynamic>> get _auditLogsCol =>
      _firestore.collection('audit_logs');

  Stream<List<SaleRecord>> watchRecentSales({int limit = 50}) {
    return _salesCol
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) => snap.docs.map(SaleRecord.fromFirestore).toList());
  }

  /// Confirma una venta en una **Transacción Atómica de Firestore**:
  /// 1. Verifica idempotencia (`saleId` = UUID único) para impedir doble descuento.
  /// 2. Valida existencias reales (`stock - reservedStock >= qty`) antes de descontar.
  /// 3. Descuenta `variant.stock` y `product.totalStock`.
  /// 4. Registra `sales/{saleId}` y `inventory_movements` inmutables.
  /// 5. Si `isOwner`, lee `variant_costs` y guarda `sale_financials/{saleId}` en el acto.
  ///    Si es vendedor, deja `financialsSynced: false` sin tocar colecciones privadas.
  Future<SaleRecord> confirmSale({
    required String idempotencyKey,
    required List<PosCartItem> items,
    required int discountTotal,
    required List<SalePaymentEntry> payments,
    required String sellerUid,
    required String sellerName,
    required bool isOwner,
    String? customerId,
    String? customerName,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError('El carrito está vacío.');
    }

    final subtotal = items.fold<int>(0, (acc, i) => acc + i.lineTotal);
    final safeDiscount = discountTotal.clamp(0, subtotal);
    final netTotal = subtotal - safeDiscount;

    final cashAmount = payments
        .where((p) => p.method == 'cash')
        .fold<int>(0, (acc, p) => acc + p.amount);
    final transferAmount = payments
        .where((p) => p.method == 'transfer')
        .fold<int>(0, (acc, p) => acc + p.amount);
    final cardAmount = payments
        .where((p) => p.method == 'card')
        .fold<int>(0, (acc, p) => acc + p.amount);
    final amountPaid = cashAmount + transferAmount + cardAmount;

    if (amountPaid < netTotal) {
      throw StateError(
        'El monto cubierto (\$ $amountPaid) es menor al total a cobrar (\$ $netTotal).',
      );
    }

    final now = DateTime.now();
    final saleNumber =
        'V-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-${idempotencyKey.substring(0, 4).toUpperCase()}';

    final saleRef = _salesCol.doc(idempotencyKey);

    await _firestore.runTransaction((tx) async {
      // 1. Idempotencia: evitar doble descuento si hubo reintento por red
      final existingSale = await tx.get(saleRef);
      if (existingSale.exists) return;

      // 2. TODAS LAS LECTURAS PRIMERO (regla obligatoria de Firestore Transactions)
      final uniqueProductIds = items.map((i) => i.productId).toSet().toList();
      final productSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final pid in uniqueProductIds) {
        productSnaps[pid] = await tx.get(_productsCol.doc(pid));
      }

      final variantSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      final costSnaps = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final item in items) {
        final vRef =
            _productsCol.doc(item.productId).collection('variants').doc(item.variantId);
        variantSnaps[item.variantId] = await tx.get(vRef);
        if (isOwner) {
          costSnaps[item.variantId] =
              await tx.get(_variantCostsCol.doc(item.variantId));
        }
      }

      // 3. Validaciones de stock disponible
      final productDeductions = <String, int>{};
      var totalCogs = 0;
      final financialItems = <Map<String, dynamic>>[];

      for (final item in items) {
        final vSnap = variantSnaps[item.variantId];
        if (vSnap == null || !vSnap.exists) {
          throw StateError('Variante ${item.sku} ya no existe.');
        }
        final vData = vSnap.data()!;
        final currentStock = (vData['stock'] as num?)?.toInt() ?? 0;
        final reserved = (vData['reservedStock'] as num?)?.toInt() ?? 0;
        final available = currentStock - reserved;

        if (available < item.quantity) {
          throw StateError(
            'Stock insuficiente para ${item.productName} (${item.color} / ${item.displaySize}). Disponible: $available.',
          );
        }

        productDeductions[item.productId] =
            (productDeductions[item.productId] ?? 0) + item.quantity;

        if (isOwner) {
          final cData = costSnaps[item.variantId]?.data();
          final unitCost = (cData?['averageCost'] as num?)?.toInt() ??
              (cData?['unitCost'] as num?)?.toInt() ??
              0;
          final lineCost = unitCost * item.quantity;
          totalCogs += lineCost;
          financialItems.add({
            'variantId': item.variantId,
            'qty': item.quantity,
            'unitCost': unitCost,
            'lineCost': lineCost,
          });
        }
      }

      // 4. TODAS LAS ESCRITURAS ATÓMICAS
      for (final item in items) {
        final vSnap = variantSnaps[item.variantId]!;
        final currentStock = (vSnap.data()!['stock'] as num?)?.toInt() ?? 0;
        final newStock = currentStock - item.quantity;
        final vRef = _productsCol
            .doc(item.productId)
            .collection('variants')
            .doc(item.variantId);

        tx.update(vRef, {
          'stock': newStock,
          'status': newStock <= 0 ? 'out_of_stock' : 'active',
          'updatedAt': FieldValue.serverTimestamp(),
        });

        final movRef = _movementsCol.doc(_uuid.v4());
        tx.set(movRef, {
          'productId': item.productId,
          'variantId': item.variantId,
          'type': 'sale',
          'performedByUid': sellerUid,
          'performedByName': sellerName,
          'quantityDelta': -item.quantity,
          'quantity': item.quantity,
          'previousStock': currentStock,
          'newStock': newStock,
          'sku': item.sku,
          'referenceId': idempotencyKey,
          'referenceType': 'sale',
          'reason': 'Venta $saleNumber',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      for (final entry in productDeductions.entries) {
        final pSnap = productSnaps[entry.key]!;
        final currentTotal = (pSnap.data()!['totalStock'] as num?)?.toInt() ?? 0;
        final newTotal = (currentTotal - entry.value).clamp(0, 100000000);
        tx.update(_productsCol.doc(entry.key), {
          'totalStock': newTotal,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      final paymentMethodSummary = payments.length > 1
          ? 'mixed'
          : (payments.firstOrNull?.method ?? 'cash');

      tx.set(saleRef, {
        'saleNumber': saleNumber,
        'sellerUid': sellerUid,
        'sellerName': sellerName,
        'subtotal': subtotal,
        'discountTotal': safeDiscount,
        'netTotal': netTotal,
        'amountPaid': amountPaid,
        'changeGiven': (amountPaid - netTotal).clamp(0, 100000000),
        'cashAmount': cashAmount,
        'transferAmount': transferAmount,
        'cardAmount': cardAmount,
        'paymentMethod': paymentMethodSummary,
        'payments': payments.map((p) => p.toMap()).toList(),
        'items': items.map((i) => i.toSaleItemMap()).toList(),
        'status': 'completed',
        if (customerId != null && customerId.isNotEmpty)
          'customerId': customerId,
        if (customerName != null && customerName.isNotEmpty)
          'customerName': customerName,
        'storeId': 'main',
        'financialsSynced': isOwner,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (isOwner) {
        final grossProfit = netTotal - totalCogs;
        final marginPct = netTotal > 0 ? (grossProfit / netTotal) * 100.0 : 0.0;
        tx.set(_saleFinancialsCol.doc(idempotencyKey), {
          'saleId': idempotencyKey,
          'netRevenue': netTotal,
          'totalCost': totalCogs,
          'grossProfit': grossProfit,
          'marginPercent': marginPct,
          'items': financialItems,
          'saleDate': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });

    return SaleRecord(
      id: idempotencyKey,
      saleNumber: saleNumber,
      sellerUid: sellerUid,
      sellerName: sellerName,
      subtotal: subtotal,
      discountTotal: safeDiscount,
      netTotal: netTotal,
      amountPaid: amountPaid,
      cashAmount: cashAmount,
      transferAmount: transferAmount,
      cardAmount: cardAmount,
      status: 'completed',
      items: items.map((i) => i.toSaleItemMap()).toList(),
      payments: payments.map((p) => p.toMap()).toList(),
      financialsSynced: isOwner,
      customerId: customerId,
      customerName: customerName,
      createdAt: now,
    );
  }

  /// Edición financiera de una venta histórica + su `sale_financials` (SOLO DUEÑO).
  Future<void> updateSaleAndFinancials({
    required String saleId,
    required String saleNumber,
    required int subtotal,
    required int discountTotal,
    required int cashAmount,
    required int transferAmount,
    required int cardAmount,
    required int totalCost,
    required String status,
    required String notes,
    required String performedByUid,
    required bool hasExistingFinancialDoc,
    DateTime? originalSaleDate,
  }) async {
    final safeSubtotal = subtotal < 0 ? 0 : subtotal;
    final safeDiscount = discountTotal.clamp(0, safeSubtotal);
    final netTotal = safeSubtotal - safeDiscount;

    final safeCash = cashAmount < 0 ? 0 : cashAmount;
    final safeTransfer = transferAmount < 0 ? 0 : transferAmount;
    final safeCard = cardAmount < 0 ? 0 : cardAmount;
    final amountPaid = safeCash + safeTransfer + safeCard;
    final changeGiven = (amountPaid - netTotal).clamp(0, 100000000);

    final safeCost = totalCost < 0 ? 0 : totalCost;
    final grossProfit = netTotal - safeCost;
    final marginPercent = netTotal > 0 ? (grossProfit / netTotal) * 100.0 : 0.0;

    final payments = <Map<String, dynamic>>[
      if (safeCash > 0)
        const SalePaymentEntry(method: 'cash', label: 'Efectivo', amount: 0)
            .toMap()
          ..['amount'] = safeCash,
      if (safeTransfer > 0)
        const SalePaymentEntry(
          method: 'transfer',
          label: 'Transferencia / Nequi',
          amount: 0,
        ).toMap()
          ..['amount'] = safeTransfer,
      if (safeCard > 0)
        const SalePaymentEntry(method: 'card', label: 'Tarjeta', amount: 0)
            .toMap()
          ..['amount'] = safeCard,
    ];
    final paymentMethod = payments.length > 1
        ? 'mixed'
        : (payments.isNotEmpty ? payments.first['method'] as String : 'cash');

    final batch = _firestore.batch();
    batch.update(_salesCol.doc(saleId), {
      'subtotal': safeSubtotal,
      'discountTotal': safeDiscount,
      'netTotal': netTotal,
      'amountPaid': amountPaid,
      'changeGiven': changeGiven,
      'cashAmount': safeCash,
      'transferAmount': safeTransfer,
      'cardAmount': safeCard,
      'paymentMethod': paymentMethod,
      'payments': payments,
      'status': status,
      'notes': notes.trim(),
      'financialsSynced': true,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (hasExistingFinancialDoc) {
      batch.update(_saleFinancialsCol.doc(saleId), {
        'netRevenue': netTotal,
        'totalCost': safeCost,
        'grossProfit': grossProfit,
        'marginPercent': marginPercent,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      batch.set(_saleFinancialsCol.doc(saleId), {
        'saleId': saleId,
        'netRevenue': netTotal,
        'totalCost': safeCost,
        'grossProfit': grossProfit,
        'marginPercent': marginPercent,
        'saleDate': originalSaleDate != null
            ? Timestamp.fromDate(originalSaleDate)
            : FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    batch.set(_auditLogsCol.doc(), {
      'action': 'edit_sale_financial',
      'performedByUid': performedByUid,
      'entityType': 'sale',
      'entityId': saleId,
      'summary':
          'Venta $saleNumber editada (Neto: $netTotal, CMV: $safeCost)',
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  /// Elimina una venta y su documento financiero asociado (SOLO DUEÑO).
  Future<void> deleteSaleAndFinancials({
    required String saleId,
    required String saleNumber,
    required String performedByUid,
  }) async {
    final batch = _firestore.batch();
    batch.delete(_salesCol.doc(saleId));
    batch.delete(_saleFinancialsCol.doc(saleId));
    batch.set(_auditLogsCol.doc(), {
      'action': 'delete_sale',
      'performedByUid': performedByUid,
      'entityType': 'sale',
      'entityId': saleId,
      'summary': 'Venta $saleNumber eliminada por dueño',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}
