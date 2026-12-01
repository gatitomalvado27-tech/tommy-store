import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/sizing/size_system.dart';
import '../../auth/domain/app_user.dart';
import '../../inventory/domain/warehouse_catalog.dart';
import '../domain/store_config.dart';

/// Repositorio real de configuración del establecimiento (`stores/main`).
class StoreConfigRepository {
  StoreConfigRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> get _mainStoreDoc =>
      _firestore.collection('stores').doc('main');

  Stream<StoreConfig?> watchMainStore() {
    return _mainStoreDoc.snapshots().map((snap) {
      if (!snap.exists) return null;
      return StoreConfig.fromFirestore(snap);
    });
  }

  /// Bootstrap secuencial de primer ingreso:
  /// 1. Crea `users/{uid}` (role: 'owner', active: true) — permitido por `isBootstrapWindow()`.
  /// 2. Crea `stores/main` — permitido ahora por `isOwner() && !exists(stores/main)`.
  Future<void> bootstrapOwnerAndStore({
    required String uid,
    required String ownerEmail,
    required String ownerFullName,
    required StoreConfig storeConfig,
  }) async {
    final existingStore = await _mainStoreDoc.get();
    if (existingStore.exists) {
      throw StateError(
        'La tienda ya fue configurada previamente por otro propietario. Inicia sesión con esa cuenta.',
      );
    }

    final userDoc = _firestore.collection('users').doc(uid);
    final existingUser = await userDoc.get();

    if (!existingUser.exists) {
      final ownerUser = AppUser(
        uid: uid,
        email: ownerEmail,
        fullName: ownerFullName,
        role: UserRole.owner,
        active: true,
        permissions: const UserPermissions.ownerAll(),
        phone: storeConfig.phone,
        storeId: 'main',
      );
      await userDoc.set(ownerUser.toCreateMap());
    }

    await _mainStoreDoc.set(
      StoreConfig(
        id: 'main',
        name: storeConfig.name,
        displaySizeSystem: storeConfig.displaySizeSystem,
        currency: 'COP',
        nit: storeConfig.nit,
        address: storeConfig.address,
        phone: storeConfig.phone,
        email: ownerEmail,
        whatsapp: storeConfig.whatsapp ?? storeConfig.phone,
        instagram: storeConfig.instagram,
        receiptHeader: storeConfig.receiptHeader,
        receiptFooter: storeConfig.receiptFooter,
        lowStockThreshold: storeConfig.lowStockThreshold,
        layawayDefaultDays: storeConfig.layawayDefaultDays,
        creditDefaultDays: storeConfig.creditDefaultDays,
        ownerUid: uid,
      ).toCreateMap(),
    );
  }

  Future<void> updateDisplaySizeSystem(GlobalSizeSystem system) {
    return _mainStoreDoc.update({
      'displaySizeSystem': system.code,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateStoreInfo({
    required String name,
    String? address,
    String? phone,
    String? whatsapp,
    String? receiptFooter,
    int? lowStockThreshold,
  }) {
    final payload = <String, dynamic>{
      'name': name.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (address != null) payload['address'] = address.trim();
    if (phone != null) payload['phone'] = phone.trim();
    if (whatsapp != null) payload['whatsapp'] = whatsapp.trim();
    if (receiptFooter != null) payload['receiptFooter'] = receiptFooter.trim();
    if (lowStockThreshold != null) {
      payload['lowStockThreshold'] = lowStockThreshold;
    }
    return _mainStoreDoc.update(payload);
  }

  /// Permite al Dueño agregar una nueva categoría o subcategoría personalizada
  /// directamente en Firestore sin necesidad de modificar el código fuente.
  Future<void> addCustomCategory({
    required List<WarehouseCategoryDef> existingCustom,
    required WarehouseCategoryDef newCategory,
  }) async {
    final updated = [...existingCustom];
    final idx = updated.indexWhere(
      (c) => c.name.toLowerCase() == newCategory.name.trim().toLowerCase(),
    );
    if (idx >= 0) {
      final prev = updated[idx];
      updated[idx] = WarehouseCategoryDef(
        name: prev.name,
        kind: prev.kind,
        subcategories: {
          ...prev.subcategories,
          ...newCategory.subcategories,
        }.toList(),
        isCustom: true,
      );
    } else {
      updated.add(newCategory);
    }

    await _mainStoreDoc.update({
      'customCategories': updated.map((c) => c.toMap()).toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
