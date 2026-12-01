import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/sizing/size_system.dart';
import '../../inventory/domain/warehouse_catalog.dart';

/// Repositorio GitHub por defecto para auto-actualizaciones OTA de la APK.
const String kDefaultGithubRepo = 'gatitomalvado27-tech/tommy-store';

/// Configuración global del negocio guardada en `stores/main`.
class StoreConfig {
  const StoreConfig({
    required this.id,
    required this.name,
    this.displaySizeSystem = GlobalSizeSystem.eu,
    this.currency = 'COP',
    this.nit,
    this.address,
    this.phone,
    this.email,
    this.whatsapp,
    this.instagram,
    this.receiptHeader,
    this.receiptFooter,
    this.logoUrl,
    this.lowStockThreshold = 2,
    this.layawayDefaultDays = 30,
    this.creditDefaultDays = 30,
    this.ownerUid,
    this.customCategories = const [],
    this.githubRepo = kDefaultGithubRepo,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final GlobalSizeSystem displaySizeSystem;
  final String currency;
  final String? nit;
  final String? address;
  final String? phone;
  final String? email;
  final String? whatsapp;
  final String? instagram;
  final String? receiptHeader;
  final String? receiptFooter;
  final String? logoUrl;
  final int lowStockThreshold;
  final int layawayDefaultDays;
  final int creditDefaultDays;
  final String? ownerUid;
  final List<WarehouseCategoryDef> customCategories;
  final String githubRepo;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  List<WarehouseCategoryDef> get allCategories =>
      WarehouseCatalog.mergeWithCustom(customCategories);

  factory StoreConfig.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    final rawCustom = (data['customCategories'] as List?) ?? const [];
    final parsedCustom = rawCustom
        .whereType<Map>()
        .map((m) => WarehouseCategoryDef.fromMap(Map<String, dynamic>.from(m)))
        .where((c) => c.name.isNotEmpty)
        .toList();

    return StoreConfig(
      id: doc.id,
      name: (data['name'] as String?) ?? 'Tommy Store',
      displaySizeSystem: GlobalSizeSystem.fromCode(
        data['displaySizeSystem'] as String?,
      ),
      currency: (data['currency'] as String?) ?? 'COP',
      nit: data['nit'] as String?,
      address: data['address'] as String?,
      phone: data['phone'] as String?,
      email: data['email'] as String?,
      whatsapp: data['whatsapp'] as String?,
      instagram: data['instagram'] as String?,
      receiptHeader: data['receiptHeader'] as String?,
      receiptFooter: data['receiptFooter'] as String?,
      logoUrl: data['logoUrl'] as String?,
      lowStockThreshold: (data['lowStockThreshold'] as num?)?.toInt() ?? 2,
      layawayDefaultDays: (data['layawayDefaultDays'] as num?)?.toInt() ?? 30,
      creditDefaultDays: (data['creditDefaultDays'] as num?)?.toInt() ?? 30,
      ownerUid: data['ownerUid'] as String?,
      customCategories: parsedCustom,
      githubRepo: (data['githubRepo'] as String?)?.trim().isNotEmpty == true
          ? (data['githubRepo'] as String).trim()
          : kDefaultGithubRepo,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Mapa estricto que cumple `isValidStore()` en `firestore.rules`.
  Map<String, dynamic> toCreateMap() => {
        'name': name.trim(),
        'displaySizeSystem': displaySizeSystem.code,
        'currency': currency,
        if (nit != null && nit!.trim().isNotEmpty) 'nit': nit!.trim(),
        if (address != null && address!.trim().isNotEmpty)
          'address': address!.trim(),
        if (phone != null && phone!.trim().isNotEmpty) 'phone': phone!.trim(),
        if (email != null && email!.trim().isNotEmpty) 'email': email!.trim(),
        if (whatsapp != null && whatsapp!.trim().isNotEmpty)
          'whatsapp': whatsapp!.trim(),
        if (instagram != null && instagram!.trim().isNotEmpty)
          'instagram': instagram!.trim(),
        if (receiptHeader != null && receiptHeader!.trim().isNotEmpty)
          'receiptHeader': receiptHeader!.trim(),
        if (receiptFooter != null && receiptFooter!.trim().isNotEmpty)
          'receiptFooter': receiptFooter!.trim(),
        if (logoUrl != null && logoUrl!.trim().isNotEmpty)
          'logoUrl': logoUrl!.trim(),
        'lowStockThreshold': lowStockThreshold,
        'layawayDefaultDays': layawayDefaultDays,
        'creditDefaultDays': creditDefaultDays,
        if (ownerUid != null && ownerUid!.trim().isNotEmpty)
          'ownerUid': ownerUid!.trim(),
        if (customCategories.isNotEmpty)
          'customCategories': customCategories.map((c) => c.toMap()).toList(),
        'githubRepo': githubRepo,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
}
