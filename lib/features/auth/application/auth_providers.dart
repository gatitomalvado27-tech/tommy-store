import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sizing/size_system.dart';
import '../../settings/data/store_config_repository.dart';
import '../../settings/domain/store_config.dart';
import '../data/auth_repository.dart';
import '../domain/app_user.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(),
);

final storeConfigRepositoryProvider = Provider<StoreConfigRepository>(
  (ref) => StoreConfigRepository(),
);

/// Stream del usuario autenticado en Firebase Auth.
final firebaseAuthUserProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// Perfil real en Firestore (`users/{uid}`) del usuario autenticado.
final currentAppUserProvider = StreamProvider<AppUser?>((ref) {
  final authAsync = ref.watch(firebaseAuthUserProvider);
  final fbUser = authAsync.asData?.value;
  if (fbUser == null) return Stream.value(null);
  return ref.watch(authRepositoryProvider).watchUserProfile(fbUser.uid);
});

/// Configuración global de la tienda en Firestore (`stores/main`).
final storeConfigProvider = StreamProvider<StoreConfig?>((ref) {
  final authAsync = ref.watch(firebaseAuthUserProvider);
  if (authAsync.asData?.value == null) return Stream.value(null);
  return ref.watch(storeConfigRepositoryProvider).watchMainStore();
});

/// Lista de usuarios de la tienda (solo consultable por el Dueño según Firestore Rules).
final allUsersProvider = StreamProvider<List<AppUser>>((ref) {
  final user = ref.watch(currentAppUserProvider).asData?.value;
  if (user == null || !user.isOwner) return Stream.value(const []);
  return ref.watch(authRepositoryProvider).watchAllUsers();
});

/// Modo discreto exclusivo del Dueño (oculta cifras financieras en pantalla si atiende
/// junto a clientes o empleados). Nunca da permisos a un vendedor.
class OwnerDiscreteModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setDiscrete(bool value) => state = value;
}

final ownerDiscreteModeProvider =
    NotifierProvider<OwnerDiscreteModeNotifier, bool>(
  OwnerDiscreteModeNotifier.new,
);

/// Indica si el usuario autenticado es realmente el dueño en Firestore.
final isRealOwnerProvider = Provider<bool>((ref) {
  final user = ref.watch(currentAppUserProvider).asData?.value;
  return user?.isOwner ?? false;
});

/// Indica si la interfaz debe mostrar información financiera de propietario
/// (solo true si es dueño real Y no activó el modo discreto).
final showOwnerFinancialUiProvider = Provider<bool>((ref) {
  final isRealOwner = ref.watch(isRealOwnerProvider);
  if (!isRealOwner) return false;
  return !ref.watch(ownerDiscreteModeProvider);
});

/// Sistema global de tallas activo desde Firestore (`stores/main.displaySizeSystem`).
final activeSizeSystemProvider = Provider<GlobalSizeSystem>((ref) {
  final store = ref.watch(storeConfigProvider).asData?.value;
  return store?.displaySizeSystem ?? GlobalSizeSystem.eu;
});

/// Nombre comercial activo desde Firestore (`stores/main.name`).
final activeStoreNameProvider = Provider<String>((ref) {
  final store = ref.watch(storeConfigProvider).asData?.value;
  return store?.name ?? 'Tommy Store';
});
