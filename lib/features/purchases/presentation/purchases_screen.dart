import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/formatters/cop_formatter.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../inventory/domain/product_models.dart';
import '../data/purchases_repository.dart';

class PurchasesScreen extends ConsumerWidget {
  const PurchasesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suppliersAsync = ref.watch(suppliersStreamProvider);
    final purchasesAsync = ref.watch(purchasesStreamProvider);
    final isOwner = ref.watch(isRealOwnerProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Compras y Proveedores'),
          bottom: const TabBar(
            labelColor: AppColors.inkPrimary,
            unselectedLabelColor: AppColors.deepAccent,
            indicatorColor: AppColors.inkPrimary,
            tabs: [
              Tab(text: 'Compras'),
              Tab(text: 'Proveedores'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // TAB 1: Compras
            purchasesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (purchases) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: EditorialSectionHeader(
                            eyebrow: 'Promedio Ponderado · Solo Dueño',
                            title: 'Historial de Compras',
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => const _RecordPurchaseDialog(),
                          ),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Compra'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (purchases.isEmpty)
                      EditorialEmptyState(
                        icon: Icons.local_shipping_outlined,
                        title: 'Sin compras registradas',
                        subtitle:
                            'Registra ingresos de mercancía para sumar existencias y recalcular el costo Promedio Ponderado.',
                        actionLabel: 'Registrar Compra',
                        onAction: () => showDialog<void>(
                          context: context,
                          builder: (_) => const _RecordPurchaseDialog(),
                        ),
                      )
                    else
                      ...purchases.map(
                        (p) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: EditorialCard(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        p.supplierName,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                    ),
                                    Text(
                                      CopFormatter.format(p.totalAmount),
                                      style: tabularCurrencyStyle(
                                        context,
                                        fontSize: 15,
                                      ),
                                    ),
                                    if (isOwner)
                                      IconButton(
                                        tooltip: 'Editar o eliminar compra',
                                        onPressed: () => showDialog<void>(
                                          context: context,
                                          builder: (_) =>
                                              _EditPurchaseDialog(purchase: p),
                                        ),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 20,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${p.invoiceNumber.isEmpty ? 'Sin factura' : 'Fact. ${p.invoiceNumber}'}'
                                  '${p.freightCost > 0 ? ' · Flete ${CopFormatter.format(p.freightCost, includeSuffix: false)}' : ''}'
                                  '${p.purchaseDate != null ? ' · ${DateFormat('dd/MM/yyyy').format(p.purchaseDate!)}' : ''}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (p.items.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    p.items
                                        .map((i) =>
                                            '${i['qty']}x ${i['productName']} (${i['sku']})')
                                        .join(', '),
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            // TAB 2: Proveedores
            suppliersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (suppliers) {
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: EditorialSectionHeader(
                            eyebrow: 'Directorio · Solo Dueño',
                            title: 'Proveedores',
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => const _CreateSupplierDialog(),
                          ),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Proveedor'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (suppliers.isEmpty)
                      EditorialEmptyState(
                        icon: Icons.business_outlined,
                        title: 'Sin proveedores registrados',
                        subtitle:
                            'Crea tus proveedores de ropa, calzado y accesorios antes de registrar compras.',
                        actionLabel: 'Nuevo Proveedor',
                        onAction: () => showDialog<void>(
                          context: context,
                          builder: (_) => const _CreateSupplierDialog(),
                        ),
                      )
                    else
                      ...suppliers.map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: EditorialCard(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                const Icon(Icons.store_outlined),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        s.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                      Text(
                                        [
                                          if (s.contactName.isNotEmpty)
                                            s.contactName,
                                          if (s.phone.isNotEmpty) s.phone,
                                        ].join(' · '),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                StatusBadge.inStock('Activo'),
                                IconButton(
                                  tooltip: 'Editar proveedor',
                                  onPressed: () => showDialog<void>(
                                    context: context,
                                    builder: (_) =>
                                        _CreateSupplierDialog(existing: s),
                                  ),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateSupplierDialog extends ConsumerStatefulWidget {
  const _CreateSupplierDialog({this.existing});

  final Supplier? existing;

  @override
  ConsumerState<_CreateSupplierDialog> createState() =>
      _CreateSupplierDialogState();
}

class _CreateSupplierDialogState extends ConsumerState<_CreateSupplierDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _nitCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    _nameCtrl = TextEditingController(text: s?.name ?? '');
    _contactCtrl = TextEditingController(text: s?.contactName ?? '');
    _phoneCtrl = TextEditingController(text: s?.phone ?? '');
    _nitCtrl = TextEditingController(text: s?.nit ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    _phoneCtrl.dispose();
    _nitCtrl.dispose();
    super.dispose();
  }

  Future<void> _deleteSupplier() async {
    final s = widget.existing;
    if (s == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar proveedor'),
        content: Text('¿Seguro que deseas eliminar a "${s.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.outOfStock),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref.read(purchasesRepositoryProvider).deleteSupplier(s.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al eliminar: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Editar Proveedor' : 'Nuevo Proveedor'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration:
                    const InputDecoration(labelText: 'Nombre / Empresa *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _contactCtrl,
                decoration:
                    const InputDecoration(labelText: 'Persona de contacto'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Teléfono'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nitCtrl,
                decoration: const InputDecoration(labelText: 'NIT (opcional)'),
              ),
              if (isEdit) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _deleteSupplier,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.outOfStock,
                      side: const BorderSide(color: AppColors.outOfStock),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Eliminar proveedor'),
                  ),
                ),
              ],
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
                  if (_nameCtrl.text.trim().isEmpty) return;
                  setState(() => _saving = true);
                  try {
                    final repo = ref.read(purchasesRepositoryProvider);
                    if (isEdit) {
                      await repo.updateSupplier(
                        supplierId: widget.existing!.id,
                        name: _nameCtrl.text,
                        contactName: _contactCtrl.text,
                        phone: _phoneCtrl.text,
                        nit: _nitCtrl.text,
                      );
                    } else {
                      await repo.createSupplier(
                        name: _nameCtrl.text,
                        contactName: _contactCtrl.text,
                        phone: _phoneCtrl.text,
                        nit: _nitCtrl.text,
                      );
                    }
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e')),
                      );
                    }
                  }
                },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _RecordPurchaseDialog extends ConsumerStatefulWidget {
  const _RecordPurchaseDialog();

  @override
  ConsumerState<_RecordPurchaseDialog> createState() =>
      _RecordPurchaseDialogState();
}

class _RecordPurchaseDialogState extends ConsumerState<_RecordPurchaseDialog> {
  final _invoiceCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '5');
  final _unitCostCtrl = TextEditingController();
  final _freightCtrl = TextEditingController(text: '0');

  Supplier? _supplier;
  Product? _product;
  ProductVariant? _variant;
  bool _saving = false;

  @override
  void dispose() {
    _invoiceCtrl.dispose();
    _qtyCtrl.dispose();
    _unitCostCtrl.dispose();
    _freightCtrl.dispose();
    super.dispose();
  }

  int _parseInt(String raw) =>
      int.tryParse(raw.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final suppliers =
        ref.watch(suppliersStreamProvider).asData?.value ?? const <Supplier>[];
    final products =
        ref.watch(productsStreamProvider).asData?.value ?? const <Product>[];
    final variants = _product == null
        ? const <ProductVariant>[]
        : (ref.watch(productVariantsProvider(_product!.id)).asData?.value ??
            const <ProductVariant>[]);

    return AlertDialog(
      title: const Text('Registrar Compra'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (suppliers.isEmpty)
                const Text(
                  'Primero crea al menos un proveedor en la pestaña Proveedores.',
                )
              else ...[
                DropdownButtonFormField<Supplier>(
                  initialValue: _supplier,
                  decoration: const InputDecoration(labelText: 'Proveedor *'),
                  items: suppliers
                      .map((s) => DropdownMenuItem(value: s, child: Text(s.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _supplier = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _invoiceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nro. Factura / Remisión',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<Product>(
                  initialValue: _product,
                  decoration: const InputDecoration(labelText: 'Producto *'),
                  items: products
                      .map((p) => DropdownMenuItem(value: p, child: Text(p.name)))
                      .toList(),
                  onChanged: (v) => setState(() {
                    _product = v;
                    _variant = null;
                  }),
                ),
                if (_product != null) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ProductVariant>(
                    initialValue: _variant,
                    decoration:
                        const InputDecoration(labelText: 'Variante (Color/Talla) *'),
                    items: variants
                        .map(
                          (v) => DropdownMenuItem(
                            value: v,
                            child: Text(
                              '${v.color} · Talla ${v.originalSize} (${_product!.formatStock(v.stock)})',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _variant = v),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _qtyCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          labelText: (_product?.isFootwear ?? false)
                              ? 'Cant. pares *'
                              : 'Cantidad *',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _unitCostCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: InputDecoration(
                          labelText: (_product?.isFootwear ?? false)
                              ? 'Costo / par *'
                              : 'Costo u. *',
                          prefixText: '\$ ',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _freightCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Flete / Transporte (opcional)',
                    prefixText: '\$ ',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        if (suppliers.isNotEmpty)
          FilledButton(
            onPressed: _saving
                ? null
                : () async {
                    final appUser =
                        ref.read(currentAppUserProvider).asData?.value;
                    final qty = _parseInt(_qtyCtrl.text);
                    final unitCost = _parseInt(_unitCostCtrl.text);
                    final freight = _parseInt(_freightCtrl.text);
                    if (_supplier == null ||
                        _product == null ||
                        _variant == null ||
                        qty <= 0 ||
                        unitCost <= 0 ||
                        appUser == null) {
                      return;
                    }
                    setState(() => _saving = true);
                    try {
                      await ref.read(purchasesRepositoryProvider).recordPurchase(
                            supplier: _supplier!,
                            invoiceNumber: _invoiceCtrl.text,
                            productId: _product!.id,
                            productName: _product!.name,
                            variantId: _variant!.id,
                            sku: _variant!.sku,
                            quantity: qty,
                            unitCost: unitCost,
                            freightCost: freight,
                            performedByUid: appUser.uid,
                            performedByName: appUser.fullName,
                          );
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Compra registrada: stock y costo promedio actualizados.',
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
            child: const Text('Guardar Compra'),
          ),
      ],
    );
  }
}

class _EditPurchaseDialog extends ConsumerStatefulWidget {
  const _EditPurchaseDialog({required this.purchase});

  final PurchaseRecord purchase;

  @override
  ConsumerState<_EditPurchaseDialog> createState() =>
      _EditPurchaseDialogState();
}

class _EditPurchaseDialogState extends ConsumerState<_EditPurchaseDialog> {
  late final TextEditingController _invoiceCtrl;
  late final TextEditingController _subtotalCtrl;
  late final TextEditingController _freightCtrl;
  late final TextEditingController _notesCtrl;
  late String _status;
  bool _saving = false;

  static const _validStatuses = <String>[
    'draft',
    'ordered',
    'received',
    'partial',
    'paid',
    'cancelled',
  ];

  @override
  void initState() {
    super.initState();
    final p = widget.purchase;
    _invoiceCtrl = TextEditingController(text: p.invoiceNumber);
    _subtotalCtrl = TextEditingController(text: '${p.subtotal}');
    _freightCtrl = TextEditingController(text: '${p.freightCost}');
    _notesCtrl = TextEditingController(text: p.notes);
    _status = _validStatuses.contains(p.status) ? p.status : 'received';
  }

  @override
  void dispose() {
    _invoiceCtrl.dispose();
    _subtotalCtrl.dispose();
    _freightCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int _parseInt(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<void> _deletePurchase() async {
    final appUser = ref.read(currentAppUserProvider).asData?.value;
    if (appUser == null || !appUser.isOwner) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar compra'),
        content: Text(
          '¿Seguro que deseas eliminar la compra de ${widget.purchase.supplierName} por ${CopFormatter.format(widget.purchase.totalAmount)}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.outOfStock),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref.read(purchasesRepositoryProvider).deletePurchase(
            purchaseId: widget.purchase.id,
            performedByUid: appUser.uid,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al eliminar compra: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = _parseInt(_subtotalCtrl);
    final freight = _parseInt(_freightCtrl);
    final total = subtotal + freight;

    return AlertDialog(
      title: Text('Editar Compra · ${widget.purchase.supplierName}'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _invoiceCtrl,
                decoration:
                    const InputDecoration(labelText: 'Número de factura'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _subtotalCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Subtotal (COP)',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _freightCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Flete (COP)',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Estado'),
                items: const [
                  DropdownMenuItem(value: 'received', child: Text('Recibida')),
                  DropdownMenuItem(value: 'paid', child: Text('Pagada')),
                  DropdownMenuItem(value: 'partial', child: Text('Pago parcial')),
                  DropdownMenuItem(value: 'ordered', child: Text('Ordenada')),
                  DropdownMenuItem(value: 'draft', child: Text('Borrador')),
                  DropdownMenuItem(value: 'cancelled', child: Text('Cancelada')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _status = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Observaciones'),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCream,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.borderSand),
                ),
                child: Text(
                  'Total Compra: ${CopFormatter.format(total)}',
                  style: tabularCurrencyStyle(context, fontSize: 13),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _deletePurchase,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.outOfStock,
                    side: const BorderSide(color: AppColors.outOfStock),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Eliminar compra'),
                ),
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
                  if (appUser == null || !appUser.isOwner) return;
                  setState(() => _saving = true);
                  try {
                    await ref.read(purchasesRepositoryProvider).updatePurchase(
                          purchaseId: widget.purchase.id,
                          invoiceNumber: _invoiceCtrl.text,
                          subtotal: subtotal,
                          freightCost: freight,
                          status: _status,
                          notes: _notesCtrl.text,
                          performedByUid: appUser.uid,
                        );
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error al guardar compra: $e')),
                      );
                    }
                  }
                },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
