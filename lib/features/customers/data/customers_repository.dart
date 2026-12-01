import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';

/// Modelo de cliente en `customers/{customerId}`.
class Customer {
  const Customer({
    required this.id,
    required this.fullName,
    this.phone = '',
    this.documentNumber = '',
    this.address = '',
    this.notes = '',
    this.active = true,
    this.totalPurchases = 0,
    this.creditBalance = 0,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String fullName;
  final String phone;
  final String documentNumber;
  final String address;
  final String notes;
  final bool active;
  final int totalPurchases;
  final int creditBalance;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory Customer.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Customer(
      id: doc.id,
      fullName: (d['fullName'] as String?) ?? (d['name'] as String?) ?? '',
      phone: (d['phone'] as String?) ?? '',
      documentNumber: (d['documentNumber'] as String?) ?? '',
      address: (d['address'] as String?) ?? '',
      notes: (d['notes'] as String?) ?? '',
      active: d['active'] != false,
      totalPurchases: (d['totalPurchases'] as num?)?.toInt() ?? 0,
      creditBalance: (d['creditBalance'] as num?)?.toInt() ?? 0,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toCreateMap() => {
        'fullName': fullName.trim(),
        'phone': phone.trim(),
        'documentNumber': documentNumber.trim(),
        'address': address.trim(),
        'notes': notes.trim(),
        'active': active,
        'totalPurchases': totalPurchases,
        'creditBalance': creditBalance,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

class CustomersRepository {
  CustomersRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection('customers');

  Stream<List<Customer>> watchCustomers() {
    return _col
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(Customer.fromFirestore).toList());
  }

  Future<Customer> createCustomer({
    required String fullName,
    String phone = '',
    String documentNumber = '',
    String address = '',
    String notes = '',
  }) async {
    final ref = _col.doc();
    final customer = Customer(
      id: ref.id,
      fullName: fullName,
      phone: phone,
      documentNumber: documentNumber,
      address: address,
      notes: notes,
    );
    await ref.set(customer.toCreateMap());
    return customer;
  }

  Future<void> updateCustomer({
    required String customerId,
    required String fullName,
    String phone = '',
    String documentNumber = '',
    String address = '',
    String notes = '',
  }) {
    return _col.doc(customerId).update({
      'fullName': fullName.trim(),
      'phone': phone.trim(),
      'documentNumber': documentNumber.trim(),
      'address': address.trim(),
      'notes': notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Solo el Dueño puede eliminar clientes según `firestore.rules`.
  Future<void> deleteCustomer(String customerId) {
    return _col.doc(customerId).delete();
  }
}

final customersRepositoryProvider = Provider<CustomersRepository>(
  (ref) => CustomersRepository(),
);

final customersStreamProvider = StreamProvider<List<Customer>>((ref) {
  final fbUser = ref.watch(firebaseAuthUserProvider).asData?.value;
  if (fbUser == null) return Stream.value(const []);
  return ref.watch(customersRepositoryProvider).watchCustomers();
});
