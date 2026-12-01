import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/inventory_repository.dart';
import '../domain/product_models.dart';

final inventoryRepositoryProvider = Provider<InventoryRepository>(
  (ref) => InventoryRepository(),
);

final productsStreamProvider = StreamProvider<List<Product>>((ref) {
  final fbUser = ref.watch(firebaseAuthUserProvider).asData?.value;
  if (fbUser == null) return Stream.value(const []);
  return ref.watch(inventoryRepositoryProvider).watchProducts();
});

final productByIdProvider =
    StreamProvider.family<Product?, String>((ref, productId) {
  return ref.watch(inventoryRepositoryProvider).watchProduct(productId);
});

final productVariantsProvider =
    StreamProvider.family<List<ProductVariant>, String>((ref, productId) {
  return ref.watch(inventoryRepositoryProvider).watchVariants(productId);
});

/// Costos privados de las variantes de un producto.
/// SOLO consulta `variant_costs` si el usuario autenticado es Dueño real.
final productVariantCostsProvider =
    StreamProvider.family<Map<String, VariantCost>, String>((ref, productId) {
  final isOwner = ref.watch(isRealOwnerProvider);
  if (!isOwner) return Stream.value(const {});
  return ref
      .watch(inventoryRepositoryProvider)
      .watchVariantCostsForProduct(productId);
});

final productMovementsProvider =
    StreamProvider.family<List<InventoryMovement>, String>((ref, productId) {
  return ref
      .watch(inventoryRepositoryProvider)
      .watchMovementsForProduct(productId);
});
