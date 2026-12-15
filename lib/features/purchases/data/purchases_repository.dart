import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../auth/application/auth_providers.dart';

/// Proveedor en `suppliers/{supplierId}` (EXCLUSIVO DUEÑO).
class Supplier {
  const Supplier({
    required this.id,
    required this.name,
    this.contactName = '',
    this.phone = '',
    this.email = '',
    this.nit = '',
    this.address = '',
    this.notes = '',
    this.active = true,
  });

  final String id;
  final String name;
  final String contactName;
  final String phone;
  final String email;
  final String nit;
  final String address;
  final String notes;
  final bool active;

  factory Supplier.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Supplier(
      id: doc.id,
      name: (d['name'] as String?) ?? '',
      contactName: (d['contactName'] as String?) ?? '',
      phone: (d['phone'] as String?) ?? '',
      email: (d['email'] as String?) ?? '',
      nit: (d['nit'] as String?) ?? '',
      address: (d['address'] as String?) ?? '',
      notes: (d['notes'] as String?) ?? '',
      active: d['active'] != false,
    );
  }
}

/// Registro de compra en `purchases/{purchaseId}` (EXCLUSIVO DUEÑO).
class PurchaseRecord {
  const PurchaseRecord({
    required this.id,
    required this.supplierId,
    required this.supplierName,
    required this.invoiceNumber,
    required this.subtotal,
    required this.freightCost,
    required this.totalAmount,
    required this.status,
    required this.items,
    this.notes = '',
    this.purchaseDate,
  });

  final String id;
  final String supplierId;
  final String supplierName;
  final String invoiceNumber;
  final int subtotal;
  final int freightCost;
  final int totalAmount;
  final String status;
  final List<Map<String, dynamic>> items;
  final String notes;
  final DateTime? purchaseDate;

