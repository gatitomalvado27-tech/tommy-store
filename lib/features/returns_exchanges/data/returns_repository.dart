import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../auth/application/auth_providers.dart';

/// Registro inmutable de cambio o devolución en `returns_exchanges/{docId}`.
class ReturnExchangeRecord {
  const ReturnExchangeRecord({
    required this.id,
    required this.saleId,
    required this.type,
    required this.performedByUid,
    required this.performedByName,
    required this.refundAmount,
    required this.differenceAmount,
    required this.reason,
    required this.returnedItems,
    required this.exchangedItems,
    this.createdAt,
  });

  final String id;
  final String saleId;
  final String type; // 'return' | 'exchange' | 'partial_return'
  final String performedByUid;
  final String performedByName;
  final int refundAmount;
  final int differenceAmount;
  final String reason;
  final List<Map<String, dynamic>> returnedItems;
  final List<Map<String, dynamic>> exchangedItems;
  final DateTime? createdAt;

  factory ReturnExchangeRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return ReturnExchangeRecord(
      id: doc.id,
      saleId: (d['saleId'] as String?) ?? '',
      type: (d['type'] as String?) ?? 'return',
      performedByUid: (d['performedByUid'] as String?) ?? '',
      performedByName: (d['performedByName'] as String?) ?? '',
      refundAmount: (d['refundAmount'] as num?)?.toInt() ?? 0,
      differenceAmount: (d['differenceAmount'] as num?)?.toInt() ?? 0,
      reason: (d['reason'] as String?) ?? '',
      returnedItems: (d['returnedItems'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      exchangedItems: (d['exchangedItems'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class ReturnsRepository {
  ReturnsRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  static const _uuid = Uuid();

  CollectionReference<Map<String, dynamic>> get _returnsCol =>
      _firestore.collection('returns_exchanges');
  CollectionReference<Map<String, dynamic>> get _salesCol =>
      _firestore.collection('sales');
  CollectionReference<Map<String, dynamic>> get _productsCol =>
      _firestore.collection('products');
  CollectionReference<Map<String, dynamic>> get _movementsCol =>
      _firestore.collection('inventory_movements');
  CollectionReference<Map<String, dynamic>> get _auditLogsCol =>
      _firestore.collection('audit_logs');

  Stream<List<ReturnExchangeRecord>> watchReturns() {
    return _returnsCol
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map(
          (snap) => snap.docs.map(ReturnExchangeRecord.fromFirestore).toList(),
        );
  }

  /// Procesa una devolución o cambio de talla atómicamente SIN alterar ni borrar
  /// la venta original (solo actualiza `status` a `partially_returned` / `returned`).
  Future<void> processReturnOrExchange({
    required String saleId,
    required String saleNumber,
    required String returnedProductId,
    required String returnedVariantId,
    required String returnedSku,
    required String returnedItemLabel,
    required int returnedUnitPrice,
    required int quantity,
    required bool isResellable,
    required String reason,
    required String performedByUid,
    required String performedByName,
    // Opcional si es cambio de talla / prenda
    String? replacementProductId,
    String? replacementVariantId,
    String? replacementSku,
    String? replacementItemLabel,
    int? replacementUnitPrice,
  }) async {
    final isExchange = replacementProductId != null &&
        replacementVariantId != null &&
        replacementUnitPrice != null;

    final saleRef = _salesCol.doc(saleId);
    final retProdRef = _productsCol.doc(returnedProductId);
    final retVarRef = retProdRef.collection('variants').doc(returnedVariantId);
    final returnDocRef = _returnsCol.doc();

    final sameProduct =
        isExchange && replacementProductId == returnedProductId;
    final repProdRef =
        isExchange ? _productsCol.doc(replacementProductId) : null;
    final repVarRef = isExchange
        ? repProdRef!.collection('variants').doc(replacementVariantId)
        : null;

    await _firestore.runTransaction((tx) async {
      // 1. TODAS LAS LECTURAS PRIMERO
      final saleSnap = await tx.get(saleRef);
      if (!saleSnap.exists) throw StateError('Venta original no encontrada.');

      final retProdSnap = await tx.get(retProdRef);
      final retVarSnap = await tx.get(retVarRef);
      if (!retProdSnap.exists || !retVarSnap.exists) {
        throw StateError('Producto o variante devuelta no encontrada.');
      }

      DocumentSnapshot<Map<String, dynamic>>? repProdSnap;
      DocumentSnapshot<Map<String, dynamic>>? repVarSnap;
      if (isExchange) {
        repProdSnap = sameProduct ? retProdSnap : await tx.get(repProdRef!);
        repVarSnap = await tx.get(repVarRef!);
        if (!repProdSnap.exists || !repVarSnap.exists) {
          throw StateError('Variante de reemplazo no encontrada.');
        }
        final repStock = (repVarSnap.data()!['stock'] as num?)?.toInt() ?? 0;
        final repRes =
            (repVarSnap.data()!['reservedStock'] as num?)?.toInt() ?? 0;
        if (repStock - repRes < quantity) {
          throw StateError(
            'Stock insuficiente para entregar el cambio ($replacementItemLabel).',
          );
        }
      }

      // 2. ESCRITURAS ATÓMICAS
      final retCurStock = (retVarSnap.data()!['stock'] as num?)?.toInt() ?? 0;
      final retCurTotal =
          (retProdSnap.data()!['totalStock'] as num?)?.toInt() ?? 0;

      // Devolución al inventario solo si está en buen estado (resellable)
      if (isResellable) {
        final nextRetStock = retCurStock + quantity;
        tx.update(retVarRef, {
          'stock': nextRetStock,
          'status': 'active',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        if (!sameProduct) {
          tx.update(retProdRef, {
            'totalStock': retCurTotal + quantity,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }

      tx.set(_movementsCol.doc(_uuid.v4()), {
        'productId': returnedProductId,
        'variantId': returnedVariantId,
        'type': isResellable ? 'return' : 'damage',
        'performedByUid': performedByUid,
        'performedByName': performedByName,
        'quantityDelta': isResellable ? quantity : 0,
        'quantity': quantity,
        'previousStock': retCurStock,
        'newStock': isResellable ? retCurStock + quantity : retCurStock,
        'sku': returnedSku,
        'referenceId': returnDocRef.id,
        'referenceType': isExchange ? 'exchange' : 'return',
        'reason':
            '${isResellable ? 'Devolución apta' : 'Devolución dañada'} ($saleNumber): $reason',
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Si es cambio, descontar la nueva variante
      if (isExchange) {
        final repCurStock = (repVarSnap!.data()!['stock'] as num?)?.toInt() ?? 0;
        final repNextStock = repCurStock - quantity;
        tx.update(repVarRef!, {
          'stock': repNextStock,
          'status': repNextStock <= 0 ? 'out_of_stock' : 'active',
          'updatedAt': FieldValue.serverTimestamp(),
        });

        if (sameProduct) {
          // Si devuelve buen estado y saca otra talla del mismo producto, totalStock neto = +0;
          // si devolvió dañada y saca otra talla, totalStock neto = -quantity.
          final netDelta = isResellable ? 0 : -quantity;
          if (netDelta != 0) {
            tx.update(retProdRef, {
              'totalStock': (retCurTotal + netDelta).clamp(0, 100000000),
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
        } else {
          final repCurTotal =
              (repProdSnap!.data()!['totalStock'] as num?)?.toInt() ?? 0;
          tx.update(repProdRef!, {
            'totalStock': (repCurTotal - quantity).clamp(0, 100000000),
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }

        tx.set(_movementsCol.doc(_uuid.v4()), {
          'productId': replacementProductId,
          'variantId': replacementVariantId,
          'type': 'exchange',
          'performedByUid': performedByUid,
          'performedByName': performedByName,
          'quantityDelta': -quantity,
          'quantity': quantity,
          'previousStock': repCurStock,
          'newStock': repNextStock,
          'sku': replacementSku ?? '',
          'referenceId': returnDocRef.id,
          'referenceType': 'exchange',
          'reason': 'Entrega por cambio ($saleNumber): $reason',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      // Actualizar únicamente el estado de la venta original (nunca borrarla)
      tx.update(saleRef, {
        'status': 'partially_returned',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final returnedTotal = returnedUnitPrice * quantity;
      final replacementTotal =
          isExchange ? replacementUnitPrice * quantity : 0;
      final diff = isExchange ? (replacementTotal - returnedTotal) : 0;
      final refund = isExchange
          ? (diff < 0 ? diff.abs() : 0)
          : returnedTotal;

      tx.set(returnDocRef, {
        'saleId': saleId,
        'type': isExchange ? 'exchange' : 'return',
        'performedByUid': performedByUid,
        'performedByName': performedByName,
        'refundAmount': refund,
        'differenceAmount': diff,
        'reason': reason.trim().isEmpty ? 'Cambio / devolución' : reason.trim(),
        'returnedItems': [
          {
            'productId': returnedProductId,
            'variantId': returnedVariantId,
            'label': returnedItemLabel,
            'qty': quantity,
            'condition': isResellable ? 'resellable' : 'damaged',
            'unitPrice': returnedUnitPrice,
          }
        ],
        'exchangedItems': isExchange
            ? [
                {
                  'productId': replacementProductId,
                  'variantId': replacementVariantId,
                  'label': replacementItemLabel ?? '',
                  'qty': quantity,
                  'unitPrice': replacementUnitPrice,
                }
              ]
            : const [],
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Edita montos o motivo de un cambio o devolución (SOLO DUEÑO).
  Future<void> updateReturnExchange({
    required String docId,
    required int refundAmount,
    required int differenceAmount,
    required String reason,
    required String performedByUid,
  }) async {
    final safeRefund = refundAmount < 0 ? 0 : refundAmount;
    final batch = _firestore.batch();
    batch.update(_returnsCol.doc(docId), {
      'refundAmount': safeRefund,
      'differenceAmount': differenceAmount,
      'reason': reason.trim().isEmpty ? 'Cambio / devolución' : reason.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_auditLogsCol.doc(), {
      'action': 'edit_return_exchange',
      'performedByUid': performedByUid,
      'entityType': 'return_exchange',
      'entityId': docId,
      'summary':
          'Devolución/cambio editado (Reembolso: $safeRefund, Dif: $differenceAmount)',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Elimina un registro de cambio o devolución (SOLO DUEÑO).
  Future<void> deleteReturnExchange({
    required String docId,
    required String performedByUid,
  }) async {
    final batch = _firestore.batch();
    batch.delete(_returnsCol.doc(docId));
    batch.set(_auditLogsCol.doc(), {
      'action': 'delete_return_exchange',
      'performedByUid': performedByUid,
      'entityType': 'return_exchange',
      'entityId': docId,
      'summary': 'Devolución/cambio eliminado por dueño',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}

final returnsRepositoryProvider = Provider<ReturnsRepository>(
  (ref) => ReturnsRepository(),
);

final returnsStreamProvider = StreamProvider<List<ReturnExchangeRecord>>((ref) {
  final fbUser = ref.watch(firebaseAuthUserProvider).asData?.value;
  if (fbUser == null) return Stream.value(const []);
  return ref.watch(returnsRepositoryProvider).watchReturns();
});
