import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/formatters/cop_formatter.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../accounting/data/accounting_repository.dart';
import '../../auth/application/auth_providers.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../sales/application/pos_providers.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  int _chartPeriod = 0;

  @override
  Widget build(BuildContext context) {
    final isRealOwner = ref.watch(isRealOwnerProvider);
    final showFinancialUi = ref.watch(showOwnerFinancialUiProvider);
    final discreteMode = ref.watch(ownerDiscreteModeProvider);
    final appUser = ref.watch(currentAppUserProvider).asData?.value;
    final theme = Theme.of(context);

    final greetingName = appUser?.fullName.split(' ').first ?? '';
    final products = ref.watch(productsStreamProvider).asData?.value ?? const [];
    final recentSales =
        ref.watch(recentSalesStreamProvider).asData?.value ?? const [];
    final financials =
        ref.watch(saleFinancialsStreamProvider).asData?.value ?? const [];
    final expenses = ref.watch(expensesStreamProvider).asData?.value ?? const [];
    final variantCosts =
        ref.watch(allVariantCostsProvider).asData?.value ?? const [];

    final now = DateTime.now();
    final todaySales = recentSales.where((s) {
      final d = s.createdAt;
      return d != null &&
          d.year == now.year &&
          d.month == now.month &&
          d.day == now.day;
    }).toList();

    final monthSales = recentSales.where((s) {
      final d = s.createdAt;
      return d != null && d.year == now.year && d.month == now.month;
    }).toList();

    final monthFinancials = financials.where((f) {
      final d = f.saleDate;
      return d != null && d.year == now.year && d.month == now.month;
    }).toList();

    final monthExpensesList = expenses.where((e) {
      final d = e.date;
      return d != null && d.year == now.year && d.month == now.month;
    }).toList();

    final todayRevenue =
        todaySales.fold<int>(0, (acc, s) => acc + s.netTotal);
    final todayPieces =
        todaySales.fold<int>(0, (acc, s) => acc + s.totalPieces);
    final monthRevenue =
        monthSales.fold<int>(0, (acc, s) => acc + s.netTotal);
    final monthCogs =
        monthFinancials.fold<int>(0, (acc, f) => acc + f.totalCost);
    final monthExpensesTotal =
        monthExpensesList.fold<int>(0, (acc, e) => acc + e.amount);
    final monthNetProfit = monthRevenue - monthCogs - monthExpensesTotal;
    final monthMarginPct =
        monthRevenue > 0 ? (monthNetProfit / monthRevenue) * 100 : 0.0;

    final costsByProduct = <String, List<int>>{};
    for (final vc in variantCosts) {
      costsByProduct.putIfAbsent(vc.productId, () => []).add(vc.averageCost);
    }
    var capitalInStock = 0;
    for (final p in products) {
      final list = costsByProduct[p.id];
      final avg = (list == null || list.isEmpty)
          ? 0
          : (list.fold<int>(0, (a, b) => a + b) ~/ list.length);
      capitalInStock += p.totalStock * avg;
    }

    final totalStockUnits =
        products.fold<int>(0, (acc, p) => acc + p.totalStock);
    final outOfStockRefs = products.where((p) => p.availableStock <= 0).length;
    final lowStockRefs = products
        .where((p) => p.availableStock > 0 && p.availableStock <= 2)
        .length;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          Row(
            children: [
              Expanded(
                child: EditorialSectionHeader(
                  eyebrow: showFinancialUi
                      ? 'Panel Ejecutivo'
                      : 'Panel Operativo',
                  title: greetingName.isNotEmpty
                      ? 'Hola, $greetingName'
                      : 'Resumen de Tienda',
                ),
              ),
              StatusBadge.inStock('ACTIVO'),
            ],
          ),
          // SOLO el Dueño real puede alternar el modo discreto (ocultar cifras
          // financieras si atiende junto a clientes). Un vendedor jamás ve esto.
          if (isRealOwner) ...[
            const SizedBox(height: 12),
            _OwnerDiscreteSwitch(
              showFinancial: !discreteMode,
              onChanged: (showFinancial) => ref
                  .read(ownerDiscreteModeProvider.notifier)
                  .setDiscrete(!showFinancial),
            ),
          ],
          const SizedBox(height: 14),
          if (showFinancialUi) ...[
            _buildOwnerPrivilegeBanner(theme),
            const SizedBox(height: 14),
            _buildOwnerKpiGrid(
              context,
              todayRevenue: todayRevenue,
              todayPieces: todayPieces,
              todayCount: todaySales.length,
              monthNetProfit: monthNetProfit,
              monthMarginPct: monthMarginPct,
            ),
            const SizedBox(height: 12),
            _buildCapitalInStockCard(
              context,
              totalStockUnits: totalStockUnits,
              capitalInStock: capitalInStock,
            ),
            const SizedBox(height: 16),
            _buildStockAlertsCard(
              context,
              outOfStockRefs: outOfStockRefs,
              lowStockRefs: lowStockRefs,
            ),
            const SizedBox(height: 16),
            _buildSalesRhythmCard(context, recentSales),
            const SizedBox(height: 16),
            _buildCashFlowSummaryCard(
              context,
              monthExpenses: monthExpensesTotal,
              monthNetProfit: monthNetProfit,
            ),
          ] else ...[
            _buildSellerQuickActions(context),
            const SizedBox(height: 16),
            _buildStockAlertsCard(
              context,
              isSeller: true,
              outOfStockRefs: outOfStockRefs,
              lowStockRefs: lowStockRefs,
            ),
            const SizedBox(height: 16),
            const EditorialEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Tus ventas del turno',
              subtitle:
                  'Aquí aparecerán las ventas que registres hoy. La información de costos, utilidades y balances es exclusiva del propietario.',
            ),
          ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/pos'),
        backgroundColor: AppColors.charcoal,
        foregroundColor: AppColors.pureWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Nuevo / Escanear'),
      ),
    );
  }

  Widget _buildOwnerPrivilegeBanner(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.secondaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderSand),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.verified_user_outlined,
            color: AppColors.deepAccent,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Acceso Privilegiado · Modo Propietario',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  'Rentabilidad confidencial, costos de adquisición, inventario valorizado y balances bloqueados para vendedores en Firestore.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOwnerKpiGrid(
    BuildContext context, {
    required int todayRevenue,
    required int todayPieces,
    required int todayCount,
    required int monthNetProfit,
    required double monthMarginPct,
  }) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                label: 'VENTAS HOY',
                value: CopFormatter.format(todayRevenue, includeSuffix: false),
                caption: 'COP · $todayCount ventas hoy',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiTile(
                label: 'PRENDAS',
                value: '$todayPieces piezas',
                caption: 'Unidades vendidas hoy',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _KpiTile(
                label: 'RECAUDADO',
                value: CopFormatter.format(todayRevenue, includeSuffix: false),
                caption: 'Cobrado hoy en POS',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _KpiTile(
                label: 'UTILIDAD NETA (MES)',
                value: CopFormatter.format(monthNetProfit, includeSuffix: false),
                caption: 'Margen · ${monthMarginPct.toStringAsFixed(0)}%',
                isDark: true,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCapitalInStockCard(
    BuildContext context, {
    required int totalStockUnits,
    required int capitalInStock,
  }) {
    return EditorialCard(
      backgroundColor: AppColors.surfaceCream,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      onTap: () => context.push('/finance'),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.pureWhite,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.borderSand),
            ),
            child: const Icon(
              Icons.inventory_outlined,
              size: 20,
              color: AppColors.charcoal,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CAPITAL EN STOCK (COSTO)',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.taupe,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  CopFormatter.format(capitalInStock),
                  style: tabularCurrencyStyle(context, fontSize: 16),
                ),
              ],
            ),
          ),
          StatusBadge.role('$totalStockUnits uds'),
        ],
      ),
    );
  }

  Widget _buildStockAlertsCard(
    BuildContext context, {
    bool isSeller = false,
    required int outOfStockRefs,
    required int lowStockRefs,
  }) {
    return EditorialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.outOfStockSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  Icons.priority_high_rounded,
                  color: AppColors.outOfStock,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Atención Requerida en Stock',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      '$outOfStockRefs referencias agotadas · $lowStockRefs en stock bajo',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!isSeller) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => context.push('/purchases'),
                icon: const Icon(Icons.local_shipping_outlined, size: 18),
                label: const Text('Ir a Compras y Proveedores'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSalesRhythmCard(BuildContext context, List recentSales) {
    final labels = ['Hoy', 'Sem', 'Mes'];
    final now = DateTime.now();
    final buckets = List<int>.filled(7, 0);
    for (final s in recentSales) {
      final d = s.createdAt as DateTime?;
      if (d == null) continue;
      final daysAgo = now.difference(d).inDays;
      if (daysAgo >= 0 && daysAgo < 7) {
        buckets[6 - daysAgo] += (s.netTotal as int);
      }
    }
    final maxBucket = buckets.reduce((a, b) => a > b ? a : b);

    return EditorialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: EditorialSectionHeader(
                  eyebrow: 'Desempeño (Últimos 7 días)',
                  title: 'Ritmo de Ventas',
                ),
              ),
              SegmentedButton<int>(
                segments: List.generate(
                  labels.length,
                  (i) => ButtonSegment(value: i, label: Text(labels[i])),
                ),
                selected: {_chartPeriod},
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onSelectionChanged: (s) =>
                    setState(() => _chartPeriod = s.first),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 130,
            child: maxBucket <= 0
                ? Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCream,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.softDivider),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.bar_chart_rounded,
                          size: 32,
                          color: AppColors.taupe,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Sin ventas registradas en los últimos 7 días',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  )
                : BarChart(
                    BarChartData(
                      maxY: maxBucket * 1.2,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: const FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        topTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                      ),
                      barGroups: List.generate(7, (i) {
                        return BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: buckets[i].toDouble(),
                              width: 18,
                              color: i == 6
                                  ? AppColors.charcoal
                                  : AppColors.borderSand,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCashFlowSummaryCard(
    BuildContext context, {
    required int monthExpenses,
    required int monthNetProfit,
  }) {
    return EditorialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: EditorialSectionHeader(
                  eyebrow: 'Control Operativo',
                  title: 'Flujo de Caja & Gastos',
                ),
              ),
              monthNetProfit >= 0
                  ? StatusBadge.inStock('SOLVENTE')
                  : StatusBadge.outOfStock('DÉFICIT'),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceCream,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.softDivider),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gastos Mes',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        CopFormatter.format(monthExpenses, includeSuffix: false),
                        style: tabularCurrencyStyle(context, fontSize: 17),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Utilidad Neta Mes',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        CopFormatter.format(monthNetProfit, includeSuffix: false),
                        style: tabularCurrencyStyle(
                          context,
                          fontSize: 17,
                          color: monthNetProfit >= 0
                              ? AppColors.inStock
                              : AppColors.outOfStock,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.push('/finance'),
              icon: const Icon(Icons.account_balance_wallet_outlined, size: 18),
              label: const Text('Abrir Contabilidad y Cierre de Caja'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSellerQuickActions(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: EditorialCard(
                backgroundColor: AppColors.charcoal,
                borderColor: AppColors.charcoal,
                onTap: () => context.go('/pos'),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.point_of_sale_outlined,
                      color: AppColors.pureWhite,
                    ),
                    SizedBox(height: 10),
                    Text(
                      'Nueva Venta',
                      style: TextStyle(
                        color: AppColors.pureWhite,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Abrir Punto de Venta',
                      style: TextStyle(
                        color: AppColors.surfaceBeige,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: EditorialCard(
                onTap: () => context.go('/inventory'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.search, color: AppColors.charcoal),
                    const SizedBox(height: 10),
                    Text(
                      'Consultar Stock',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tallas, colores y precios',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: EditorialCard(
                backgroundColor: AppColors.surfaceCream,
                onTap: () => context.push('/returns'),
                child: Row(
                  children: [
                    const Icon(Icons.swap_horiz, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cambios de talla',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: EditorialCard(
                backgroundColor: AppColors.surfaceCream,
                onTap: () => context.go('/customers'),
                child: Row(
                  children: [
                    const Icon(Icons.bookmark_border, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Apartados',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _OwnerDiscreteSwitch extends StatelessWidget {
  const _OwnerDiscreteSwitch({
    required this.showFinancial,
    required this.onChanged,
  });

  final bool showFinancial;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.borderSand),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentButton(
              selected: showFinancial,
              icon: Icons.shield_outlined,
              label: 'Vista Dueño (Total)',
              onTap: () => onChanged(true),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SegmentButton(
              selected: !showFinancial,
              icon: Icons.visibility_off_outlined,
              label: 'Modo Discreto',
              onTap: () => onChanged(false),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.pureWhite : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: selected ? Border.all(color: AppColors.borderSand) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? AppColors.inkPrimary : AppColors.deepAccent,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color:
                          selected ? AppColors.inkPrimary : AppColors.deepAccent,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.w500,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.caption,
    this.isDark = false,
  });

  final String label;
  final String value;
  final String caption;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return EditorialCard(
      backgroundColor: isDark ? AppColors.charcoal : AppColors.pureWhite,
      borderColor: isDark ? AppColors.charcoal : AppColors.borderSand,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: isDark ? AppColors.surfaceBeige : AppColors.taupe,
                  letterSpacing: 0.8,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tabularCurrencyStyle(
              context,
              fontSize: 19,
              color: isDark ? AppColors.pureWhite : AppColors.inkPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: isDark
                      ? AppColors.surfaceBeige
                      : AppColors.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}