  factory PurchaseRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? const <String, dynamic>{};
    return PurchaseRecord(
      id: doc.id,
      supplierId: (d['supplierId'] as String?) ?? '',
      supplierName: (d['supplierName'] as String?) ?? '',
      invoiceNumber: (d['invoiceNumber'] as String?) ?? '',
      subtotal: (d['subtotal'] as num?)?.toInt() ?? 0,
      freightCost: (d['freightCost'] as num?)?.toInt() ?? 0,
      totalAmount: (d['totalAmount'] as num?)?.toInt() ?? 0,
      status: (d['status'] as String?) ?? 'received',
      items: (d['items'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      notes: (d['notes'] as String?) ?? '',
      purchaseDate: (d['purchaseDate'] as Timestamp?)?.toDate() ??
          (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class PurchasesRepository {
  PurchasesRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  static const _uuid = Uuid();

  CollectionReference<Map<String, dynamic>> get _suppliersCol =>
      _firestore.collection('suppliers');
  CollectionReference<Map<String, dynamic>> get _purchasesCol =>
      _firestore.collection('purchases');
  CollectionReference<Map<String, dynamic>> get _productsCol =>
      _firestore.collection('products');
  CollectionReference<Map<String, dynamic>> get _variantCostsCol =>
      _firestore.collection('variant_costs');
  CollectionReference<Map<String, dynamic>> get _movementsCol =>
      _firestore.collection('inventory_movements');
  CollectionReference<Map<String, dynamic>> get _auditLogsCol =>
      _firestore.collection('audit_logs');

  Stream<List<Supplier>> watchSuppliers() {
    return _suppliersCol
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(Supplier.fromFirestore).toList());
  }

  Stream<List<PurchaseRecord>> watchPurchases() {
    return _purchasesCol
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((snap) => snap.docs.map(PurchaseRecord.fromFirestore).toList());
  }

  Future<void> createSupplier({
    required String name,
    String contactName = '',
    String phone = '',
    String email = '',
    String nit = '',
    String address = '',
  }) async {
    await _suppliersCol.add({
      'name': name.trim(),
      'contactName': contactName.trim(),
      'phone': phone.trim(),
      if (email.trim().isNotEmpty) 'email': email.trim(),
      'nit': nit.trim(),
      'address': address.trim(),
      'active': true,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateSupplier({
    required String supplierId,
    required String name,
    String contactName = '',
    String phone = '',
    String email = '',
    String nit = '',
    String address = '',
  }) {
    return _suppliersCol.doc(supplierId).update({
      'name': name.trim(),
      'contactName': contactName.trim(),
      'phone': phone.trim(),
      if (email.trim().isNotEmpty) 'email': email.trim(),
      'nit': nit.trim(),
      'address': address.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteSupplier(String supplierId) {
    return _suppliersCol.doc(supplierId).delete();
  }

  /// Registra una compra atómicamente:
  /// - Aumenta `variant.stock` y `product.totalStock`
  /// - Prorratea flete y recalcula **Costo Promedio Ponderado** en `variant_costs/{variantId}`
  /// - Guarda `purchases/{purchaseId}` e `inventory_movements` inmutable.
  Future<void> recordPurchase({
    required Supplier supplier,
    required String invoiceNumber,
    required String productId,
    required String productName,
    required String variantId,
    required String sku,
    required int quantity,
    required int unitCost,
    required int freightCost,
    required String performedByUid,
    required String performedByName,
    String notes = '',
  }) async {
    if (quantity <= 0) {
      throw ArgumentError('La cantidad comprada debe ser mayor a 0.');
    }

    final purchaseRef = _purchasesCol.doc();
    final productRef = _productsCol.doc(productId);
    final variantRef = productRef.collection('variants').doc(variantId);
    final costRef = _variantCostsCol.doc(variantId);
    final movRef = _movementsCol.doc(_uuid.v4());

    final subtotal = quantity * unitCost;
    final totalAmount = subtotal + freightCost;
    final effectiveUnitCost = (totalAmount / quantity).round();

    await _firestore.runTransaction((tx) async {
      final pSnap = await tx.get(productRef);
      final vSnap = await tx.get(variantRef);
      final cSnap = await tx.get(costRef);

      if (!pSnap.exists || !vSnap.exists) {
        throw StateError('Producto o variante no encontrados.');
      }

      final curProdStock = (pSnap.data()!['totalStock'] as num?)?.toInt() ?? 0;
      final curVarStock = (vSnap.data()!['stock'] as num?)?.toInt() ?? 0;
      final curAvgCost = cSnap.exists
          ? ((cSnap.data()!['averageCost'] as num?)?.toInt() ??
              (cSnap.data()!['unitCost'] as num?)?.toInt() ??
              effectiveUnitCost)
          : effectiveUnitCost;

      final newVarStock = curVarStock + quantity;
      final newAvgCost = newVarStock > 0
          ? (((curVarStock * curAvgCost) + (quantity * effectiveUnitCost)) /
                  newVarStock)
              .round()
          : effectiveUnitCost;

      tx.update(variantRef, {
        'stock': newVarStock,
        'status': 'active',
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.update(productRef, {
        'totalStock': curProdStock + quantity,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.set(
        costRef,
        {
          'productId': productId,
          'variantId': variantId,
          'sku': sku,
          'unitCost': effectiveUnitCost,
          'averageCost': newAvgCost,
          'lastPurchaseCost': unitCost,
          'freightCost': freightCost,
          'totalUnitCost': newAvgCost,
          'supplierId': supplier.id,
          if (!cSnap.exists) 'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );

      tx.set(purchaseRef, {
        'supplierId': supplier.id,
        'supplierName': supplier.name,
        'invoiceNumber': invoiceNumber.trim(),
        'subtotal': subtotal,
        'freightCost': freightCost,
        'totalAmount': totalAmount,
        'status': 'received',
        'notes': notes.trim(),
        'items': [
          {
            'productId': productId,
            'productName': productName,
            'variantId': variantId,
            'sku': sku,
            'qty': quantity,
            'unitCost': unitCost,
            'effectiveUnitCost': effectiveUnitCost,
          }
        ],
        'purchaseDate': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.set(movRef, {
        'productId': productId,
        'variantId': variantId,
        'type': 'purchase',
        'performedByUid': performedByUid,
        'performedByName': performedByName,
        'quantityDelta': quantity,
        'quantity': quantity,
        'previousStock': curVarStock,
        'newStock': newVarStock,
        'sku': sku,
        'referenceId': purchaseRef.id,
        'referenceType': 'purchase',
        'reason':
            'Compra ${invoiceNumber.isEmpty ? supplier.name : invoiceNumber}',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Edita una compra histórica (SOLO DUEÑO).
  Future<void> updatePurchase({
    required String purchaseId,
    required String invoiceNumber,
    required int subtotal,
    required int freightCost,
    required String status,
    required String notes,
    required String performedByUid,
  }) async {
    final safeSubtotal = subtotal < 0 ? 0 : subtotal;
    final safeFreight = freightCost < 0 ? 0 : freightCost;
    final totalAmount = safeSubtotal + safeFreight;

    final batch = _firestore.batch();
    batch.update(_purchasesCol.doc(purchaseId), {
      'invoiceNumber': invoiceNumber.trim(),
      'subtotal': safeSubtotal,
      'freightCost': safeFreight,
      'totalAmount': totalAmount,
      'status': status,
      'notes': notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_auditLogsCol.doc(), {
      'action': 'edit_purchase',
      'performedByUid': performedByUid,
      'entityType': 'purchase',
      'entityId': purchaseId,
      'summary':
          'Compra editada (Fact: ${invoiceNumber.trim()}, Total: $totalAmount)',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  /// Elimina una compra histórica (SOLO DUEÑO).
  Future<void> deletePurchase({
    required String purchaseId,
    required String performedByUid,
  }) async {
    final batch = _firestore.batch();
    batch.delete(_purchasesCol.doc(purchaseId));
    batch.set(_auditLogsCol.doc(), {
      'action': 'delete_purchase',
      'performedByUid': performedByUid,
      'entityType': 'purchase',
      'entityId': purchaseId,
      'summary': 'Compra eliminada por dueño',
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}

final purchasesRepositoryProvider = Provider<PurchasesRepository>(
  (ref) => PurchasesRepository(),
);

final suppliersStreamProvider = StreamProvider<List<Supplier>>((ref) {
  final isOwner = ref.watch(isRealOwnerProvider);
  if (!isOwner) return Stream.value(const []);
  return ref.watch(purchasesRepositoryProvider).watchSuppliers();
});

final purchasesStreamProvider = StreamProvider<List<PurchaseRecord>>((ref) {
  final isOwner = ref.watch(isRealOwnerProvider);
  if (!isOwner) return Stream.value(const []);
  return ref.watch(purchasesRepositoryProvider).watchPurchases();
});
