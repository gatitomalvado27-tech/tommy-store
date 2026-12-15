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
    final isOwner = ref.watch(isRealOwnerProvider);

    final pendingSyncCount = sales.where((s) => !s.financialsSynced).length;
    final periodSales = sales.where((s) => _inPeriod(s.createdAt)).toList();

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Contabilidad y Finanzas'),
          actions: [
            if (isOwner && pendingSyncCount > 0)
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
              Tab(text: 'Ventas'),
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
              sales: periodSales,
              financials:
                  financials.where((f) => _inPeriod(f.saleDate)).toList(),
              expenses: expenses.where((e) => _inPeriod(e.date)).toList(),
              returns: returns.where((r) => _inPeriod(r.createdAt)).toList(),
              pendingSyncCount: pendingSyncCount,
            ),
            _buildSalesMovementsTab(
              context,
              sales: periodSales,
              financials: financials,
              isOwner: isOwner,
            ),
            _buildExpensesTab(context, expenses, isOwner: isOwner),
            _buildCashDrawerTab(
              context,
              sessions,
              sales,
              expenses,
              isOwner: isOwner,
            ),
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

  Widget _buildSalesMovementsTab(
    BuildContext context, {
    required List<SaleRecord> sales,
    required List<SaleFinancialRecord> financials,
    required bool isOwner,
  }) {
    final finBySaleId = <String, SaleFinancialRecord>{
      for (final f in financials) f.saleId: f,
    };
    final totalNet = sales.fold<int>(0, (acc, s) => acc + s.netTotal);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        EditorialSectionHeader(
          eyebrow:
              'Total ($_period): ${CopFormatter.format(totalNet)} · ${sales.length} movs',
          title: 'Movimientos de Ventas',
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
        const SizedBox(height: 14),
        if (sales.isEmpty)
          const EditorialEmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'Sin ventas en este periodo',
            subtitle:
                'Aquí aparecerán todas las ventas registradas para consultar su detalle financiero, editarlas o eliminar movimientos de prueba.',
          )
        else
          ...sales.map((s) {
            final fin = finBySaleId[s.id];
            final itemsSummary = s.items.isEmpty
                ? 'Sin ítems detallados'
                : s.items
                    .map((i) =>
                        '${i['qty'] ?? 1}x ${i['name'] ?? 'Producto'}')
                    .join(', ');
            final payParts = <String>[
              if (s.cashAmount > 0)
                'Efec ${CopFormatter.format(s.cashAmount, includeSuffix: false)}',
              if (s.transferAmount > 0)
                'Transf ${CopFormatter.format(s.transferAmount, includeSuffix: false)}',
              if (s.cardAmount > 0)
                'Tarj ${CopFormatter.format(s.cardAmount, includeSuffix: false)}',
            ];

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: EditorialCard(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${s.saleNumber}${s.customerName != null && s.customerName!.isNotEmpty ? ' · ${s.customerName}' : ''}',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              Text(
                                CopFormatter.format(
                                  s.netTotal,
                                  includeSuffix: false,
                                ),
                                style: tabularCurrencyStyle(
                                  context,
                                  fontSize: 15,
                                  color: AppColors.inStock,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            itemsSummary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            [
                              if (s.createdAt != null)
                                DateFormat('dd/MM/yyyy HH:mm')
                                    .format(s.createdAt!),
                              if (s.sellerName.isNotEmpty)
                                'Por ${s.sellerName}',
                              if (payParts.isNotEmpty) payParts.join(' + '),
                            ].join(' · '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (isOwner && fin != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              'CMV: ${CopFormatter.format(fin.totalCost, includeSuffix: false)} · Utilidad bruta: ${CopFormatter.format(fin.grossProfit, includeSuffix: false)}',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: AppColors.deepAccent),
                            ),
                          ],
                          if (s.notes.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              'Nota: ${s.notes}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (isOwner)
                      IconButton(
                        tooltip: 'Editar o eliminar venta',
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => _EditSaleFinancialDialog(
                            sale: s,
                            financial: fin,
                          ),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildExpensesTab(
    BuildContext context,
    List<ExpenseRecord> expenses, {
    required bool isOwner,
  }) {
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
            if (isOwner)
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
            actionLabel: isOwner ? 'Registrar Gasto' : null,
            onAction: isOwner
                ? () => showDialog<void>(
                      context: context,
                      builder: (_) => const _ExpenseDialog(),
                    )
                : null,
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
                    if (isOwner)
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
    List<ExpenseRecord> expenses, {
    required bool isOwner,
  }) {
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
                    if (isOwner)
                      IconButton(
                        tooltip: 'Editar o eliminar turno abierto',
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) =>
                              _EditCashSessionDialog(session: openSession),
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                      ),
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
            eyebrow: 'Historial de Caja',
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
                        if (isOwner)
                          IconButton(
                            tooltip: 'Editar o eliminar cierre',
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) =>
                                  _EditCashSessionDialog(session: cs),
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 18),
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
    try {
      final uid = ref.read(currentAppUserProvider).asData?.value?.uid;
      await ref
          .read(accountingRepositoryProvider)
          .deleteExpense(e.id, performedByUid: uid);
      if (mounted) Navigator.pop(context);
    } catch (err) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al eliminar gasto: $err')),
        );
      }
    }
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
                  final uid =
                      ref.read(currentAppUserProvider).asData?.value?.uid;
                  try {
                    if (isEdit) {
                      await repo.updateExpense(
                        expenseId: widget.existing!.id,
                        category: _category,
                        amount: amount,
                        description: _descCtrl.text,
                        paymentMethod: _paymentMethod,
                        performedByUid: uid,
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
                  } catch (err) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error al guardar gasto: $err')),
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

class _EditSaleFinancialDialog extends ConsumerStatefulWidget {
  const _EditSaleFinancialDialog({
    required this.sale,
    this.financial,
  });

  final SaleRecord sale;
  final SaleFinancialRecord? financial;

  @override
  ConsumerState<_EditSaleFinancialDialog> createState() =>
      _EditSaleFinancialDialogState();
}

class _EditSaleFinancialDialogState
    extends ConsumerState<_EditSaleFinancialDialog> {
  late final TextEditingController _subtotalCtrl;
  late final TextEditingController _discountCtrl;
  late final TextEditingController _cashCtrl;
  late final TextEditingController _transferCtrl;
  late final TextEditingController _cardCtrl;
  late final TextEditingController _costCtrl;
  late final TextEditingController _notesCtrl;
  late String _status;
  bool _saving = false;

  static const _validStatuses = <String>[
    'completed',
    'partially_returned',
    'returned',
    'exchanged',
    'voided',
  ];

  @override
  void initState() {
    super.initState();
    final s = widget.sale;
    _subtotalCtrl = TextEditingController(text: '${s.subtotal}');
    _discountCtrl = TextEditingController(text: '${s.discountTotal}');
    _cashCtrl = TextEditingController(text: '${s.cashAmount}');
    _transferCtrl = TextEditingController(text: '${s.transferAmount}');
    _cardCtrl = TextEditingController(text: '${s.cardAmount}');
    _costCtrl =
        TextEditingController(text: '${widget.financial?.totalCost ?? 0}');
    _notesCtrl = TextEditingController(text: s.notes);
    _status = _validStatuses.contains(s.status) ? s.status : 'completed';
  }

  @override
  void dispose() {
    _subtotalCtrl.dispose();
    _discountCtrl.dispose();
    _cashCtrl.dispose();
    _transferCtrl.dispose();
    _cardCtrl.dispose();
    _costCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int _parseInt(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<void> _deleteSale() async {
    final appUser = ref.read(currentAppUserProvider).asData?.value;
    if (appUser == null || !appUser.isOwner) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar venta'),
        content: Text(
          '¿Seguro que deseas eliminar la venta ${widget.sale.saleNumber} por ${CopFormatter.format(widget.sale.netTotal)}? Se eliminará del balance y del historial financiero.',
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
      await ref.read(salesRepositoryProvider).deleteSaleAndFinancials(
            saleId: widget.sale.id,
            saleNumber: widget.sale.saleNumber,
            performedByUid: appUser.uid,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al eliminar venta: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = _parseInt(_subtotalCtrl);
    final discount = _parseInt(_discountCtrl).clamp(0, subtotal);
    final net = subtotal - discount;
    final cost = _parseInt(_costCtrl);
    final grossProfit = net - cost;

    return AlertDialog(
      title: Text('Editar Venta ${widget.sale.saleNumber}'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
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
                      controller: _discountCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Descuento',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _costCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Costo Mercancía Vendida (CMV)',
                  prefixText: '\$ ',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _cashCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Efectivo',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _transferCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Transf.',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _cardCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Tarjeta',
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
                  DropdownMenuItem(
                    value: 'completed',
                    child: Text('Completada'),
                  ),
                  DropdownMenuItem(
                    value: 'partially_returned',
                    child: Text('Devolución parcial'),
                  ),
                  DropdownMenuItem(value: 'returned', child: Text('Devuelta')),
                  DropdownMenuItem(
                    value: 'exchanged',
                    child: Text('Cambiada'),
                  ),
                  DropdownMenuItem(value: 'voided', child: Text('Anulada')),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Neto: ${CopFormatter.format(net)}',
                      style: tabularCurrencyStyle(context, fontSize: 13),
                    ),
                    Text(
                      'Utilidad Bruta: ${CopFormatter.format(grossProfit)}',
                      style: tabularCurrencyStyle(
                        context,
                        fontSize: 13,
                        color: grossProfit >= 0
                            ? AppColors.inStock
                            : AppColors.outOfStock,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _deleteSale,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.outOfStock,
                    side: const BorderSide(color: AppColors.outOfStock),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Eliminar venta'),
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
                        .read(salesRepositoryProvider)
                        .updateSaleAndFinancials(
                          saleId: widget.sale.id,
                          saleNumber: widget.sale.saleNumber,
                          subtotal: _parseInt(_subtotalCtrl),
                          discountTotal: _parseInt(_discountCtrl),
                          cashAmount: _parseInt(_cashCtrl),
                          transferAmount: _parseInt(_transferCtrl),
                          cardAmount: _parseInt(_cardCtrl),
                          totalCost: _parseInt(_costCtrl),
                          status: _status,
                          notes: _notesCtrl.text,
                          performedByUid: appUser.uid,
                          hasExistingFinancialDoc: widget.financial != null,
                          originalSaleDate: widget.sale.createdAt,
                        );
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error al guardar venta: $e')),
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

class _EditCashSessionDialog extends ConsumerStatefulWidget {
  const _EditCashSessionDialog({required this.session});

  final CashSessionRecord session;

  @override
  ConsumerState<_EditCashSessionDialog> createState() =>
      _EditCashSessionDialogState();
}

class _EditCashSessionDialogState
    extends ConsumerState<_EditCashSessionDialog> {
  late final TextEditingController _openingCtrl;
  late final TextEditingController _cashCtrl;
  late final TextEditingController _transferCtrl;
  late final TextEditingController _cardCtrl;
  late final TextEditingController _expensesCtrl;
  late final TextEditingController _actualCtrl;
  late final TextEditingController _notesCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final cs = widget.session;
    _openingCtrl = TextEditingController(text: '${cs.openingBalance}');
    _cashCtrl = TextEditingController(text: '${cs.cashSalesTotal}');
    _transferCtrl = TextEditingController(text: '${cs.transferSalesTotal}');
    _cardCtrl = TextEditingController(text: '${cs.cardSalesTotal}');
    _expensesCtrl = TextEditingController(text: '${cs.expensesTotal}');
    _actualCtrl = TextEditingController(
      text: cs.actualBalance != null ? '${cs.actualBalance}' : '0',
    );
    _notesCtrl = TextEditingController(text: cs.notes);
  }

  @override
  void dispose() {
    _openingCtrl.dispose();
    _cashCtrl.dispose();
    _transferCtrl.dispose();
    _cardCtrl.dispose();
    _expensesCtrl.dispose();
    _actualCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  int _parseInt(TextEditingController c) =>
      int.tryParse(c.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  Future<void> _deleteSession() async {
    final appUser = ref.read(currentAppUserProvider).asData?.value;
    if (appUser == null || !appUser.isOwner) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar sesión de caja'),
        content: const Text(
          '¿Seguro que deseas eliminar este registro de caja del historial?',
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
      await ref.read(accountingRepositoryProvider).deleteCashSession(
            sessionId: widget.session.id,
            performedByUid: appUser.uid,
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al eliminar sesión: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isClosed = !widget.session.isOpen;
    final opening = _parseInt(_openingCtrl);
    final cash = _parseInt(_cashCtrl);
    final exp = _parseInt(_expensesCtrl);
    final expected = (opening + cash - exp).clamp(0, 1000000000);
    final actual = _parseInt(_actualCtrl);
    final diff = actual - expected;

    return AlertDialog(
      title: Text(isClosed ? 'Editar Cierre de Caja' : 'Editar Caja Abierta'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _openingCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Base inicial (COP)',
                  prefixText: '\$ ',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _cashCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Ventas Efectivo',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _expensesCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Gastos Efectivo',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _transferCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Transferencias',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _cardCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Tarjetas',
                        prefixText: '\$ ',
                      ),
                    ),
                  ),
                ],
              ),
              if (isClosed) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _actualCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Efectivo físico contado',
                    prefixText: '\$ ',
                  ),
                ),
              ],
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Esperado en caja: ${CopFormatter.format(expected)}',
                      style: tabularCurrencyStyle(context, fontSize: 13),
                    ),
                    if (isClosed)
                      Text(
                        'Diferencia: ${CopFormatter.format(diff)}',
                        style: tabularCurrencyStyle(
                          context,
                          fontSize: 13,
                          color: diff == 0
                              ? AppColors.inStock
                              : AppColors.outOfStock,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _deleteSession,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.outOfStock,
                    side: const BorderSide(color: AppColors.outOfStock),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Eliminar sesión de caja'),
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
                    await ref.read(accountingRepositoryProvider).updateCashSession(
                          sessionId: widget.session.id,
                          openingBalance: opening,
                          cashSalesTotal: cash,
                          transferSalesTotal: _parseInt(_transferCtrl),
                          cardSalesTotal: _parseInt(_cardCtrl),
                          expensesTotal: exp,
                          actualBalance: isClosed ? actual : null,
                          isClosed: isClosed,
                          notes: _notesCtrl.text,
                          performedByUid: appUser.uid,
                        );
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error al guardar caja: $e')),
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
