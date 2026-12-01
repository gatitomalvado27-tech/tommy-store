import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/formatters/cop_formatter.dart';
import '../../../core/sizing/size_converter.dart';
import '../../../core/utils/product_image_helper.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../customers/data/customers_repository.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../inventory/domain/product_models.dart';
import '../application/pos_providers.dart';
import '../data/receipt_pdf_service.dart';
import '../domain/sale_models.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  static const _uuid = Uuid();

  final _searchCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _cashCtrl = TextEditingController();
  final _transferCtrl = TextEditingController();
  final _cardCtrl = TextEditingController();

  String _searchQuery = '';
  bool _mixedPayment = false;
  String _singleMethod = 'cash'; // 'cash' | 'transfer' | 'card'
  bool _submitting = false;
  String _pendingIdempotencyKey = _uuid.v4();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _discountCtrl.dispose();
    _cashCtrl.dispose();
    _transferCtrl.dispose();
    _cardCtrl.dispose();
    super.dispose();
  }

  int _parseInt(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  Future<void> _openVariantPicker(Product product) async {
    final sizeSystem = ref.read(activeSizeSystemProvider);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.pureWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (sheetCtx) {
        return Consumer(
          builder: (context, ref, _) {
            final variantsAsync = ref.watch(productVariantsProvider(product.id));
            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.62,
              maxChildSize: 0.88,
              builder: (_, scrollCtrl) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 48,
                            height: 58,
                            child: ProductPhotoView(
                              source: product.imageUrls.isNotEmpty
                                  ? product.imageUrls.first
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  product.name,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  '${product.reference} · ${CopFormatter.format(product.effectiveSalePrice)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'SELECCIONA COLOR Y TALLA (${sizeSystem.code})',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: variantsAsync.when(
                          loading: () =>
                              const Center(child: CircularProgressIndicator()),
                          error: (e, _) => Center(child: Text('Error: $e')),
                          data: (variants) {
                            if (variants.isEmpty) {
                              return const Center(
                                child: Text('Sin variantes disponibles.'),
                              );
                            }
                            return ListView.separated(
                              controller: scrollCtrl,
                              itemCount: variants.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, i) {
                                final v = variants[i];
                                final displaySize =
                                    SizeConverter.formatDisplaySize(
                                  originalSize: v.originalSize,
                                  category: product.sizeCategory,
                                  gender: product.gender,
                                  originalSystem: product.baseSizeSystem,
                                  targetSystem: sizeSystem,
                                  variantCustomMap: v.sizeMap,
                                );
                                final available = v.availableStock;
                                final unitPrice = v.salePriceOverride ??
                                    product.effectiveSalePrice;

                                return EditorialCard(
                                  backgroundColor: available > 0
                                      ? AppColors.pureWhite
                                      : AppColors.surfaceCream,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  onTap: available <= 0
                                      ? null
                                      : () {
                                          ref
                                              .read(posCartProvider.notifier)
                                              .addItem(
                                                PosCartItem(
                                                  productId: product.id,
                                                  variantId: v.id,
                                                  productName: product.name,
                                                  reference: product.reference,
                                                  color: v.color,
                                                  originalSize: v.originalSize,
                                                  displaySize: displaySize,
                                                  sku: v.sku,
                                                  unitSalePrice: unitPrice,
                                                  maxAvailableStock: available,
                                                  quantity: 1,
                                                  unitType: product.unitType,
                                                  imageUrl: product
                                                          .imageUrls.isNotEmpty
                                                      ? product.imageUrls.first
                                                      : null,
                                                ),
                                              );
                                          Navigator.pop(sheetCtx);
                                          setState(() {
                                            _searchCtrl.clear();
                                            _searchQuery = '';
                                          });
                                        },
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${v.color} · Talla $displaySize',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall,
                                            ),
                                            Text(
                                              v.sku,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      available <= 0
                                          ? StatusBadge.outOfStock('Agotado')
                                          : StatusBadge.inStock(
                                              '${product.formatStock(available)} disp.'),
                                      const SizedBox(width: 8),
                                      const Icon(
                                        Icons.add_circle_outline,
                                        size: 20,
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _openCustomerPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.pureWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (sheetCtx) {
        return Consumer(
          builder: (context, ref, _) {
            final customers =
                ref.watch(customersStreamProvider).asData?.value ?? const [];
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Seleccionar Cliente',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      leading: const Icon(Icons.person_off_outlined),
                      title: const Text('Cliente general (sin registro)'),
                      onTap: () {
                        ref.read(posCartProvider.notifier).setCustomer(null);
                        Navigator.pop(sheetCtx);
                      },
                    ),
                    const Divider(),
                    if (customers.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Aún no tienes clientes guardados. Puedes crearlos en la pestaña Clientes.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: customers.length,
                          itemBuilder: (_, i) {
                            final c = customers[i];
                            return ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: Text(c.fullName),
                              subtitle: c.phone.isNotEmpty
                                  ? Text(c.phone)
                                  : null,
                              onTap: () {
                                ref
                                    .read(posCartProvider.notifier)
                                    .setCustomer(c);
                                Navigator.pop(sheetCtx);
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  List<SalePaymentEntry> _buildPayments(int netTotal) {
    if (!_mixedPayment) {
      final label = switch (_singleMethod) {
        'transfer' => 'Transferencia / Nequi',
        'card' => 'Tarjeta / Datáfono',
        _ => 'Efectivo',
      };
      return [
        SalePaymentEntry(method: _singleMethod, label: label, amount: netTotal),
      ];
    }

    final list = <SalePaymentEntry>[];
    final cash = _parseInt(_cashCtrl.text);
    final transfer = _parseInt(_transferCtrl.text);
    final card = _parseInt(_cardCtrl.text);
    if (cash > 0) {
      list.add(
        SalePaymentEntry(method: 'cash', label: 'Efectivo', amount: cash),
      );
    }
    if (transfer > 0) {
      list.add(
        SalePaymentEntry(
          method: 'transfer',
          label: 'Transferencia / Nequi',
          amount: transfer,
        ),
      );
    }
    if (card > 0) {
      list.add(
        SalePaymentEntry(
          method: 'card',
          label: 'Tarjeta / Datáfono',
          amount: card,
        ),
      );
    }
    return list;
  }

  Future<void> _confirmSale(PosCartState cart) async {
    if (cart.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Agrega al menos una prenda a la bolsa.')),
      );
      return;
    }

    final appUser = ref.read(currentAppUserProvider).asData?.value;
    if (appUser == null) return;

    final payments = _buildPayments(cart.netTotal);
    final covered = payments.fold<int>(0, (acc, p) => acc + p.amount);
    if (covered < cart.netTotal) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Falta cubrir ${CopFormatter.format(cart.netTotal - covered)} en el pago mixto.',
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final sale = await ref.read(salesRepositoryProvider).confirmSale(
            idempotencyKey: _pendingIdempotencyKey,
            items: cart.items,
            discountTotal: cart.effectiveDiscount,
            payments: payments,
            sellerUid: appUser.uid,
            sellerName: appUser.fullName,
            isOwner: appUser.isOwner,
            customerId: cart.selectedCustomer?.id,
            customerName: cart.selectedCustomer?.fullName,
          );

      // Limpiar carrito y generar nueva clave de idempotencia para la próxima venta
      ref.read(posCartProvider.notifier).clear();
      _discountCtrl.clear();
      _cashCtrl.clear();
      _transferCtrl.clear();
      _cardCtrl.clear();
      _pendingIdempotencyKey = _uuid.v4();

      if (!mounted) return;
      await _showSaleSuccessDialog(sale);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al confirmar venta: $e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showSaleSuccessDialog(SaleRecord sale) async {
    final store = ref.read(storeConfigProvider).asData?.value;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.inStock),
            SizedBox(width: 8),
            Text('Venta Confirmada'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Comprobante: ${sale.saleNumber}'),
            const SizedBox(height: 6),
            Text(
              'Total: ${CopFormatter.format(sale.netTotal)}',
              style: tabularCurrencyStyle(context, fontSize: 18),
            ),
            const SizedBox(height: 6),
            const Text(
              'El inventario y los movimientos se actualizaron atómicamente en Firestore.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cerrar'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              await ReceiptPdfService.shareReceipt(sale: sale, store: store);
            },
            icon: const Icon(Icons.share_outlined, size: 18),
            label: const Text('Compartir PDF / WhatsApp'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(posCartProvider);
    final products =
        ref.watch(productsStreamProvider).asData?.value ?? const <Product>[];
    final appUser = ref.watch(currentAppUserProvider).asData?.value;
    final canDiscount =
        (appUser?.isOwner ?? false) || (appUser?.permissions.canApplyDiscount ?? false);
    final theme = Theme.of(context);

    final matchingProducts = _searchQuery.isEmpty
        ? const <Product>[]
        : products.where((p) {
            final q = _searchQuery.toLowerCase();
            return p.name.toLowerCase().contains(q) ||
                p.reference.toLowerCase().contains(q) ||
                p.brand.toLowerCase().contains(q);
          }).take(6).toList();

    final mixedCovered =
        _parseInt(_cashCtrl.text) + _parseInt(_transferCtrl.text) + _parseInt(_cardCtrl.text);
    final mixedPending = (cart.netTotal - mixedCovered).clamp(0, cart.netTotal);

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          Row(
            children: [
              StatusBadge.inStock('POS CONECTADO · FIRESTORE'),
              const Spacer(),
              if (cart.items.isNotEmpty)
                TextButton(
                  onPressed: () {
                    ref.read(posCartProvider.notifier).clear();
                    _discountCtrl.clear();
                  },
                  child: const Text('Vaciar bolsa'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // Selector de cliente opcional
          EditorialCard(
            backgroundColor: AppColors.surfaceCream,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.secondaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.person_outline,
                    color: AppColors.deepAccent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cart.selectedCustomer?.fullName ??
                            'Cliente general (Opcional)',
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        cart.selectedCustomer?.phone.isNotEmpty == true
                            ? cart.selectedCustomer!.phone
                            : 'No es obligatorio para ventas rápidas',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: _openCustomerPicker,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Cambiar'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Buscador + Escáner
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  decoration: const InputDecoration(
                    hintText: 'Buscar prenda por nombre, marca o ref...',
                    prefixIcon: Icon(Icons.search, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => context.push('/scanner'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: EdgeInsets.zero,
                ),
                child: const Icon(Icons.qr_code_scanner),
              ),
            ],
          ),
          // Resultados instantáneos de búsqueda
          if (matchingProducts.isNotEmpty) ...[
            const SizedBox(height: 8),
            EditorialCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: matchingProducts.map((p) {
                  return ListTile(
                    dense: true,
                    leading: SizedBox(
                      width: 38,
                      height: 44,
                      child: ProductPhotoView(
                        source:
                            p.imageUrls.isNotEmpty ? p.imageUrls.first : null,
                      ),
                    ),
                    title: Text(p.name),
                    subtitle: Text(
                      '${p.reference} · ${CopFormatter.format(p.effectiveSalePrice)}',
                    ),
                    trailing:
                        StatusBadge.inStock(p.formatStock(p.availableStock)),
                    onTap: () => _openVariantPicker(p),
                  );
                }).toList(),
              ),
            ),
          ] else if (products.isNotEmpty && _searchQuery.isEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: products.take(8).length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final p = products[i];
                  return ActionChip(
                    avatar: const Icon(Icons.add, size: 15),
                    label: Text(p.name),
                    onPressed: () => _openVariantPicker(p),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
          EditorialSectionHeader(
            eyebrow: 'Carrito de Venta',
            title: 'Prendas en Bolsa (${cart.totalCount})',
          ),
          const SizedBox(height: 10),
          if (cart.items.isEmpty)
            const EditorialEmptyState(
              icon: Icons.shopping_bag_outlined,
              title: 'La bolsa está vacía',
              subtitle:
                  'Busca o selecciona un producto arriba para elegir su color y talla disponible.',
            )
          else
            ...cart.items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: EditorialCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 52,
                        height: 62,
                        child: ProductPhotoView(source: item.imageUrl),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.productName,
                              style: theme.textTheme.titleSmall,
                            ),
                            Text(
                              '${item.color} · Talla ${item.displaySize} · ${item.unitType.formatShort(item.quantity)}',
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              CopFormatter.format(item.lineTotal),
                              style: tabularCurrencyStyle(context, fontSize: 15),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: () => ref
                                .read(posCartProvider.notifier)
                                .updateQuantity(item.variantId, -1),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text(
                            '${item.quantity}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          IconButton(
                            onPressed: () => ref
                                .read(posCartProvider.notifier)
                                .updateQuantity(item.variantId, 1),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          // Resumen monetario COP
          EditorialCard(
            backgroundColor: AppColors.surfaceCream,
            child: Column(
              children: [
                _SummaryRow(
                  label: 'Subtotal Bruto',
                  value: CopFormatter.format(cart.subtotal),
                ),
                if (canDiscount) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: _discountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Descuento en pesos (COP)',
                      prefixText: '-\$ ',
                      isDense: true,
                    ),
                    onChanged: (v) => ref
                        .read(posCartProvider.notifier)
                        .setDiscount(_parseInt(v)),
                  ),
                ],
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TOTAL A COBRAR',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.taupe,
                            ),
                          ),
                          Text(
                            '${cart.totalCount} artículos · Precio final',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      CopFormatter.format(cart.netTotal),
                      style: tabularCurrencyStyle(context, fontSize: 22),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: EditorialSectionHeader(
                  eyebrow: 'Cobro',
                  title: 'Método de Pago',
                ),
              ),
              FilterChip(
                label: const Text('Pago Mixto'),
                selected: _mixedPayment,
                onSelected: (v) => setState(() => _mixedPayment = v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!_mixedPayment)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Efectivo'),
                  selected: _singleMethod == 'cash',
                  onSelected: (_) => setState(() => _singleMethod = 'cash'),
                ),
                ChoiceChip(
                  label: const Text('Transferencia / Nequi'),
                  selected: _singleMethod == 'transfer',
                  onSelected: (_) => setState(() => _singleMethod = 'transfer'),
                ),
                ChoiceChip(
                  label: const Text('Tarjeta / Datáfono'),
                  selected: _singleMethod == 'card',
                  onSelected: (_) => setState(() => _singleMethod = 'card'),
                ),
              ],
            )
          else
            EditorialCard(
              child: Column(
                children: [
                  TextField(
                    controller: _cashCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Monto en Efectivo',
                      prefixText: '\$ ',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _transferCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Monto en Transferencia / Nequi',
                      prefixText: '\$ ',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _cardCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Monto en Tarjeta / Datáfono',
                      prefixText: '\$ ',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Text('Pendiente por cubrir:'),
                      const Spacer(),
                      Text(
                        CopFormatter.format(mixedPending),
                        style: tabularCurrencyStyle(
                          context,
                          fontSize: 14,
                          color: mixedPending == 0
                              ? AppColors.inStock
                              : AppColors.outOfStock,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _submitting ? null : () => _confirmSale(cart),
              icon: _submitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.pureWhite,
                      ),
                    )
                  : const Icon(Icons.receipt_long_outlined),
              label: Text(
                'Confirmar Venta · ${CopFormatter.format(cart.netTotal)}',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ),
        Text(
          value,
          style: tabularCurrencyStyle(
            context,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
