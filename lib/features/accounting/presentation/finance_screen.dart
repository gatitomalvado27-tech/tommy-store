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
import '../../returns_exchanges/data/returns_repository.dart';
import '../../sales/application/pos_providers.dart';
import '../../sales/domain/sale_models.dart';
import '../data/accounting_repository.dart';

class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({super.key});

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> {
  String _period = 'Mes'; // 'Hoy' | 'Semana' | 'Mes' | 'Todo'
  bool _syncing = false;

  bool _inPeriod(DateTime? dt) {
    if (_period == 'Todo' || dt == null) return true;
    final now = DateTime.now();
    return switch (_period) {
      'Hoy' => dt.year == now.year && dt.month == now.month && dt.day == now.day,
      'Semana' => now.difference(dt).inDays <= 7,
      'Mes' => dt.year == now.year && dt.month == now.month,
      _ => true,
    };
  }

  Future<void> _syncSellerSales() async {
    setState(() => _syncing = true);
    try {
      final count =
          await ref.read(accountingRepositoryProvider).syncPendingSellerSales();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? 'Todas las ventas ya tienen su costo (CMV) sincronizado.'
                : 'Se sincronizaron $count ventas de vendedores con sus costos.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al sincronizar: $e')),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sales =
        ref.watch(recentSalesStreamProvider).asData?.value ?? const <SaleRecord>[];
    final financials = ref.watch(saleFinancialsStreamProvider).asData?.value ??
        const <SaleFinancialRecord>[];
    final expenses =
        ref.watch(expensesStreamProvider).asData?.value ?? const <ExpenseRecord>[];
    final returns = ref.watch(returnsStreamProvider).asData?.value ??
        const <ReturnExchangeRecord>[];
    final products =
        ref.watch(productsStreamProvider).asData?.value ?? const <Product>[];
    final variantCosts =
        ref.watch(allVariantCostsProvider).asData?.value ?? const <VariantCost>[];
    final sessions = ref.watch(cashSessionsStreamProvider).asData?.value ??
        const <CashSessionRecord>[];

    final pendingSyncCount = sales.where((s) => !s.financialsSynced).length;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Contabilidad y Finanzas'),
          actions: [
            if (pendingSyncCount > 0)
              TextButton.icon(
                onPressed: _syncing ? null : _syncSellerSales,
                icon: const Icon(Icons.sync, size: 18),
                label: Text('Sincronizar ($pendingSyncCount)'),
              ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            labelColor: AppColors.inkPrimary,
            unselectedLabelColor: AppColors.deepAccent,
            indicatorColor: AppColors.inkPrimary,
            tabs: [
              Tab(text: 'Rentabilidad'),
              Tab(text: 'Gastos'),
              Tab(text: 'Caja'),
              Tab(text: 'Valor Stock'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildProfitabilityTab(
              context,
              sales: sales.where((s) => _inPeriod(s.createdAt)).toList(),
              financials:
                  financials.where((f) => _inPeriod(f.saleDate)).toList(),
              expenses: expenses.where((e) => _inPeriod(e.date)).toList(),
              returns: returns.where((r) => _inPeriod(r.createdAt)).toList(),
              pendingSyncCount: pendingSyncCount,
            ),
            _buildExpensesTab(context, expenses),
            _buildCashDrawerTab(context, sessions, sales, expenses),
            _buildInventoryValuationTab(context, products, variantCosts),
          ],
        ),
      ),
    );
  }

  Widget _buildProfitabilityTab(
    BuildContext context, {
    required List<SaleRecord> sales,
    required List<SaleFinancialRecord> financials,
    required List<ExpenseRecord> expenses,
    required List<ReturnExchangeRecord> returns,
    required int pendingSyncCount,
  }) {
    final grossSales = sales.fold<int>(0, (acc, s) => acc + s.subtotal);
    final discounts = sales.fold<int>(0, (acc, s) => acc + s.discountTotal);
    final refunds = returns.fold<int>(0, (acc, r) => acc + r.refundAmount);
    final netSales = (grossSales - discounts - refunds).clamp(0, 1000000000);
    final totalCogs = financials.fold<int>(0, (acc, f) => acc + f.totalCost);
    final grossProfit = netSales - totalCogs;
    final operatingExpenses =
        expenses.fold<int>(0, (acc, e) => acc + e.amount);
    final netProfit = grossProfit - operatingExpenses;
    final netMarginPct = netSales > 0 ? (netProfit / netSales) * 100 : 0.0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const EditorialSectionHeader(
          eyebrow: 'Estado de Resultados · Solo Propietario',
          title: 'Balance y Rentabilidad',
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: ['Hoy', 'Semana', 'Mes', 'Todo']
              .map(
                (p) => ChoiceChip(
                  label: Text(p),
                  selected: _period == p,
                  onSelected: (_) => setState(() => _period = p),
                ),
              )
              .toList(),
        ),
        if (pendingSyncCount > 0) ...[
          const SizedBox(height: 12),
          EditorialCard(
            backgroundColor: AppColors.lowStockSurface,
            borderColor: AppColors.lowStock,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.sync_problem, color: AppColors.lowStock),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Hay $pendingSyncCount venta(s) de vendedores sin calcular su CMV. Toca Sincronizar para actualizar la utilidad.',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: _syncing ? null : _syncSellerSales,
                  child: const Text('Sincronizar'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        EditorialCard(
          child: Column(
            children: [
              _FinanceRow(
                'Ventas brutas (${sales.length} ops)',
                CopFormatter.format(grossSales),
              ),
              _FinanceRow('(-) Descuentos', CopFormatter.format(discounts)),
              _FinanceRow('(-) Devoluciones', CopFormatter.format(refunds)),
              const Divider(height: 18),
              _FinanceRow(
                'Ventas netas',
                CopFormatter.format(netSales),
                isBold: true,
              ),
              _FinanceRow(
                '(-) Costo de mercancía vendida (CMV)',
                CopFormatter.format(totalCogs),
              ),
              const Divider(height: 18),
              _FinanceRow(
                'Utilidad bruta',
                CopFormatter.format(grossProfit),
                isBold: true,
              ),
              _FinanceRow(
                '(-) Gastos operativos (${expenses.length})',
                CopFormatter.format(operatingExpenses),
              ),
              const Divider(height: 18),
              _FinanceRow(
                'UTILIDAD NETA (${netMarginPct.toStringAsFixed(1)}%)',
                CopFormatter.format(netProfit),
                isBold: true,
                highlightColor:
                    netProfit >= 0 ? AppColors.inStock : AppColors.outOfStock,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExpensesTab(
    BuildContext context,
    List<ExpenseRecord> expenses,
  ) {
    final totalExpenses = expenses.fold<int>(0, (acc, e) => acc + e.amount);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Row(
          children: [
            Expanded(
              child: EditorialSectionHeader(
                eyebrow: 'Total: ${CopFormatter.format(totalExpenses)}',
                title: 'Gastos Operativos',
              ),
            ),
            FilledButton.icon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const _ExpenseDialog(),
              ),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Gasto'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (expenses.isEmpty)
          EditorialEmptyState(
            icon: Icons.receipt_outlined,
            title: 'Sin gastos operativos registrados',
            subtitle:
                'Registra arriendo, servicios, bolsas/empaques, fletes, nómina o publicidad.',
            actionLabel: 'Registrar Gasto',
            onAction: () => showDialog<void>(
              context: context,
              builder: (_) => const _ExpenseDialog(),
            ),
          )
        else
          ...expenses.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: EditorialCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.category,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            '${e.description}${e.date != null ? ' · ${DateFormat('dd/MM/yyyy').format(e.date!)}' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      CopFormatter.format(e.amount, includeSuffix: false),
                      style: tabularCurrencyStyle(
                        context,
                        fontSize: 15,
                        color: AppColors.outOfStock,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Editar o eliminar gasto',
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => _ExpenseDialog(existing: e),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCashDrawerTab(
    BuildContext context,
    List<CashSessionRecord> sessions,
    List<SaleRecord> sales,
    List<ExpenseRecord> expenses,
  ) {
    final openSession = sessions.where((s) => s.isOpen).firstOrNull;
    final closedSessions = sessions.where((s) => !s.isOpen).toList();

    var cashSales = 0;
    var transferSales = 0;
    var cardSales = 0;
    var cashExpenses = 0;

    if (openSession != null) {
      for (final s in sales) {
        if (s.createdAt != null && !s.createdAt!.isBefore(openSession.openedAt)) {
          cashSales += s.cashAmount;
          transferSales += s.transferAmount;
          cardSales += s.cardAmount;
        }
      }
      for (final e in expenses) {
        if (e.isPaidFromCash &&
            e.date != null &&
            !e.date!.isBefore(openSession.openedAt)) {
          cashExpenses += e.amount;
        }
      }
    }

    final expectedCash = openSession == null
        ? 0
        : (openSession.openingBalance + cashSales - cashExpenses)
            .clamp(0, 1000000000);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (openSession == null)
          EditorialEmptyState(
            icon: Icons.point_of_sale_outlined,
            title: 'No hay turno de caja abierto',
            subtitle:
                'Abre la caja al iniciar el día con tu base inicial en efectivo para controlar ventas y hacer cierre diario.',
            actionLabel: 'Abrir Caja',
            onAction: () => showDialog<void>(
              context: context,
              builder: (_) => const _OpenCashDialog(),
            ),
          )
        else
          EditorialCard(
            backgroundColor: AppColors.surfaceCream,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: EditorialSectionHeader(
                        eyebrow: 'Turno Activo',
                        title: 'Control de Caja',
                      ),
                    ),
                    StatusBadge.inStock('ABIERTA'),
                  ],
                ),
                const SizedBox(height: 12),
                _FinanceRow(
                  'Saldo inicial (Base)',
                  CopFormatter.format(openSession.openingBalance),
                ),
                _FinanceRow(
                  '(+) Ventas en efectivo',
                  CopFormatter.format(cashSales),
                ),
                _FinanceRow(
                  'Transferencias / Nequi',
                  CopFormatter.format(transferSales),
                ),
                _FinanceRow(
                  'Tarjetas / Datáfono',
                  CopFormatter.format(cardSales),
                ),
                _FinanceRow(
                  '(-) Gastos pagados en efectivo',
                  CopFormatter.format(cashExpenses),
                ),
                const Divider(height: 18),
                _FinanceRow(
                  'Efectivo esperado en caja',
                  CopFormatter.format(expectedCash),
                  isBold: true,
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => _CloseCashDialog(
                        session: openSession,
                        expectedCash: expectedCash,
                        cashSales: cashSales,
                        transferSales: transferSales,
                        cardSales: cardSales,
                        cashExpenses: cashExpenses,
                      ),
                    ),
                    child: const Text('Realizar Cierre de Caja'),
                  ),
                ),
              ],
            ),
          ),
        if (closedSessions.isNotEmpty) ...[
          const SizedBox(height: 18),
          const EditorialSectionHeader(
            eyebrow: 'Historial Inmutable',
            title: 'Cierres Anteriores',
          ),
          const SizedBox(height: 10),
          ...closedSessions.map((cs) {
            final diff = cs.difference ?? 0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EditorialCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          cs.closedAt != null
                              ? DateFormat('dd/MM/yyyy HH:mm')
                                  .format(cs.closedAt!)
                              : 'Cierre',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const Spacer(),
                        diff == 0
                            ? StatusBadge.inStock('Cuadrada')
                            : StatusBadge.lowStock(
                                'Dif: ${CopFormatter.format(diff, includeSuffix: false)}',
                              ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Esperado: ${CopFormatter.format(cs.expectedBalance, includeSuffix: false)} · Contado: ${CopFormatter.format(cs.actualBalance ?? 0, includeSuffix: false)} · Por ${cs.closedByName ?? cs.openedByName}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildInventoryValuationTab(
    BuildContext context,
    List<Product> products,
    List<VariantCost> variantCosts,
  ) {
    // Promedio de costo por producto desde `variant_costs`
    final costsByProduct = <String, List<int>>{};
    for (final vc in variantCosts) {
      costsByProduct.putIfAbsent(vc.productId, () => []).add(vc.averageCost);
    }

    var totalCostValue = 0;
    var totalRetailValue = 0;
    var totalUnits = 0;

    for (final p in products) {
      totalUnits += p.totalStock;
      totalRetailValue += p.totalStock * p.effectiveSalePrice;
      final list = costsByProduct[p.id];
      final avgCost = (list == null || list.isEmpty)
          ? 0
          : (list.fold<int>(0, (a, b) => a + b) ~/ list.length);
      totalCostValue += p.totalStock * avgCost;
    }

    final projectedProfit = totalRetailValue - totalCostValue;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const EditorialSectionHeader(
          eyebrow: 'Patrimonio en Mercancía · Solo Propietario',
          title: 'Valoración del Inventario',
        ),
        const SizedBox(height: 12),
        EditorialCard(
          child: Column(
            children: [
              _FinanceRow('Total unidades en inventario', '$totalUnits uds'),
              _FinanceRow(
                'Capital invertido (Precio compra)',
                CopFormatter.format(totalCostValue),
                isBold: true,
              ),
              _FinanceRow(
                'Valor potencial (Precio venta)',
                CopFormatter.format(totalRetailValue),
                isBold: true,
              ),
              const Divider(height: 18),
              _FinanceRow(
                'Ganancia bruta potencial',
                CopFormatter.format(projectedProfit),
                isBold: true,
                highlightColor: AppColors.inStock,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ExpenseDialog extends ConsumerStatefulWidget {
  const _ExpenseDialog({this.existing});

  final ExpenseRecord? existing;

  @override
  ConsumerState<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends ConsumerState<_ExpenseDialog> {
  late String _category;
  late String _paymentMethod;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _descCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _category = (e != null && expenseCategories.contains(e.category))
        ? e.category
        : expenseCategories.first;
    _paymentMethod = e?.paymentMethod ?? 'cash';
    _amountCtrl =
        TextEditingController(text: e != null ? '${e.amount}' : '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _deleteExpense() async {
    final e = widget.existing;
    if (e == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar gasto'),
        content: Text('¿Seguro que deseas eliminar "${e.category}: ${e.description}"?'),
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
    await ref.read(accountingRepositoryProvider).deleteExpense(e.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Editar Gasto' : 'Registrar Gasto'),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: expenseCategories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Valor (COP) *',
                  prefixText: '\$ ',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Descripción *',
                  hintText: 'Ej. Arriendo local mes actual',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _paymentMethod,
                decoration: const InputDecoration(labelText: 'Pagado desde'),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Caja (Efectivo)')),
                  DropdownMenuItem(
                    value: 'transfer',
                    child: Text('Transferencia / Banco'),
                  ),
                  DropdownMenuItem(value: 'card', child: Text('Tarjeta')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _paymentMethod = v);
                },
              ),
              if (isEdit) ...[
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _deleteExpense,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.outOfStock,
                      side: const BorderSide(color: AppColors.outOfStock),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Eliminar gasto'),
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
                  final amount = int.tryParse(
                        _amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                      ) ??
                      0;
                  if (amount <= 0 || _descCtrl.text.trim().isEmpty) return;
                  setState(() => _saving = true);
                  final repo = ref.read(accountingRepositoryProvider);
                  if (isEdit) {
                    await repo.updateExpense(
                      expenseId: widget.existing!.id,
                      category: _category,
                      amount: amount,
                      description: _descCtrl.text,
                      paymentMethod: _paymentMethod,
                    );
                  } else {
                    await repo.createExpense(
                      category: _category,
                      amount: amount,
                      description: _descCtrl.text,
                      paymentMethod: _paymentMethod,
                    );
                  }
                  if (context.mounted) Navigator.pop(context);
                },
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}

class _OpenCashDialog extends ConsumerStatefulWidget {
  const _OpenCashDialog();

  @override
  ConsumerState<_OpenCashDialog> createState() => _OpenCashDialogState();
}

class _OpenCashDialogState extends ConsumerState<_OpenCashDialog> {
  final _baseCtrl = TextEditingController(text: '100000');
  bool _saving = false;

  @override
  void dispose() {
    _baseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Abrir Caja del Día'),
      content: TextField(
        controller: _baseCtrl,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
          labelText: 'Base inicial en efectivo (COP)',
          prefixText: '\$ ',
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
                  final u = ref.read(currentAppUserProvider).asData?.value;
                  if (u == null) return;
                  final base = int.tryParse(
                        _baseCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                      ) ??
                      0;
                  setState(() => _saving = true);
                  await ref.read(accountingRepositoryProvider).openCashSession(
                        openedByUid: u.uid,
                        openedByName: u.fullName,
                        openingBalance: base,
                      );
                  if (context.mounted) Navigator.pop(context);
                },
          child: const Text('Abrir Turno'),
        ),
      ],
    );
  }
}

class _CloseCashDialog extends ConsumerStatefulWidget {
  const _CloseCashDialog({
    required this.session,
    required this.expectedCash,
    required this.cashSales,
    required this.transferSales,
    required this.cardSales,
    required this.cashExpenses,
  });

  final CashSessionRecord session;
  final int expectedCash;
  final int cashSales;
  final int transferSales;
  final int cardSales;
  final int cashExpenses;

  @override
  ConsumerState<_CloseCashDialog> createState() => _CloseCashDialogState();
}

class _CloseCashDialogState extends ConsumerState<_CloseCashDialog> {
  late final TextEditingController _countedCtrl;
  final _notesCtrl = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _countedCtrl = TextEditingController(text: '${widget.expectedCash}');
  }

  @override
  void dispose() {
    _countedCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final counted = int.tryParse(
          _countedCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
        ) ??
        0;
    final diff = counted - widget.expectedCash;

    return AlertDialog(
      title: const Text('Cierre de Caja'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Efectivo esperado: ${CopFormatter.format(widget.expectedCash)}'),
          const SizedBox(height: 10),
          TextField(
            controller: _countedCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Efectivo físico contado *',
              prefixText: '\$ ',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(
            'Diferencia: ${CopFormatter.format(diff)}',
            style: tabularCurrencyStyle(
              context,
              fontSize: 14,
              color: diff == 0 ? AppColors.inStock : AppColors.outOfStock,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _notesCtrl,
            decoration:
                const InputDecoration(labelText: 'Observaciones del cierre'),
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
                  final u = ref.read(currentAppUserProvider).asData?.value;
                  if (u == null) return;
                  setState(() => _saving = true);
                  await ref.read(accountingRepositoryProvider).closeCashSession(
                        sessionId: widget.session.id,
                        closedByUid: u.uid,
                        closedByName: u.fullName,
                        expectedBalance: widget.expectedCash,
                        actualBalance: counted,
                        cashSalesTotal: widget.cashSales,
                        transferSalesTotal: widget.transferSales,
                        cardSalesTotal: widget.cardSales,
                        expensesTotal: widget.cashExpenses,
                        notes: _notesCtrl.text,
                      );
                  if (context.mounted) Navigator.pop(context);
                },
          child: const Text('Cerrar Caja'),
        ),
      ],
    );
  }
}

class _FinanceRow extends StatelessWidget {
  const _FinanceRow(
    this.label,
    this.value, {
    this.isBold = false,
    this.highlightColor,
  });

  final String label;
  final String value;
  final bool isBold;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: isBold ? FontWeight.w600 : FontWeight.w400,
                  ),
            ),
          ),
          Text(
            value,
            style: tabularCurrencyStyle(
              context,
              fontSize: isBold ? 15 : 14,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
              color: highlightColor ?? AppColors.inkPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
