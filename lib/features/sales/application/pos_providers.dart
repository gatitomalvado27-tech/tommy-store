import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../../customers/data/customers_repository.dart';
import '../data/sales_repository.dart';
import '../domain/sale_models.dart';

final salesRepositoryProvider = Provider<SalesRepository>(
  (ref) => SalesRepository(),
);

final recentSalesStreamProvider = StreamProvider<List<SaleRecord>>((ref) {
  final fbUser = ref.watch(firebaseAuthUserProvider).asData?.value;
  if (fbUser == null) return Stream.value(const []);
  return ref.watch(salesRepositoryProvider).watchRecentSales(limit: 200);
});

class PosCartState {
  const PosCartState({
    this.items = const [],
    this.discountCop = 0,
    this.selectedCustomer,
  });

  final List<PosCartItem> items;
  final int discountCop;
  final Customer? selectedCustomer;

  int get subtotal => items.fold<int>(0, (acc, i) => acc + i.lineTotal);
  int get effectiveDiscount => discountCop.clamp(0, subtotal);
  int get netTotal => subtotal - effectiveDiscount;
  int get totalCount => items.fold<int>(0, (acc, i) => acc + i.quantity);

  PosCartState copyWith({
    List<PosCartItem>? items,
    int? discountCop,
    Customer? selectedCustomer,
    bool clearCustomer = false,
  }) {
    return PosCartState(
      items: items ?? this.items,
      discountCop: discountCop ?? this.discountCop,
      selectedCustomer:
          clearCustomer ? null : (selectedCustomer ?? this.selectedCustomer),
    );
  }
}

class PosCartNotifier extends Notifier<PosCartState> {
  @override
  PosCartState build() => const PosCartState();

  void addItem(PosCartItem newItem) {
    final existingIdx =
        state.items.indexWhere((i) => i.variantId == newItem.variantId);
    if (existingIdx == -1) {
      state = state.copyWith(items: [...state.items, newItem]);
      return;
    }

    final existing = state.items[existingIdx];
    final nextQty =
        (existing.quantity + newItem.quantity).clamp(1, existing.maxAvailableStock);
    final updated = [...state.items];
    updated[existingIdx] = existing.copyWith(quantity: nextQty);
    state = state.copyWith(items: updated);
  }

  void updateQuantity(String variantId, int delta) {
    final idx = state.items.indexWhere((i) => i.variantId == variantId);
    if (idx == -1) return;
    final current = state.items[idx];
    final nextQty = current.quantity + delta;
    if (nextQty <= 0) {
      removeItem(variantId);
      return;
    }
    if (nextQty > current.maxAvailableStock) return;
    final updated = [...state.items];
    updated[idx] = current.copyWith(quantity: nextQty);
    state = state.copyWith(items: updated);
  }

  void removeItem(String variantId) {
    state = state.copyWith(
      items: state.items.where((i) => i.variantId != variantId).toList(),
    );
  }

  void setDiscount(int cop) {
    state = state.copyWith(discountCop: cop.clamp(0, state.subtotal));
  }

  void setCustomer(Customer? customer) {
    state = state.copyWith(
      selectedCustomer: customer,
      clearCustomer: customer == null,
    );
  }

  void clear() => state = const PosCartState();
}

final posCartProvider = NotifierProvider<PosCartNotifier, PosCartState>(
  PosCartNotifier.new,
);
