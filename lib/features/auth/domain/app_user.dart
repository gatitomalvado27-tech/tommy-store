import 'package:cloud_firestore/cloud_firestore.dart';

/// Rol real del usuario en Firestore (`users/{uid}.role`).
enum UserRole {
  owner('owner', 'Dueño'),
  seller('seller', 'Vendedor');

  const UserRole(this.id, this.label);

  final String id;
  final String label;

  static UserRole fromId(String? id) {
    return id == 'owner' ? UserRole.owner : UserRole.seller;
  }
}

/// Permisos operativos granulares para vendedores (en el dueño siempre aplican todos).
class UserPermissions {
  const UserPermissions({
    this.canApplyDiscount = false,
    this.maxDiscountPercent = 0,
    this.canProcessReturns = false,
    this.canManageCash = false,
    this.canCreateProducts = false,
  });

  const UserPermissions.ownerAll()
      : canApplyDiscount = true,
        maxDiscountPercent = 100,
        canProcessReturns = true,
        canManageCash = true,
        canCreateProducts = true;

  final bool canApplyDiscount;
  final int maxDiscountPercent;
  final bool canProcessReturns;
  final bool canManageCash;
  final bool canCreateProducts;

  factory UserPermissions.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const UserPermissions();
    return UserPermissions(
      canApplyDiscount: map['canApplyDiscount'] == true,
      maxDiscountPercent: (map['maxDiscountPercent'] as num?)?.toInt() ?? 0,
      canProcessReturns: map['canProcessReturns'] == true,
      canManageCash: map['canManageCash'] == true,
      canCreateProducts: map['canCreateProducts'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
        'canApplyDiscount': canApplyDiscount,
        'maxDiscountPercent': maxDiscountPercent,
        'canProcessReturns': canProcessReturns,
        'canManageCash': canManageCash,
        'canCreateProducts': canCreateProducts,
      };

  UserPermissions copyWith({
    bool? canApplyDiscount,
    int? maxDiscountPercent,
    bool? canProcessReturns,
    bool? canManageCash,
    bool? canCreateProducts,
  }) {
    return UserPermissions(
      canApplyDiscount: canApplyDiscount ?? this.canApplyDiscount,
      maxDiscountPercent: maxDiscountPercent ?? this.maxDiscountPercent,
      canProcessReturns: canProcessReturns ?? this.canProcessReturns,
      canManageCash: canManageCash ?? this.canManageCash,
      canCreateProducts: canCreateProducts ?? this.canCreateProducts,
    );
  }
}

/// Modelo de perfil de usuario respaldado por `users/{uid}` en Firestore.
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    required this.fullName,
    required this.role,
    required this.active,
    required this.permissions,
    this.phone,
    this.storeId = 'main',
    this.createdAt,
    this.updatedAt,
  });

  final String uid;
  final String email;
  final String fullName;
  final UserRole role;
  final bool active;
  final UserPermissions permissions;
  final String? phone;
  final String storeId;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isOwner => role == UserRole.owner && active;
  bool get isSeller => role == UserRole.seller && active;

  factory AppUser.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return AppUser(
      uid: doc.id,
      email: (data['email'] as String?) ?? '',
      fullName: (data['fullName'] as String?) ?? '',
      role: UserRole.fromId(data['role'] as String?),
      active: data['active'] == true,
      permissions: UserPermissions.fromMap(
        data['permissions'] as Map<String, dynamic>?,
      ),
      phone: data['phone'] as String?,
      storeId: (data['storeId'] as String?) ?? 'main',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Mapa estricto que cumple `isValidUser()` en `firestore.rules`.
  Map<String, dynamic> toCreateMap() => {
        'email': email.trim(),
        'fullName': fullName.trim(),
        'role': role.id,
        'active': active,
        'permissions': permissions.toMap(),
        if (phone != null && phone!.trim().isNotEmpty) 'phone': phone!.trim(),
        'storeId': storeId,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
}
