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

  /// Crea una cuenta de vendedor en Firebase Auth usando una instancia secundaria
  /// de FirebaseApp para NO cerrar la sesión activa del dueño, y luego registra
  /// su perfil y permisos en `users/{newUid}` bajo las reglas del dueño.
  Future<void> createSellerAccount({
    required String fullName,
    required String email,
    required String password,
    String? phone,
    required UserPermissions permissions,
  }) async {
    const secondaryAppName = 'sellerProvisioningApp';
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

      final seller = AppUser(
        uid: newUid,
        email: email.trim(),
        fullName: fullName.trim(),
        role: UserRole.seller,
        active: true,
        permissions: permissions,
        phone: phone,
        storeId: 'main',
      );

      await _usersCol.doc(newUid).set(seller.toCreateMap());
      await secondaryAuth.signOut();
    } finally {
      if (secondaryApp != null) {
        await secondaryApp.delete();
      }
    }
  }

  /// Actualiza estado activo y permisos de un vendedor (solo permitido al dueño en Firestore).
  Future<void> updateUserPermissions({
    required String uid,
    required bool active,
    required UserPermissions permissions,
  }) {
    return _usersCol.doc(uid).update({
      'active': active,
      'permissions': permissions.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
