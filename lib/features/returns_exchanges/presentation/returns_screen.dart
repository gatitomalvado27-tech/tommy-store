import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/formatters/cop_formatter.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../inventory/domain/product_models.dart';
import '../../sales/application/pos_providers.dart';
import '../../sales/domain/sale_models.dart';
import '../data/returns_repository.dart';

class ReturnsScreen extends ConsumerStatefulWidget {
  const ReturnsScreen({super.key});

  @override
  ConsumerState<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends ConsumerState<ReturnsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final sales =
        ref.watch(recentSalesStreamProvider).asData?.value ?? const <SaleRecord>[];
    final returnsAsync = ref.watch(returnsStreamProvider);
    final appUser = ref.watch(currentAppUserProvider).asData?.value;
    final canProcess = (appUser?.isOwner ?? false) ||
        (appUser?.permissions.canProcessReturns ?? false);

    final filteredSales = _query.isEmpty
        ? sales.take(5).toList()
        : sales.where((s) {
            final q = _query.toLowerCase();
            return s.saleNumber.toLowerCase().contains(q) ||
                (s.customerName ?? '').toLowerCase().contains(q);
          }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Cambios y Devoluciones')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          const EditorialSectionHeader(
            eyebrow: 'Postventa · Historial Inmutable',
            title: 'Buscar Venta para Cambio o Devolución',
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() => _query = v.trim()),
            decoration: const InputDecoration(
              hintText: 'Buscar por nro. venta (ej. V-2026...) o cliente...',
              prefixIcon: Icon(Icons.search, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          if (!canProcess)
            const EditorialCard(
              backgroundColor: AppColors.surfaceCream,
              child: Text(
                'Tu cuenta no tiene permiso para procesar cambios o devoluciones. Solicita autorización al propietario.',
              ),
            )
          else if (filteredSales.isEmpty)
            const EditorialEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Sin ventas disponibles',
              subtitle:
                  'Cuando registres ventas en el POS, aparecerán aquí para gestionar cambios de talla o devoluciones.',
            )
          else
            ...filteredSales.map(
              (sale) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EditorialCard(
                  padding: const EdgeInsets.all(12),
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => _ProcessReturnDialog(sale: sale),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sale.saleNumber,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              '${sale.totalPieces} uds · ${sale.customerName ?? 'Cliente general'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Text(
                        CopFormatter.format(sale.netTotal, includeSuffix: false),
                        style: tabularCurrencyStyle(context, fontSize: 14),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 18),
          const EditorialSectionHeader(
            eyebrow: 'Trazabilidad',
            title: 'Historial de Cambios y Devoluciones',
          ),
          const SizedBox(height: 10),
          returnsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Error: $e'),
            data: (records) {
              if (records.isEmpty) {
                return const EditorialEmptyState(
                  icon: Icons.swap_horiz_rounded,
                  title: 'Sin movimientos registrados',
                  subtitle:
                      'Cada cambio de talla o devolución queda enlazado a su venta original sin alterarla.',
                );
              }
              return Column(
                children: records
                    .map(
                      (r) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: EditorialCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  StatusBadge.role(
                                    r.type == 'exchange'
                                        ? 'CAMBIO'
                                        : 'DEVOLUCIÓN',
                                  ),
                                  const Spacer(),
                                  if (r.createdAt != null)
                                    Text(
                                      DateFormat('dd/MM HH:mm')
                                          .format(r.createdAt!),
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                r.reason,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                r.type == 'exchange'
                                    ? 'Diferencia: ${CopFormatter.format(r.differenceAmount)} · Por ${r.performedByName}'
                                    : 'Reembolso: ${CopFormatter.format(r.refundAmount)} · Por ${r.performedByName}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ProcessReturnDialog extends ConsumerStatefulWidget {
  const _ProcessReturnDialog({required this.sale});

  final SaleRecord sale;

  @override
  ConsumerState<_ProcessReturnDialog> createState() =>
      _ProcessReturnDialogState();
}

class _ProcessReturnDialogState extends ConsumerState<_ProcessReturnDialog> {
  final _reasonCtrl = TextEditingController();
  int _selectedItemIndex = 0;
  bool _isExchange = true;
  bool _isResellable = true;
  Product? _replacementProduct;
  ProductVariant? _replacementVariant;
  bool _saving = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.sale.items;
    final products =
        ref.watch(productsStreamProvider).asData?.value ?? const <Product>[];
    final repVariants = _replacementProduct == null
        ? const <ProductVariant>[]
        : (ref
                .watch(productVariantsProvider(_replacementProduct!.id))
                .asData
                ?.value ??
            const <ProductVariant>[]);

    final selectedItem = items.isNotEmpty ? items[_selectedItemIndex] : null;
    final returnedPrice =
        (selectedItem?['unitSalePrice'] as num?)?.toInt() ?? 0;
    final replacementPrice = _replacementVariant?.salePriceOverride ??
        _replacementProduct?.effectiveSalePrice ??
        0;
    final diff = _isExchange ? (replacementPrice - returnedPrice) : -returnedPrice;

    return AlertDialog(
      title: Text('Venta ${widget.sale.saleNumber}'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (items.isNotEmpty)
                DropdownButtonFormField<int>(
                  initialValue: _selectedItemIndex,
                  decoration:
                      const InputDecoration(labelText: 'Prenda devuelta'),
                  items: List.generate(items.length, (i) {
                    final it = items[i];
                    return DropdownMenuItem(
                      value: i,
                      child: Text(
                        '${it['name']} (${it['color']} / ${it['displaySize'] ?? it['originalSize']})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedItemIndex = v);
                  },
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Cambio de talla / prenda'),
                    selected: _isExchange,
                    onSelected: (_) => setState(() => _isExchange = true),
                  ),
                  ChoiceChip(
                    label: const Text('Devolución'),
                    selected: !_isExchange,
                    onSelected: (_) => setState(() => _isExchange = false),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Buen estado (vuelve a stock)'),
                    selected: _isResellable,
                    onSelected: (_) => setState(() => _isResellable = true),
                  ),
                  ChoiceChip(
                    label: const Text('Dañado (NO vuelve a venta)'),
                    selected: !_isResellable,
                    onSelected: (_) => setState(() => _isResellable = false),
                  ),
                ],
              ),
              if (_isExchange) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<Product>(
                  initialValue: _replacementProduct,
                  decoration:
                      const InputDecoration(labelText: 'Nuevo producto *'),
                  items: products
                      .map((p) => DropdownMenuItem(value: p, child: Text(p.name)))
                      .toList(),
                  onChanged: (v) => setState(() {
                    _replacementProduct = v;
                    _replacementVariant = null;
                  }),
                ),
                if (_replacementProduct != null) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ProductVariant>(
                    initialValue: _replacementVariant,
                    decoration:
                        const InputDecoration(labelText: 'Nueva talla / color *'),
                    items: repVariants
                        .where((v) => v.availableStock > 0)
                        .map(
                          (v) => DropdownMenuItem(
                            value: v,
                            child: Text(
                              '${v.color} · ${v.originalSize} (${v.availableStock} disp.)',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _replacementVariant = v),
                  ),
                ],
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Motivo *',
                  hintText: 'Ej. Cambio de talla 38 por 39',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _isExchange
                    ? (diff >= 0
                        ? 'Cliente paga diferencia: ${CopFormatter.format(diff)}'
                        : 'Devolver al cliente: ${CopFormatter.format(diff.abs())}')
                    : 'Valor a devolver: ${CopFormatter.format(returnedPrice)}',
                style: tabularCurrencyStyle(context, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  final appUser =
                      ref.read(currentAppUserProvider).asData?.value;
                  if (selectedItem == null || appUser == null) return;
                  if (_isExchange &&
                      (_replacementProduct == null ||
                          _replacementVariant == null)) {
                    return;
                  }
                  setState(() => _saving = true);
                  try {
                    await ref
                        .read(returnsRepositoryProvider)
                        .processReturnOrExchange(
                          saleId: widget.sale.id,
                          saleNumber: widget.sale.saleNumber,
                          returnedProductId:
                              selectedItem['productId'].toString(),
                          returnedVariantId:
                              selectedItem['variantId'].toString(),
                          returnedSku: selectedItem['sku']?.toString() ?? '',
                          returnedItemLabel:
                              '${selectedItem['name']} (${selectedItem['color']} / ${selectedItem['originalSize']})',
                          returnedUnitPrice: returnedPrice,
                          quantity: 1,
                          isResellable: _isResellable,
                          reason: _reasonCtrl.text,
                          performedByUid: appUser.uid,
                          performedByName: appUser.fullName,
                          replacementProductId: _replacementProduct?.id,
                          replacementVariantId: _replacementVariant?.id,
                          replacementSku: _replacementVariant?.sku,
                          replacementItemLabel: _replacementProduct != null &&
                                  _replacementVariant != null
                              ? '${_replacementProduct!.name} (${_replacementVariant!.color} / ${_replacementVariant!.originalSize})'
                              : null,
                          replacementUnitPrice:
                              _isExchange ? replacementPrice : null,
                        );
                    if (context.mounted) {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Cambio/devolución procesado atómicamente.',
                          ),
                        ),
                      );
                    }
                  } catch (e) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e')),
                      );
                    }
                  }
                },
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}
