import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../firebase_options.dart';
import '../domain/app_user.dart';

/// Repositorio real de autenticación y gestión de usuarios en Firebase Auth + Firestore.
class AuthRepository {
  AuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  User? get currentFirebaseUser => _auth.currentUser;

  CollectionReference<Map<String, dynamic>> get _usersCol =>
      _firestore.collection('users');

  Stream<AppUser?> watchUserProfile(String uid) {
    return _usersCol.doc(uid).snapshots().map((snap) {
      if (!snap.exists) return null;
      return AppUser.fromFirestore(snap);
    });
  }

  Stream<List<AppUser>> watchAllUsers() {
    return _usersCol
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snap) => snap.docs.map(AppUser.fromFirestore).toList());
  }

  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Registro del primer dueño (cuando `stores/main` aún no existe).
  Future<UserCredential> registerFirstOwnerAccount({
    required String email,
    required String password,
  }) {
    return _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> sendPasswordResetEmail(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> signOut() => _auth.signOut();

  /// Crea una cuenta nueva (Dueño o Vendedor) en Firebase Auth usando una instancia
  /// secundaria de FirebaseApp para NO cerrar la sesión activa del dueño, y registra
  /// su perfil y permisos en `users/{newUid}`.
  Future<void> createStaffAccount({
    required String fullName,
    required String email,
    required String password,
    required UserRole role,
    String? phone,
    required UserPermissions permissions,
  }) async {
    const secondaryAppName = 'staffProvisioningApp';
    FirebaseApp? secondaryApp;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: secondaryAppName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final newUid = credential.user!.uid;

      final staff = AppUser(
        uid: newUid,
        email: email.trim(),
        fullName: fullName.trim(),
        role: role,
        active: true,
        permissions: role == UserRole.owner
            ? const UserPermissions.ownerAll()
            : permissions,
        phone: phone,
        storeId: 'main',
      );

      await _usersCol.doc(newUid).set(staff.toCreateMap());
      await secondaryAuth.signOut();
    } finally {
      if (secondaryApp != null) {
        await secondaryApp.delete();
      }
    }
  }

  /// Compatibilidad: crea cuenta con rol Vendedor.
  Future<void> createSellerAccount({
    required String fullName,
    required String email,
    required String password,
    String? phone,
    required UserPermissions permissions,
  }) {
    return createStaffAccount(
      fullName: fullName,
      email: email,
      password: password,
      role: UserRole.seller,
      phone: phone,
      permissions: permissions,
    );
  }

  /// Habilita una cuenta que YA existe en Firebase Authentication registrando su
  /// documento `users/{uid}` con rol Dueño o Vendedor (solo permitido a un Dueño activo).
  Future<void> activateExistingAccountByUid({
    required String uid,
    required String fullName,
    required String email,
    required UserRole role,
    String? phone,
    required UserPermissions permissions,
  }) async {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty) {
      throw ArgumentError('El código UID es obligatorio.');
    }

    final docRef = _usersCol.doc(cleanUid);
    final existing = await docRef.get();
    final effectivePermissions = role == UserRole.owner
        ? const UserPermissions.ownerAll()
        : permissions;

    if (existing.exists) {
      await docRef.update({
        'email': email.trim(),
        'fullName': fullName.trim(),
        'role': role.id,
        'active': true,
        'permissions': effectivePermissions.toMap(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      final user = AppUser(
        uid: cleanUid,
        email: email.trim(),
        fullName: fullName.trim(),
        role: role,
        active: true,
        permissions: effectivePermissions,
        phone: phone,
        storeId: 'main',
      );
      await docRef.set(user.toCreateMap());
    }
  }

  /// Actualiza rol, estado activo y permisos de un usuario (solo Dueño en Firestore).
  Future<void> updateUserPermissions({
    required String uid,
    required bool active,
    required UserPermissions permissions,
    UserRole? role,
  }) {
    final effectivePermissions = role == UserRole.owner
        ? const UserPermissions.ownerAll()
        : permissions;
    return _usersCol.doc(uid).update({
      if (role != null) 'role': role.id,
      'active': active,
      'permissions': effectivePermissions.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
