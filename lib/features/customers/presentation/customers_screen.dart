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
import '../../layaways_credits/data/layaways_credits_repository.dart';
import '../data/customers_repository.dart';

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final customersAsync = ref.watch(customersStreamProvider);
    final layawaysAsync = ref.watch(layawaysStreamProvider);
    final creditsAsync = ref.watch(creditsStreamProvider);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        body: Column(
          children: [
            Container(
              color: AppColors.pureWhite,
              child: const TabBar(
                labelColor: AppColors.inkPrimary,
                unselectedLabelColor: AppColors.deepAccent,
                indicatorColor: AppColors.inkPrimary,
                tabs: [
                  Tab(text: 'Clientes'),
                  Tab(text: 'Apartados'),
                  Tab(text: 'Créditos'),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: TabBarView(
                children: [
                  // TAB 1: CLIENTES
                  customersAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(child: Text('Error: $e')),
                    data: (customers) {
                      final filtered = _query.isEmpty
                          ? customers
                          : customers.where((c) {
                              final q = _query.toLowerCase();
                              return c.fullName.toLowerCase().contains(q) ||
                                  c.phone.toLowerCase().contains(q);
                            }).toList();

                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  onChanged: (v) =>
                                      setState(() => _query = v.trim()),
                                  decoration: const InputDecoration(
                                    hintText: 'Buscar por nombre o teléfono...',
                                    prefixIcon: Icon(Icons.search, size: 20),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => const _CreateCustomerDialog(),
                                ),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Cliente'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (filtered.isEmpty)
                            EditorialEmptyState(
                              icon: Icons.people_outline,
                              title: 'Sin clientes registrados',
                              subtitle:
                                  'Agrega clientes para llevar su historial de compras, apartados y créditos.',
                              actionLabel: 'Nuevo Cliente',
                              onAction: () => showDialog<void>(
                                context: context,
                                builder: (_) => const _CreateCustomerDialog(),
                              ),
                            )
                          else
                            ...filtered.map(
                              (c) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: EditorialCard(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        backgroundColor:
                                            AppColors.secondaryContainer,
                                        foregroundColor: AppColors.deepAccent,
                                        child: Text(
                                          c.fullName.isNotEmpty
                                              ? c.fullName[0].toUpperCase()
                                              : '?',
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              c.fullName,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleSmall,
                                            ),
                                            if (c.phone.isNotEmpty)
                                              Text(
                                                c.phone,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                          ],
                                        ),
                                      ),
                                      StatusBadge.inStock('Activo'),
                                      IconButton(
                                        tooltip: 'Editar cliente',
                                        onPressed: () => showDialog<void>(
                                          context: context,
                                          builder: (_) =>
                                              _CreateCustomerDialog(existing: c),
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
                  // TAB 2: APARTADOS (con stock reservado)
                  layawaysAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(child: Text('Error: $e')),
                    data: (layaways) {
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: EditorialSectionHeader(
                                  eyebrow: 'Stock Reservado',
                                  title: 'Apartados',
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => const _CreateLayawayDialog(),
                                ),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Apartado'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (layaways.isEmpty)
                            EditorialEmptyState(
                              icon: Icons.bookmark_border,
                              title: 'Sin apartados activos',
                              subtitle:
                                  'Al crear un apartado, la talla queda reservada automáticamente para no venderla dos veces.',
                              actionLabel: 'Nuevo Apartado',
                              onAction: () => showDialog<void>(
                                context: context,
                                builder: (_) => const _CreateLayawayDialog(),
                              ),
                            )
                          else
                            ...layaways.map(
                              (l) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _LayawayCard(layaway: l),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  // TAB 3: CRÉDITOS
                  creditsAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(child: Text('Error: $e')),
                    data: (credits) {
                      return ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: EditorialSectionHeader(
                                  eyebrow: 'Cartera de Clientes',
                                  title: 'Créditos',
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => const _CreateCreditDialog(),
                                ),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('Crédito'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (credits.isEmpty)
                            EditorialEmptyState(
                              icon: Icons.handshake_outlined,
                              title: 'Sin créditos registrados',
                              subtitle:
                                  'Lleva el control de saldos pendientes, abonos y alertas de vencimiento.',
                              actionLabel: 'Registrar Crédito',
                              onAction: () => showDialog<void>(
                                context: context,
                                builder: (_) => const _CreateCreditDialog(),
                              ),
                            )
                          else
                            ...credits.map(
                              (cr) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _CreditCard(credit: cr),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LayawayCard extends ConsumerWidget {
  const _LayawayCard({required this.layaway});

  final LayawayRecord layaway;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = ref.watch(isRealOwnerProvider);
    final statusBadge = layaway.status == 'completed'
        ? StatusBadge.inStock('Completado')
        : layaway.status == 'cancelled'
            ? StatusBadge.outOfStock('Cancelado')
            : layaway.isOverdue
                ? StatusBadge.outOfStock('Vencido')
                : StatusBadge.lowStock('Activo');

    final itemLabel = layaway.items.isNotEmpty
        ? (layaway.items.first['label']?.toString() ?? '')
        : '';

    return EditorialCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  layaway.customerName,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              statusBadge,
              if (isOwner)
                IconButton(
                  tooltip: 'Editar o eliminar apartado',
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _EditLayawayDialog(layaway: layaway),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
            ],
          ),
          if (itemLabel.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(itemLabel, style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Abonado: ${CopFormatter.format(layaway.paidAmount, includeSuffix: false)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Text(
                'Saldo: ${CopFormatter.format(layaway.remainingAmount)}',
                style: tabularCurrencyStyle(context, fontSize: 14),
              ),
            ],
          ),
          if (layaway.dueDate != null) ...[
            const SizedBox(height: 4),
            Text(
              'Vence: ${DateFormat('dd/MM/yyyy').format(layaway.dueDate!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (layaway.status == 'active') ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      await ref
                          .read(layawaysCreditsRepositoryProvider)
                          .cancelLayaway(layaway);
                    },
                    child: const Text('Cancelar y liberar'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => _AddPaymentDialog(
                        title: 'Abonar Apartado',
                        maxAmount: layaway.remainingAmount,
                        onConfirm: (amount, method) async {
                          final u =
                              ref.read(currentAppUserProvider).asData?.value;
                          if (u == null) return;
                          await ref
                              .read(layawaysCreditsRepositoryProvider)
                              .addLayawayPayment(
                                layaway: layaway,
                                amount: amount,
                                method: method,
                                performedByUid: u.uid,
                                performedByName: u.fullName,
                              );
                        },
                      ),
                    ),
                    child: const Text('Registrar Abono'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CreditCard extends ConsumerWidget {
  const _CreditCard({required this.credit});

  final CreditRecord credit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = ref.watch(isRealOwnerProvider);
    final badge = credit.status == 'paid'
        ? StatusBadge.inStock('Pagado')
        : credit.isOverdue
            ? StatusBadge.outOfStock('Vencido')
            : StatusBadge.lowStock('Pendiente');

    return EditorialCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  credit.customerName,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              badge,
              if (isOwner)
                IconButton(
                  tooltip: 'Editar o eliminar crédito',
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _EditCreditDialog(credit: credit),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
            ],
          ),
          if (credit.notes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(credit.notes, style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Pagado: ${CopFormatter.format(credit.paidAmount, includeSuffix: false)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Text(
                'Saldo: ${CopFormatter.format(credit.remainingAmount)}',
                style: tabularCurrencyStyle(context, fontSize: 14),
              ),
            ],
          ),
          if (credit.status != 'paid') ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => _AddPaymentDialog(
                    title: 'Abonar Crédito',
                    maxAmount: credit.remainingAmount,
                    onConfirm: (amount, method) async {
                      final u = ref.read(currentAppUserProvider).asData?.value;
                      if (u == null) return;
                      await ref
                          .read(layawaysCreditsRepositoryProvider)
                          .addCreditPayment(
                            credit: credit,
                            amount: amount,
                            method: method,
                            receivedByUid: u.uid,
                          );
                    },
                  ),
                ),
                child: const Text('Registrar Abono'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CreateCustomerDialog extends ConsumerStatefulWidget {
  const _CreateCustomerDialog({this.existing});

  final Customer? existing;

  @override
  ConsumerState<_CreateCustomerDialog> createState() =>
      _CreateCustomerDialogState();
}

class _CreateCustomerDialogState extends ConsumerState<_CreateCustomerDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _docCtrl;
  late final TextEditingController _addressCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    _nameCtrl = TextEditingController(text: c?.fullName ?? '');
    _phoneCtrl = TextEditingController(text: c?.phone ?? '');
    _docCtrl = TextEditingController(text: c?.documentNumber ?? '');
    _addressCtrl = TextEditingController(text: c?.address ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _docCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _deleteCustomer() async {
    final c = widget.existing;
    if (c == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar cliente'),
        content: Text('¿Seguro que deseas eliminar a "${c.fullName}"?'),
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
      await ref.read(customersRepositoryProvider).deleteCustomer(c.id);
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
    final isOwner = ref.watch(isRealOwnerProvider);

    return AlertDialog(
      title: Text(isEdit ? 'Editar Cliente' : 'Nuevo Cliente'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration:
                    const InputDecoration(labelText: 'Nombre completo *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration:
                    const InputDecoration(labelText: 'WhatsApp / Teléfono'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _docCtrl,
                decoration:
                    const InputDecoration(labelText: 'Cédula / ID (opcional)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _addressCtrl,
                decoration:
                    const InputDecoration(labelText: 'Dirección (opcional)'),
              ),
              if (isEdit && isOwner) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _deleteCustomer,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.outOfStock,
                      side: const BorderSide(color: AppColors.outOfStock),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Eliminar cliente'),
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
                    final repo = ref.read(customersRepositoryProvider);
                    if (isEdit) {
                      await repo.updateCustomer(
                        customerId: widget.existing!.id,
                        fullName: _nameCtrl.text,
                        phone: _phoneCtrl.text,
                        documentNumber: _docCtrl.text,
                        address: _addressCtrl.text,
                      );
                    } else {
                      await repo.createCustomer(
                        fullName: _nameCtrl.text,
                        phone: _phoneCtrl.text,
                        documentNumber: _docCtrl.text,
                        address: _addressCtrl.text,
                      );
                    }
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    setState(() => _saving = false);
                  }
                },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _CreateLayawayDialog extends ConsumerStatefulWidget {
  const _CreateLayawayDialog();

  @override
  ConsumerState<_CreateLayawayDialog> createState() =>
      _CreateLayawayDialogState();
}

class _CreateLayawayDialogState extends ConsumerState<_CreateLayawayDialog> {
  final _depositCtrl = TextEditingController();
  Customer? _customer;
  Product? _product;
  ProductVariant? _variant;
  bool _saving = false;

  @override
  void dispose() {
    _depositCtrl.dispose();
    super.dispose();
  }

  int _parseInt(String raw) =>
      int.tryParse(raw.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final customers =
        ref.watch(customersStreamProvider).asData?.value ?? const <Customer>[];
    final products =
        ref.watch(productsStreamProvider).asData?.value ?? const <Product>[];
    final variants = _product == null
        ? const <ProductVariant>[]
        : (ref.watch(productVariantsProvider(_product!.id)).asData?.value ??
            const <ProductVariant>[]);

    return AlertDialog(
      title: const Text('Nuevo Apartado'),
      content: SizedBox(
        width: 350,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (customers.isEmpty)
                const Text('Primero crea al menos un cliente en la pestaña Clientes.')
              else ...[
                DropdownButtonFormField<Customer>(
                  initialValue: _customer,
                  decoration: const InputDecoration(labelText: 'Cliente *'),
                  items: customers
                      .map((c) =>
                          DropdownMenuItem(value: c, child: Text(c.fullName)))
                      .toList(),
                  onChanged: (v) => setState(() => _customer = v),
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
                        const InputDecoration(labelText: 'Variante a reservar *'),
                    items: variants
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
                    onChanged: (v) => setState(() => _variant = v),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _depositCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Abono inicial (COP)',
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
        if (customers.isNotEmpty)
          FilledButton(
            onPressed: _saving
                ? null
                : () async {
                    final u = ref.read(currentAppUserProvider).asData?.value;
                    if (_customer == null ||
                        _product == null ||
                        _variant == null ||
                        u == null) {
                      return;
                    }
                    setState(() => _saving = true);
                    try {
                      final total = _variant!.salePriceOverride ??
                          _product!.effectiveSalePrice;
                      await ref
                          .read(layawaysCreditsRepositoryProvider)
                          .createLayaway(
                            customerId: _customer!.id,
                            customerName: _customer!.fullName,
                            productId: _product!.id,
                            variantId: _variant!.id,
                            sku: _variant!.sku,
                            itemLabel:
                                '${_product!.name} (${_variant!.color} / ${_variant!.originalSize})',
                            quantity: 1,
                            totalAmount: total,
                            initialDeposit: _parseInt(_depositCtrl.text),
                            dueDate: DateTime.now().add(const Duration(days: 30)),
                            createdByUid: u.uid,
                          );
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
            child: const Text('Reservar'),
          ),
      ],
    );
  }
}

class _CreateCreditDialog extends ConsumerStatefulWidget {
  const _CreateCreditDialog();

  @override
  ConsumerState<_CreateCreditDialog> createState() =>
      _CreateCreditDialogState();
}

class _CreateCreditDialogState extends ConsumerState<_CreateCreditDialog> {
  final _totalCtrl = TextEditingController();
  final _paidCtrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();
  Customer? _customer;
  bool _saving = false;

  @override
  void dispose() {
    _totalCtrl.dispose();
    _paidCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int _parseInt(String raw) =>
      int.tryParse(raw.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  @override
  Widget build(BuildContext context) {
    final customers =
        ref.watch(customersStreamProvider).asData?.value ?? const <Customer>[];

    return AlertDialog(
      title: const Text('Registrar Crédito'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (customers.isEmpty)
                const Text('Primero crea al menos un cliente.')
              else ...[
                DropdownButtonFormField<Customer>(
                  initialValue: _customer,
                  decoration: const InputDecoration(labelText: 'Cliente *'),
                  items: customers
                      .map((c) =>
                          DropdownMenuItem(value: c, child: Text(c.fullName)))
                      .toList(),
                  onChanged: (v) => setState(() => _customer = v),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _totalCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Valor total del crédito *',
                    prefixText: '\$ ',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _paidCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Abono inicial',
                    prefixText: '\$ ',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(labelText: 'Detalle / Nota'),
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
        if (customers.isNotEmpty)
          FilledButton(
            onPressed: _saving
                ? null
                : () async {
                    final u = ref.read(currentAppUserProvider).asData?.value;
                    final total = _parseInt(_totalCtrl.text);
                    if (_customer == null || total <= 0 || u == null) return;
                    setState(() => _saving = true);
                    try {
                      await ref
                          .read(layawaysCreditsRepositoryProvider)
                          .createCredit(
                            customerId: _customer!.id,
                            customerName: _customer!.fullName,
                            totalAmount: total,
                            initialPayment: _parseInt(_paidCtrl.text),
                            dueDate: DateTime.now().add(const Duration(days: 30)),
                            createdByUid: u.uid,
                            notes: _notesCtrl.text,
                          );
                      if (context.mounted) Navigator.pop(context);
                    } catch (e) {
                      setState(() => _saving = false);
                    }
                  },
            child: const Text('Guardar'),
          ),
      ],
    );
  }
}

class _AddPaymentDialog extends StatefulWidget {
  const _AddPaymentDialog({
    required this.title,
    required this.maxAmount,
    required this.onConfirm,
  });

  final String title;
  final int maxAmount;
  final Future<void> Function(int amount, String method) onConfirm;

  @override
  State<_AddPaymentDialog> createState() => _AddPaymentDialogState();
}

class _AddPaymentDialogState extends State<_AddPaymentDialog> {
  final _amountCtrl = TextEditingController();
  String _method = 'cash';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _amountCtrl.text = '${widget.maxAmount}';
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _amountCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Valor del abono (máx ${CopFormatter.format(widget.maxAmount)})',
              prefixText: '\$ ',
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _method,
            decoration: const InputDecoration(labelText: 'Método de pago'),
            items: const [
              DropdownMenuItem(value: 'cash', child: Text('Efectivo')),
              DropdownMenuItem(value: 'transfer', child: Text('Transferencia / Nequi')),
              DropdownMenuItem(value: 'card', child: Text('Tarjeta / Datáfono')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _method = v);
            },
          ),
        ],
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
                  final val = int.tryParse(
                        _amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                      ) ??
                      0;
                  if (val <= 0) return;
                  setState(() => _saving = true);
                  await widget.onConfirm(val, _method);
                  if (context.mounted) Navigator.pop(context);
                },
          child: const Text('Confirmar Abono'),
        ),
      ],
    );
  }
}

class _EditLayawayDialog extends ConsumerStatefulWidget {
  const _EditLayawayDialog({required this.layaway});

  final LayawayRecord layaway;

  @override
  ConsumerState<_EditLayawayDialog> createState() => _EditLayawayDialogState();
}

class _EditLayawayDialogState extends ConsumerState<_EditLayawayDialog> {
  late final TextEditingController _totalCtrl;
  late final TextEditingController _paidCtrl;
  late final TextEditingController _notesCtrl;
  late String _status;
  bool _saving = false;

  static const _validStatuses = <String>[
    'active',
    'completed',
    'cancelled',
    'expired',
  ];

  @override
  void initState() {
    super.initState();
    _totalCtrl = TextEditingController(text: '${widget.layaway.totalAmount}');
    _paidCtrl = TextEditingController(text: '${widget.layaway.paidAmount}');
    _notesCtrl = TextEditingController(text: widget.layaway.notes);
    _status = _validStatuses.contains(widget.layaway.status)
        ? widget.layaway.status
        : 'active';
  }

  @override
  void dispose() {
    _totalCtrl.dispose();
    _paidCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int _parseInt(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<void> _deleteLayaway() async {
    final appUser = ref.read(currentAppUserProvider).asData?.value;
    if (appUser == null || !appUser.isOwner) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar apartado'),
        content: Text(
          '¿Seguro que deseas eliminar el apartado de ${widget.layaway.customerName}? Si estaba activo, se liberará el stock reservado.',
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
      await ref.read(layawaysCreditsRepositoryProvider).deleteLayaway(
            layaway: widget.layaway,
            performedByUid: appUser.uid,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al eliminar apartado: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _parseInt(_totalCtrl);
    final paid = _parseInt(_paidCtrl).clamp(0, total);
    final remaining = total - paid;

    return AlertDialog(
      title: Text('Editar Apartado · ${widget.layaway.customerName}'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _totalCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Valor Total',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _paidCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Abonado',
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
                  DropdownMenuItem(value: 'active', child: Text('Activo')),
                  DropdownMenuItem(
                    value: 'completed',
                    child: Text('Completado'),
                  ),
                  DropdownMenuItem(
                    value: 'cancelled',
                    child: Text('Cancelado'),
                  ),
                  DropdownMenuItem(value: 'expired', child: Text('Vencido')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _status = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Notas'),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Saldo pendiente: ${CopFormatter.format(remaining)}',
                  style: tabularCurrencyStyle(context, fontSize: 13),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _deleteLayaway,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.outOfStock,
                    side: const BorderSide(color: AppColors.outOfStock),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Eliminar apartado'),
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
                    await ref
                        .read(layawaysCreditsRepositoryProvider)
                        .updateLayaway(
                          layawayId: widget.layaway.id,
                          totalAmount: total,
                          paidAmount: paid,
                          status: _status,
                          notes: _notesCtrl.text,
                          performedByUid: appUser.uid,
                        );
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error al guardar apartado: $e')),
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

class _EditCreditDialog extends ConsumerStatefulWidget {
  const _EditCreditDialog({required this.credit});

  final CreditRecord credit;

  @override
  ConsumerState<_EditCreditDialog> createState() => _EditCreditDialogState();
}

class _EditCreditDialogState extends ConsumerState<_EditCreditDialog> {
  late final TextEditingController _totalCtrl;
  late final TextEditingController _paidCtrl;
  late final TextEditingController _notesCtrl;
  late String _status;
  bool _saving = false;

  static const _validStatuses = <String>[
    'active',
    'paid',
    'overdue',
    'cancelled',
    'defaulted',
  ];

  @override
  void initState() {
    super.initState();
    _totalCtrl = TextEditingController(text: '${widget.credit.totalAmount}');
    _paidCtrl = TextEditingController(text: '${widget.credit.paidAmount}');
    _notesCtrl = TextEditingController(text: widget.credit.notes);
    _status = _validStatuses.contains(widget.credit.status)
        ? widget.credit.status
        : 'active';
  }

  @override
  void dispose() {
    _totalCtrl.dispose();
    _paidCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int _parseInt(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<void> _deleteCredit() async {
    final appUser = ref.read(currentAppUserProvider).asData?.value;
    if (appUser == null || !appUser.isOwner) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar crédito'),
        content: Text(
          '¿Seguro que deseas eliminar el crédito de ${widget.credit.customerName}?',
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
      await ref.read(layawaysCreditsRepositoryProvider).deleteCredit(
            creditId: widget.credit.id,
            performedByUid: appUser.uid,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al eliminar crédito: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _parseInt(_totalCtrl);
    final paid = _parseInt(_paidCtrl).clamp(0, total);
    final remaining = total - paid;

    return AlertDialog(
      title: Text('Editar Crédito · ${widget.credit.customerName}'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _totalCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Valor Total',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _paidCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Pagado',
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
                  DropdownMenuItem(value: 'active', child: Text('Pendiente')),
                  DropdownMenuItem(value: 'paid', child: Text('Pagado')),
                  DropdownMenuItem(value: 'overdue', child: Text('Vencido')),
                  DropdownMenuItem(
                    value: 'cancelled',
                    child: Text('Cancelado'),
                  ),
                  DropdownMenuItem(
                    value: 'defaulted',
                    child: Text('Incobrable'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _status = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(labelText: 'Concepto / Notas'),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Saldo pendiente: ${CopFormatter.format(remaining)}',
                  style: tabularCurrencyStyle(context, fontSize: 13),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _deleteCredit,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.outOfStock,
                    side: const BorderSide(color: AppColors.outOfStock),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Eliminar crédito'),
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
                    await ref
                        .read(layawaysCreditsRepositoryProvider)
                        .updateCredit(
                          creditId: widget.credit.id,
                          totalAmount: total,
                          paidAmount: paid,
                          status: _status,
                          notes: _notesCtrl.text,
                          performedByUid: appUser.uid,
                        );
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error al guardar crédito: $e')),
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
