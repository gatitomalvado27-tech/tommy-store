import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../inventory/domain/product_models.dart';

/// Categorías estándar de gastos operativos de la tienda.
const expenseCategories = <String>[
  'Arriendo',
  'Servicios públicos',
  'Internet',
  'Transporte',
  'Bolsas y empaques',
  'Sueldos',
  'Publicidad',
  'Mantenimiento',
  'Comisiones',
  'Intereses',
  'Otros',
];

/// Gasto operativo en `expenses/{expenseId}` (EXCLUSIVO DUEÑO).
class ExpenseRecord {
  const ExpenseRecord({
    required this.id,
    required this.category,
    required this.amount,
    required this.description,
    required this.paymentMethod,
    this.notes = '',
    this.date,
    this.createdAt,
  });

  final String id;
  final String category;
  final int amount;
  final String description;
  final String paymentMethod; // 'cash' | 'transfer' | 'card'
  final String notes;
  final DateTime? date;
  final DateTime? createdAt;

  bool get isPaidFromCash => paymentMethod == 'cash';

  factory ExpenseRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return ExpenseRecord(
      id: doc.id,
      category: (d['category'] as String?) ?? 'Otros',
      amount: (d['amount'] as num?)?.toInt() ?? 0,
      description: (d['description'] as String?) ?? '',
      paymentMethod: (d['paymentMethod'] as String?) ?? 'cash',
      notes: (d['notes'] as String?) ?? '',
      date: (d['date'] as Timestamp?)?.toDate() ??
          (d['createdAt'] as Timestamp?)?.toDate(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Detalle financiero privado de una venta (`sale_financials/{saleId}`, SOLO DUEÑO).
class SaleFinancialRecord {
  const SaleFinancialRecord({
    required this.saleId,
    required this.netRevenue,
    required this.totalCost,
    required this.grossProfit,
    required this.marginPercent,
    this.saleDate,
  });

  final String saleId;
  final int netRevenue;
  final int totalCost;
  final int grossProfit;
  final double marginPercent;
  final DateTime? saleDate;

  factory SaleFinancialRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return SaleFinancialRecord(
      saleId: (d['saleId'] as String?) ?? doc.id,
      netRevenue: (d['netRevenue'] as num?)?.toInt() ?? 0,
      totalCost: (d['totalCost'] as num?)?.toInt() ?? 0,
      grossProfit: (d['grossProfit'] as num?)?.toInt() ?? 0,
      marginPercent: (d['marginPercent'] as num?)?.toDouble() ?? 0.0,
      saleDate: (d['saleDate'] as Timestamp?)?.toDate() ??
          (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

/// Sesión de apertura y cierre de caja (`cash_sessions/{sessionId}`).
class CashSessionRecord {
  const CashSessionRecord({
    required this.id,
    required this.openedByUid,
    required this.openedByName,
    required this.status,
    required this.openingBalance,
    required this.openedAt,
    this.closedAt,
    this.closedByName,
    this.expectedBalance = 0,
    this.actualBalance,
    this.difference,
    this.cashSalesTotal = 0,
    this.transferSalesTotal = 0,
    this.cardSalesTotal = 0,
    this.expensesTotal = 0,
    this.notes = '',
  });

  final String id;
  final String openedByUid;
  final String openedByName;
  final String status; // 'open' | 'closed'
  final int openingBalance;
  final DateTime openedAt;
  final DateTime? closedAt;
  final String? closedByName;
  final int expectedBalance;
  final int? actualBalance;
  final int? difference;
  final int cashSalesTotal;
  final int transferSalesTotal;
  final int cardSalesTotal;
  final int expensesTotal;
  final String notes;

  bool get isOpen => status == 'open';

  factory CashSessionRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return CashSessionRecord(
      id: doc.id,
      openedByUid: (d['openedByUid'] as String?) ?? '',
      openedByName: (d['openedByName'] as String?) ?? '',
      status: (d['status'] as String?) ?? 'closed',
      openingBalance: (d['openingBalance'] as num?)?.toInt() ?? 0,
      openedAt: (d['openedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      closedAt: (d['closedAt'] as Timestamp?)?.toDate(),
      closedByName: d['closedByName'] as String?,
      expectedBalance: (d['expectedBalance'] as num?)?.toInt() ?? 0,
      actualBalance: (d['actualBalance'] as num?)?.toInt(),
      difference: (d['difference'] as num?)?.toInt(),
      cashSalesTotal: (d['cashSalesTotal'] as num?)?.toInt() ?? 0,
      transferSalesTotal: (d['transferSalesTotal'] as num?)?.toInt() ?? 0,
      cardSalesTotal: (d['cardSalesTotal'] as num?)?.toInt() ?? 0,
      expensesTotal: (d['expensesTotal'] as num?)?.toInt() ?? 0,
      notes: (d['notes'] as String?) ?? '',
    );
  }
}

class AccountingRepository {
  AccountingRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _expensesCol =>
      _firestore.collection('expenses');
  CollectionReference<Map<String, dynamic>> get _saleFinancialsCol =>
      _firestore.collection('sale_financials');
  CollectionReference<Map<String, dynamic>> get _variantCostsCol =>
      _firestore.collection('variant_costs');
  CollectionReference<Map<String, dynamic>> get _cashSessionsCol =>
      _firestore.collection('cash_sessions');
  CollectionReference<Map<String, dynamic>> get _salesCol =>
      _firestore.collection('sales');
  CollectionReference<Map<String, dynamic>> get _auditLogsCol =>
      _firestore.collection('audit_logs');

  Stream<List<ExpenseRecord>> watchExpenses() {
    return _expensesCol
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((snap) => snap.docs.map(ExpenseRecord.fromFirestore).toList());
  }

  Stream<List<SaleFinancialRecord>> watchSaleFinancials() {
    return _saleFinancialsCol
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map(
          (snap) => snap.docs.map(SaleFinancialRecord.fromFirestore).toList(),
        );
  }

  Stream<List<VariantCost>> watchAllVariantCosts() {
    return _variantCostsCol
        .snapshots()
        .map((snap) => snap.docs.map(VariantCost.fromFirestore).toList());
  }

  Stream<List<CashSessionRecord>> watchCashSessions() {
    return _cashSessionsCol
        .orderBy('openedAt', descending: true)
        .limit(30)
        .snapshots()
        .map((snap) => snap.docs.map(CashSessionRecord.fromFirestore).toList());
  }

  Future<void> createExpense({
    required String category,
    required int amount,
    required String description,
    required String paymentMethod,
    String notes = '',
  }) {
    return _expensesCol.add({
      'category': category,
      'amount': amount,
      'description': description.trim(),
      'paymentMethod': paymentMethod,
      'notes': notes.trim(),
      'date': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateExpense({
    required String expenseId,
    required String category,
    required int amount,
    required String description,
    required String paymentMethod,
    String notes = '',
    String? performedByUid,
  }) async {
    final batch = _firestore.batch();
    batch.update(_expensesCol.doc(expenseId), {
      'category': category,
      'amount': amount,
      'description': description.trim(),
      'paymentMethod': paymentMethod,
      'notes': notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (performedByUid != null && performedByUid.isNotEmpty) {
      batch.set(_auditLogsCol.doc(), {
        'action': 'edit_expense',
        'performedByUid': performedByUid,
        'entityType': 'expense',
        'entityId': expenseId,
        'summary': 'Gasto "$category" editado a $amount COP',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<void> deleteExpense(
    String expenseId, {
    String? performedByUid,
  }) async {
    final batch = _firestore.batch();
    batch.delete(_expensesCol.doc(expenseId));
    if (performedByUid != null && performedByUid.isNotEmpty) {
      batch.set(_auditLogsCol.doc(), {
        'action': 'delete_expense',
        'performedByUid': performedByUid,
        'entityType': 'expense',
        'entityId': expenseId,
        'summary': 'Gasto eliminado por dueño',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<void> openCashSession({
    required String openedByUid,
    required String openedByName,
    required int openingBalance,
    String notes = '',
  }) {
    return _cashSessionsCol.add({
      'openedByUid': openedByUid,
      'openedByName': openedByName,
      'status': 'open',
      'openingBalance': openingBalance,
      'openedAt': FieldValue.serverTimestamp(),
      'expectedBalance': openingBalance,
      'cashSalesTotal': 0,
      'transferSalesTotal': 0,
      'cardSalesTotal': 0,
      'expensesTotal': 0,
      'notes': notes.trim(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> closeCashSession({
    required String sessionId,
    required String closedByUid,
    required String closedByName,
    required int expectedBalance,
    required int actualBalance,
    required int cashSalesTotal,
    required int transferSalesTotal,
    required int cardSalesTotal,
    required int expensesTotal,
    String notes = '',
  }) {
    return _cashSessionsCol.doc(sessionId).update({
      'status': 'closed',
      'closedByUid': closedByUid,
      'closedByName': closedByName,
      'closedAt': FieldValue.serverTimestamp(),
      'expectedBalance': expectedBalance,
      'actualBalance': actualBalance,
      'difference': actualBalance - expectedBalance,
      'cashSalesTotal': cashSalesTotal,
      'transferSalesTotal': transferSalesTotal,
      'cardSalesTotal': cardSalesTotal,
      'expensesTotal': expensesTotal,
      'notes': notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Edita cualquier cifra o nota de una sesión o cierre de caja (SOLO DUEÑO).
  Future<void> updateCashSession({
    required String sessionId,
    required int openingBalance,
    required int cashSalesTotal,
    required int transferSalesTotal,
    required int cardSalesTotal,
    required int expensesTotal,
    required int? actualBalance,
    required bool isClosed,
    required String notes,
    required String performedByUid,
  }) async {
    final safeOpening = openingBalance < 0 ? 0 : openingBalance;
    final safeCash = cashSalesTotal < 0 ? 0 : cashSalesTotal;
    final safeTransfer = transferSalesTotal < 0 ? 0 : transferSalesTotal;
    final safeCard = cardSalesTotal < 0 ? 0 : cardSalesTotal;
    final safeExpenses = expensesTotal < 0 ? 0 : expensesTotal;
    final expectedBalance =
        (safeOpening + safeCash - safeExpenses).clamp(0, 1000000000);
    final safeActual =
        actualBalance == null ? null : (actualBalance < 0 ? 0 : actualBalance);

    final updates = <String, dynamic>{
      'openingBalance': safeOpening,
      'cashSalesTotal': safeCash,
      'transferSalesTotal': safeTransfer,
      'cardSalesTotal': safeCard,
      'expensesTotal': safeExpenses,
      'expectedBalance': expectedBalance,
      'notes': notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (isClosed && safeActual != null) ...{
        'actualBalance': safeActual,
        'difference': safeActual - expectedBalance,
      },
    };

    final batch = _firestore.batch();
    batch.update(_cashSessionsCol.doc(sessionId), updates);
    batch.set(_auditLogsCol.doc(), {
      'action': 'edit_cash_session',
      'performedByUid': performedByUid,
      'entityType': 'cash_session',
      'entityId': sessionId,
      'summary':
          'Sesión de caja editada (Base: $safeOpening, Esperado: $expectedBalance)',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Elimina una sesión o cierre de caja histórico (SOLO DUEÑO).
  Future<void> deleteCashSession({
    required String sessionId,
    required String performedByUid,
  }) async {
    final batch = _firestore.batch();
    batch.delete(_cashSessionsCol.doc(sessionId));
    batch.set(_auditLogsCol.doc(), {
      'action': 'delete_cash_session',
      'performedByUid': performedByUid,
      'entityType': 'cash_session',
      'entityId': sessionId,
      'summary': 'Sesión de caja eliminada por dueño',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Sincronización Financiera del Dueño (Modo Spark):
  /// Busca ventas registradas por vendedores (`financialsSynced == false`), lee
  /// `variant_costs` (exclusivo del Dueño), crea `sale_financials/{saleId}` y marca
  /// `financialsSynced: true`. Devuelve cuántas ventas se sincronizaron.
  Future<int> syncPendingSellerSales() async {
    final pendingSnap = await _salesCol
        .where('financialsSynced', isEqualTo: false)
        .limit(50)
        .get();

    if (pendingSnap.docs.isEmpty) return 0;

    var synced = 0;
    for (final saleDoc in pendingSnap.docs) {
      final sData = saleDoc.data();
      final items = (sData['items'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [];
      final netTotal = (sData['netTotal'] as num?)?.toInt() ?? 0;

      var totalCogs = 0;
      final finItems = <Map<String, dynamic>>[];

      for (final item in items) {
        final variantId = item['variantId']?.toString() ?? '';
        final qty = (item['qty'] as num?)?.toInt() ?? 1;
        var unitCost = 0;
        if (variantId.isNotEmpty) {
          final cSnap = await _variantCostsCol.doc(variantId).get();
          if (cSnap.exists) {
            unitCost = (cSnap.data()!['averageCost'] as num?)?.toInt() ??
                (cSnap.data()!['unitCost'] as num?)?.toInt() ??
                0;
          }
        }
        final lineCost = unitCost * qty;
        totalCogs += lineCost;
        finItems.add({
          'variantId': variantId,
          'qty': qty,
          'unitCost': unitCost,
          'lineCost': lineCost,
        });
      }

      final grossProfit = netTotal - totalCogs;
      final marginPct = netTotal > 0 ? (grossProfit / netTotal) * 100.0 : 0.0;

      final batch = _firestore.batch();
      batch.set(_saleFinancialsCol.doc(saleDoc.id), {
        'saleId': saleDoc.id,
        'netRevenue': netTotal,
        'totalCost': totalCogs,
        'grossProfit': grossProfit,
        'marginPercent': marginPct,
        'items': finItems,
        'saleDate': sData['createdAt'] ?? FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.update(saleDoc.reference, {
        'financialsSynced': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      synced++;
    }

    return synced;
  }
}

final accountingRepositoryProvider = Provider<AccountingRepository>(
  (ref) => AccountingRepository(),
);

final expensesStreamProvider = StreamProvider<List<ExpenseRecord>>((ref) {
  final isOwner = ref.watch(isRealOwnerProvider);
  if (!isOwner) return Stream.value(const []);
  return ref.watch(accountingRepositoryProvider).watchExpenses();
});

final saleFinancialsStreamProvider =
    StreamProvider<List<SaleFinancialRecord>>((ref) {
  final isOwner = ref.watch(isRealOwnerProvider);
  if (!isOwner) return Stream.value(const []);
  return ref.watch(accountingRepositoryProvider).watchSaleFinancials();
});

final allVariantCostsProvider = StreamProvider<List<VariantCost>>((ref) {
  final isOwner = ref.watch(isRealOwnerProvider);
  if (!isOwner) return Stream.value(const []);
  return ref.watch(accountingRepositoryProvider).watchAllVariantCosts();
});

final cashSessionsStreamProvider =
    StreamProvider<List<CashSessionRecord>>((ref) {
  final fbUser = ref.watch(firebaseAuthUserProvider).asData?.value;
  if (fbUser == null) return Stream.value(const []);
  return ref.watch(accountingRepositoryProvider).watchCashSessions();
});
