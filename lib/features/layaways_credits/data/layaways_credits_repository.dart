import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../auth/application/auth_providers.dart';

/// Apartado con reserva real de stock (`layaways/{layawayId}`).
class LayawayRecord {
  const LayawayRecord({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.status,
    required this.items,
    required this.payments,
    this.notes = '',
    this.dueDate,
    this.createdAt,
  });

  final String id;
  final String customerId;
  final String customerName;
  final int totalAmount;
  final int paidAmount;
  final int remainingAmount;
  final String status; // 'active' | 'completed' | 'cancelled' | 'expired'
  final List<Map<String, dynamic>> items;
  final List<Map<String, dynamic>> payments;
  final String notes;
  final DateTime? dueDate;
  final DateTime? createdAt;

  bool get isOverdue =>
      status == 'active' && dueDate != null && DateTime.now().isAfter(dueDate!);

  factory LayawayRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return LayawayRecord(
      id: doc.id,
      customerId: (d['customerId'] as String?) ?? '',
      customerName: (d['customerName'] as String?) ?? '',
      totalAmount: (d['totalAmount'] as num?)?.toInt() ?? 0,
      paidAmount: (d['paidAmount'] as num?)?.toInt() ?? 0,
      remainingAmount: (d['remainingAmount'] as num?)?.toInt() ?? 0,
      status: (d['status'] as String?) ?? 'active',
      items: (d['items'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      payments: (d['payments'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      notes: (d['notes'] as String?) ?? '',
      dueDate: (d['dueDate'] as Timestamp?)?.toDate(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Crédito / Cartera en `credits/{creditId}`.
class CreditRecord {
  const CreditRecord({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.status,
    required this.payments,
    this.notes = '',
    this.dueDate,
    this.createdAt,
  });

  final String id;
  final String customerId;
  final String customerName;
  final int totalAmount;
  final int paidAmount;
  final int remainingAmount;
  final String status; // 'active' | 'paid' | 'overdue' | 'cancelled'
  final List<Map<String, dynamic>> payments;
  final String notes;
  final DateTime? dueDate;
  final DateTime? createdAt;

  bool get isOverdue =>
      status == 'active' && dueDate != null && DateTime.now().isAfter(dueDate!);

  factory CreditRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return CreditRecord(
      id: doc.id,
      customerId: (d['customerId'] as String?) ?? '',
      customerName: (d['customerName'] as String?) ?? '',
      totalAmount: (d['totalAmount'] as num?)?.toInt() ?? 0,
      paidAmount: (d['paidAmount'] as num?)?.toInt() ?? 0,
      remainingAmount: (d['remainingAmount'] as num?)?.toInt() ?? 0,
      status: (d['status'] as String?) ?? 'active',
      payments: (d['payments'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      notes: (d['notes'] as String?) ?? '',
      dueDate: (d['dueDate'] as Timestamp?)?.toDate(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class LayawaysCreditsRepository {
  LayawaysCreditsRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  static const _uuid = Uuid();

  CollectionReference<Map<String, dynamic>> get _layawaysCol =>
      _firestore.collection('layaways');
  CollectionReference<Map<String, dynamic>> get _creditsCol =>
      _firestore.collection('credits');
  CollectionReference<Map<String, dynamic>> get _productsCol =>
      _firestore.collection('products');
  CollectionReference<Map<String, dynamic>> get _movementsCol =>
      _firestore.collection('inventory_movements');
  CollectionReference<Map<String, dynamic>> get _auditLogsCol =>
      _firestore.collection('audit_logs');

  Stream<List<LayawayRecord>> watchLayaways() {
    return _layawaysCol
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map(LayawayRecord.fromFirestore).toList());
  }

  Stream<List<CreditRecord>> watchCredits() {
    return _creditsCol
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map(CreditRecord.fromFirestore).toList());
  }

  /// Crea un apartado reservando el stock en Firestore (`reservedStock += qty`)
  /// para impedir que esa talla se venda dos veces.
  Future<void> createLayaway({
    required String customerId,
    required String customerName,
    required String productId,
    required String variantId,
    required String sku,
    required String itemLabel,
    required int quantity,
    required int totalAmount,
    required int initialDeposit,
    required DateTime dueDate,
    required String createdByUid,
  }) async {
    if (quantity <= 0 || totalAmount <= 0) {
      throw ArgumentError('Cantidad y valor deben ser mayores a 0.');
    }
    final safeDeposit = initialDeposit.clamp(0, totalAmount);
    final prodRef = _productsCol.doc(productId);
    final varRef = prodRef.collection('variants').doc(variantId);
    final layawayRef = _layawaysCol.doc();

    await _firestore.runTransaction((tx) async {
      final pSnap = await tx.get(prodRef);
      final vSnap = await tx.get(varRef);
      if (!pSnap.exists || !vSnap.exists) {
        throw StateError('Producto o variante no encontrados.');
      }

      final vStock = (vSnap.data()!['stock'] as num?)?.toInt() ?? 0;
      final vRes = (vSnap.data()!['reservedStock'] as num?)?.toInt() ?? 0;
      if (vStock - vRes < quantity) {
        throw StateError('No hay suficiente stock disponible para apartar.');
      }

      final pRes = (pSnap.data()!['reservedStock'] as num?)?.toInt() ?? 0;

      tx.update(varRef, {
        'reservedStock': vRes + quantity,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.update(prodRef, {
        'reservedStock': pRes + quantity,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.set(layawayRef, {
        'customerId': customerId,
        'customerName': customerName,
        'totalAmount': totalAmount,
        'paidAmount': safeDeposit,
        'remainingAmount': totalAmount - safeDeposit,
        'status': 'active',
        'createdByUid': createdByUid,
        'dueDate': Timestamp.fromDate(dueDate),
        'items': [
          {
            'productId': productId,
            'variantId': variantId,
            'sku': sku,
            'label': itemLabel,
            'qty': quantity,
          }
        ],
        'payments': safeDeposit > 0
            ? [
                {
                  'amount': safeDeposit,
                  'method': 'cash',
                  'date': Timestamp.now(),
                  'receivedByUid': createdByUid,
                }
              ]
            : const [],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Registra un abono a un apartado. Si completa el saldo, entrega la prenda
  /// descontando `stock` y `reservedStock` y registra movimiento inmutable.
  Future<void> addLayawayPayment({
    required LayawayRecord layaway,
    required int amount,
    required String method,
    required String performedByUid,
    required String performedByName,
  }) async {
    if (amount <= 0 || layaway.status != 'active') return;

    final layawayRef = _layawaysCol.doc(layaway.id);
    final newPaid = (layaway.paidAmount + amount).clamp(0, layaway.totalAmount);
    final newRemaining = layaway.totalAmount - newPaid;
    final completes = newRemaining == 0;

    final firstItem = layaway.items.isNotEmpty ? layaway.items.first : null;
    final prodId = firstItem?['productId'] as String?;
    final varId = firstItem?['variantId'] as String?;
    final qty = (firstItem?['qty'] as num?)?.toInt() ?? 1;
    final sku = (firstItem?['sku'] as String?) ?? '';

    await _firestore.runTransaction((tx) async {
      DocumentSnapshot<Map<String, dynamic>>? pSnap;
      DocumentSnapshot<Map<String, dynamic>>? vSnap;
      if (completes && prodId != null && varId != null) {
        pSnap = await tx.get(_productsCol.doc(prodId));
        vSnap = await tx.get(
          _productsCol.doc(prodId).collection('variants').doc(varId),
        );
      }

      final updatedPayments = [
        ...layaway.payments,
        {
          'amount': amount,
          'method': method,
          'date': Timestamp.now(),
          'receivedByUid': performedByUid,
        }
      ];

      tx.update(layawayRef, {
        'paidAmount': newPaid,
        'remainingAmount': newRemaining,
        'status': completes ? 'completed' : 'active',
        'payments': updatedPayments,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (completes && pSnap != null && vSnap != null && vSnap.exists) {
        final vStock = (vSnap.data()!['stock'] as num?)?.toInt() ?? 0;
        final vRes = (vSnap.data()!['reservedStock'] as num?)?.toInt() ?? 0;
        final pTotal = (pSnap.data()!['totalStock'] as num?)?.toInt() ?? 0;
        final pRes = (pSnap.data()!['reservedStock'] as num?)?.toInt() ?? 0;

        final nextStock = (vStock - qty).clamp(0, 100000000);
        tx.update(_productsCol.doc(prodId!).collection('variants').doc(varId!), {
          'stock': nextStock,
          'reservedStock': (vRes - qty).clamp(0, nextStock),
          'status': nextStock <= 0 ? 'out_of_stock' : 'active',
          'updatedAt': FieldValue.serverTimestamp(),
        });
        final nextTotal = (pTotal - qty).clamp(0, 100000000);
        tx.update(_productsCol.doc(prodId), {
          'totalStock': nextTotal,
          'reservedStock': (pRes - qty).clamp(0, nextTotal),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        tx.set(_movementsCol.doc(_uuid.v4()), {
          'productId': prodId,
          'variantId': varId,
          'type': 'sale',
          'performedByUid': performedByUid,
          'performedByName': performedByName,
          'quantityDelta': -qty,
          'quantity': qty,
          'previousStock': vStock,
          'newStock': nextStock,
          'sku': sku,
          'referenceId': layaway.id,
          'referenceType': 'layaway',
          'reason': 'Apartado completado (${layaway.customerName})',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  /// Cancela un apartado activo y libera el stock reservado.
  Future<void> cancelLayaway(LayawayRecord layaway) async {
    if (layaway.status != 'active') return;
    final firstItem = layaway.items.isNotEmpty ? layaway.items.first : null;
    final prodId = firstItem?['productId'] as String?;
    final varId = firstItem?['variantId'] as String?;
    final qty = (firstItem?['qty'] as num?)?.toInt() ?? 1;

    await _firestore.runTransaction((tx) async {
      DocumentSnapshot<Map<String, dynamic>>? pSnap;
      DocumentSnapshot<Map<String, dynamic>>? vSnap;
      if (prodId != null && varId != null) {
        pSnap = await tx.get(_productsCol.doc(prodId));
        vSnap = await tx.get(
          _productsCol.doc(prodId).collection('variants').doc(varId),
        );
      }

      tx.update(_layawaysCol.doc(layaway.id), {
        'status': 'cancelled',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (pSnap != null && vSnap != null && vSnap.exists) {
        final vRes = (vSnap.data()!['reservedStock'] as num?)?.toInt() ?? 0;
        final pRes = (pSnap.data()!['reservedStock'] as num?)?.toInt() ?? 0;
        tx.update(_productsCol.doc(prodId!).collection('variants').doc(varId!), {
          'reservedStock': (vRes - qty).clamp(0, 100000000),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(_productsCol.doc(prodId), {
          'reservedStock': (pRes - qty).clamp(0, 100000000),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  Future<void> createCredit({
    required String customerId,
    required String customerName,
    required int totalAmount,
    required int initialPayment,
    required DateTime dueDate,
    required String createdByUid,
    String notes = '',
  }) async {
    final safePaid = initialPayment.clamp(0, totalAmount);
    await _creditsCol.add({
      'customerId': customerId,
      'customerName': customerName,
      'totalAmount': totalAmount,
      'paidAmount': safePaid,
      'remainingAmount': totalAmount - safePaid,
      'status': safePaid >= totalAmount ? 'paid' : 'active',
      'createdByUid': createdByUid,
      'notes': notes.trim(),
      'dueDate': Timestamp.fromDate(dueDate),
      'payments': safePaid > 0
          ? [
              {
                'amount': safePaid,
                'method': 'cash',
                'date': Timestamp.now(),
                'receivedByUid': createdByUid,
              }
            ]
          : const [],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> addCreditPayment({
    required CreditRecord credit,
    required int amount,
    required String method,
    required String receivedByUid,
  }) async {
    if (amount <= 0 || credit.status == 'paid') return;
    final newPaid = (credit.paidAmount + amount).clamp(0, credit.totalAmount);
    final newRem = credit.totalAmount - newPaid;
    await _creditsCol.doc(credit.id).update({
      'paidAmount': newPaid,
      'remainingAmount': newRem,
      'status': newRem == 0 ? 'paid' : 'active',
      'payments': [
        ...credit.payments,
        {
          'amount': amount,
          'method': method,
          'date': Timestamp.now(),
          'receivedByUid': receivedByUid,
        }
      ],
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Edita montos, estado o notas de un apartado (SOLO DUEÑO).
  Future<void> updateLayaway({
    required String layawayId,
    required int totalAmount,
    required int paidAmount,
    required String status,
    required String notes,
    required String performedByUid,
  }) async {
    final safeTotal = totalAmount < 0 ? 0 : totalAmount;
    final safePaid = paidAmount.clamp(0, safeTotal);
    final remaining = safeTotal - safePaid;

    final batch = _firestore.batch();
    batch.update(_layawaysCol.doc(layawayId), {
      'totalAmount': safeTotal,
      'paidAmount': safePaid,
      'remainingAmount': remaining,
      'status': status,
      'notes': notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_auditLogsCol.doc(), {
      'action': 'edit_layaway',
      'performedByUid': performedByUid,
      'entityType': 'layaway',
      'entityId': layawayId,
      'summary':
          'Apartado editado (Total: $safeTotal, Abonado: $safePaid, Saldo: $remaining)',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Elimina un apartado liberando stock reservado si estaba activo (SOLO DUEÑO).
  Future<void> deleteLayaway({
    required LayawayRecord layaway,
    required String performedByUid,
  }) async {
    final firstItem = layaway.items.isNotEmpty ? layaway.items.first : null;
    final prodId = firstItem?['productId'] as String?;
    final varId = firstItem?['variantId'] as String?;
    final qty = (firstItem?['qty'] as num?)?.toInt() ?? 1;

    await _firestore.runTransaction((tx) async {
      DocumentSnapshot<Map<String, dynamic>>? pSnap;
      DocumentSnapshot<Map<String, dynamic>>? vSnap;
      if (layaway.status == 'active' &&
          prodId != null &&
          prodId.isNotEmpty &&
          varId != null &&
          varId.isNotEmpty) {
        pSnap = await tx.get(_productsCol.doc(prodId));
        vSnap = await tx.get(
          _productsCol.doc(prodId).collection('variants').doc(varId),
        );
      }

      if (pSnap != null && pSnap.exists && vSnap != null && vSnap.exists) {
        final vRes = (vSnap.data()!['reservedStock'] as num?)?.toInt() ?? 0;
        final pRes = (pSnap.data()!['reservedStock'] as num?)?.toInt() ?? 0;
        tx.update(_productsCol.doc(prodId!).collection('variants').doc(varId!), {
          'reservedStock': (vRes - qty).clamp(0, 100000000),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        tx.update(_productsCol.doc(prodId), {
          'reservedStock': (pRes - qty).clamp(0, 100000000),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      tx.delete(_layawaysCol.doc(layaway.id));
      tx.set(_auditLogsCol.doc(), {
        'action': 'delete_layaway',
        'performedByUid': performedByUid,
        'entityType': 'layaway',
        'entityId': layaway.id,
        'summary': 'Apartado de ${layaway.customerName} eliminado por dueño',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Edita montos, estado o notas de un crédito (SOLO DUEÑO).
  Future<void> updateCredit({
    required String creditId,
    required int totalAmount,
    required int paidAmount,
    required String status,
    required String notes,
    required String performedByUid,
  }) async {
    final safeTotal = totalAmount < 0 ? 0 : totalAmount;
    final safePaid = paidAmount.clamp(0, safeTotal);
    final remaining = safeTotal - safePaid;

    final batch = _firestore.batch();
    batch.update(_creditsCol.doc(creditId), {
      'totalAmount': safeTotal,
      'paidAmount': safePaid,
      'remainingAmount': remaining,
      'status': status,
      'notes': notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_auditLogsCol.doc(), {
      'action': 'edit_credit',
      'performedByUid': performedByUid,
      'entityType': 'credit',
      'entityId': creditId,
      'summary':
          'Crédito editado (Total: $safeTotal, Pagado: $safePaid, Saldo: $remaining)',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Elimina un crédito histórico (SOLO DUEÑO).
  Future<void> deleteCredit({
    required String creditId,
    required String performedByUid,
  }) async {
    final batch = _firestore.batch();
    batch.delete(_creditsCol.doc(creditId));
    batch.set(_auditLogsCol.doc(), {
      'action': 'delete_credit',
      'performedByUid': performedByUid,
      'entityType': 'credit',
      'entityId': creditId,
      'summary': 'Crédito eliminado por dueño',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}

final layawaysCreditsRepositoryProvider = Provider<LayawaysCreditsRepository>(
  (ref) => LayawaysCreditsRepository(),
);

final layawaysStreamProvider = StreamProvider<List<LayawayRecord>>((ref) {
  final fbUser = ref.watch(firebaseAuthUserProvider).asData?.value;
  if (fbUser == null) return Stream.value(const []);
  return ref.watch(layawaysCreditsRepositoryProvider).watchLayaways();
});

final creditsStreamProvider = StreamProvider<List<CreditRecord>>((ref) {
  final fbUser = ref.watch(firebaseAuthUserProvider).asData?.value;
  if (fbUser == null) return Stream.value(const []);
  return ref.watch(layawaysCreditsRepositoryProvider).watchCredits();
});
