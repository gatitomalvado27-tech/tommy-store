import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/formatters/cop_formatter.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../accounting/data/accounting_repository.dart';
import '../../auth/application/auth_providers.dart';
import '../../inventory/application/inventory_providers.dart';
import '../../inventory/domain/product_models.dart';
import '../../sales/application/pos_providers.dart';
import '../../sales/domain/sale_models.dart';
import '../data/report_export_service.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _range = 'Mes';
  bool _exporting = false;

  bool _matchesRange(DateTime? dt) {
    if (_range == 'Todo' || dt == null) return true;
    final now = DateTime.now();
    return switch (_range) {
      'Día' => dt.year == now.year && dt.month == now.month && dt.day == now.day,
      'Semana' => now.difference(dt).inDays <= 7,
      'Mes' => dt.year == now.year && dt.month == now.month,
      'Año' => dt.year == now.year,
      _ => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(storeConfigProvider).asData?.value;
    final products =
        ref.watch(productsStreamProvider).asData?.value ?? const <Product>[];
    final allSales =
        ref.watch(recentSalesStreamProvider).asData?.value ?? const <SaleRecord>[];
    final allFinancials = ref.watch(saleFinancialsStreamProvider).asData?.value ??
        const <SaleFinancialRecord>[];
    final allExpenses =
        ref.watch(expensesStreamProvider).asData?.value ?? const <ExpenseRecord>[];

    final sales = allSales.where((s) => _matchesRange(s.createdAt)).toList();
    final financials =
        allFinancials.where((f) => _matchesRange(f.saleDate)).toList();
    final expenses = allExpenses.where((e) => _matchesRange(e.date)).toList();

    // Agregaciones reales
    final productSalesQty = <String, int>{};
    final sizeSalesQty = <String, int>{};
    final colorSalesQty = <String, int>{};
    final soldProductIds = <String>{};

    var cashTotal = 0;
    var transferTotal = 0;
    var cardTotal = 0;

    for (final s in sales) {
      cashTotal += s.cashAmount;
      transferTotal += s.transferAmount;
      cardTotal += s.cardAmount;
      for (final item in s.items) {
        final name = item['name']?.toString() ?? 'Producto';
        final pid = item['productId']?.toString() ?? '';
        final size = item['displaySize']?.toString() ??
            item['originalSize']?.toString() ??
            '-';
        final color = item['color']?.toString() ?? '-';
        final qty = (item['qty'] as num?)?.toInt() ?? 1;
        soldProductIds.add(pid);
        productSalesQty[name] = (productSalesQty[name] ?? 0) + qty;
        sizeSalesQty[size] = (sizeSalesQty[size] ?? 0) + qty;
        colorSalesQty[color] = (colorSalesQty[color] ?? 0) + qty;
      }
    }

    final topProducts = productSalesQty.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topSizes = sizeSalesQty.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topColors = colorSalesQty.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final stagnantProducts = products
        .where((p) => p.totalStock > 0 && !soldProductIds.contains(p.id))
        .toList();

    final chartValues = <double>[
      cashTotal.toDouble(),
      transferTotal.toDouble(),
      cardTotal.toDouble(),
    ];
    final maxY = chartValues.reduce((a, b) => a > b ? a : b);

    return Scaffold(
      appBar: AppBar(title: const Text('Reportes y Exportación')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          const EditorialSectionHeader(
            eyebrow: 'Analítica Real · Solo Propietario',
            title: 'Estadísticas del Negocio',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: ['Día', 'Semana', 'Mes', 'Año', 'Todo']
                .map(
                  (r) => ChoiceChip(
                    label: Text(r),
                    selected: _range == r,
                    onSelected: (_) => setState(() => _range = r),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          // Gráfico de ingresos por método de pago
          EditorialCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const EditorialSectionHeader(
                  eyebrow: 'Distribución de Cobros',
                  title: 'Ingresos por Método de Pago',
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 180,
                  child: maxY <= 0
                      ? const Center(
                          child: Text('Sin ingresos en el periodo seleccionado.'),
                        )
                      : BarChart(
                          BarChartData(
                            maxY: maxY * 1.2,
                            gridData: const FlGridData(show: false),
                            borderData: FlBorderData(show: false),
                            titlesData: FlTitlesData(
                              topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              leftTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  getTitlesWidget: (val, _) {
                                    const labels = [
                                      'Efectivo',
                                      'Transfer.',
                                      'Tarjeta',
                                    ];
                                    final idx = val.toInt();
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        idx >= 0 && idx < labels.length
                                            ? labels[idx]
                                            : '',
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            barGroups: List.generate(3, (i) {
                              return BarChartGroupData(
                                x: i,
                                barRods: [
                                  BarChartRodData(
                                    toY: chartValues[i],
                                    width: 34,
                                    color: i == 0
                                        ? AppColors.charcoal
                                        : i == 1
                                            ? AppColors.deepAccent
                                            : AppColors.taupe,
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
                const SizedBox(height: 8),
                Text(
                  'Efectivo: ${CopFormatter.format(cashTotal, includeSuffix: false)} · '
                  'Transfer.: ${CopFormatter.format(transferTotal, includeSuffix: false)} · '
                  'Tarjeta: ${CopFormatter.format(cardTotal, includeSuffix: false)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _RankingCard(
            eyebrow: 'Best-Sellers',
            title: 'Productos Más Vendidos',
            entries: topProducts.take(5).toList(),
            emptyText: 'Aún no hay ventas en este periodo.',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _RankingCard(
                  eyebrow: 'Rotación',
                  title: 'Tallas Top',
                  entries: topSizes.take(4).toList(),
                  emptyText: 'Sin datos',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _RankingCard(
                  eyebrow: 'Preferencias',
                  title: 'Colores Top',
                  entries: topColors.take(4).toList(),
                  emptyText: 'Sin datos',
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          EditorialCard(
            backgroundColor: AppColors.surfaceCream,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EditorialSectionHeader(
                  eyebrow: 'Liquidación / Promociones',
                  title: 'Mercancía sin Movimiento (${stagnantProducts.length})',
                ),
                const SizedBox(height: 8),
                if (stagnantProducts.isEmpty)
                  Text(
                    'Todos tus productos con stock han tenido rotación en este periodo.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else
                  ...stagnantProducts.take(6).map(
                        (p) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(child: Text(p.name)),
                              StatusBadge.lowStock('${p.totalStock} uds'),
                            ],
                          ),
                        ),
                      ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const EditorialSectionHeader(
            eyebrow: 'Descargar y Compartir',
            title: 'Exportación de Reportes',
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _exporting
                      ? null
                      : () async {
                          setState(() => _exporting = true);
                          try {
                            await ReportExportService.exportExcel(
                              store: store,
                              products: products,
                              sales: sales,
                              financials: financials,
                              expenses: expenses,
                            );
                          } finally {
                            if (mounted) setState(() => _exporting = false);
                          }
                        },
                  icon: const Icon(Icons.grid_on_outlined, size: 18),
                  label: const Text('Excel (.xlsx)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _exporting
                      ? null
                      : () async {
                          setState(() => _exporting = true);
                          try {
                            await ReportExportService.exportCsv(
                              store: store,
                              sales: sales,
                            );
                          } finally {
                            if (mounted) setState(() => _exporting = false);
                          }
                        },
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: const Text('CSV'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _exporting
                  ? null
                  : () async {
                      setState(() => _exporting = true);
                      try {
                        await ReportExportService.exportPdfReport(
                          store: store,
                          products: products,
                          sales: sales,
                          financials: financials,
                          expenses: expenses,
                          periodLabel: _range,
                        );
                      } finally {
                        if (mounted) setState(() => _exporting = false);
                      }
                    },
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('Exportar Informe Financiero PDF'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RankingCard extends StatelessWidget {
  const _RankingCard({
    required this.eyebrow,
    required this.title,
    required this.entries,
    required this.emptyText,
  });

  final String eyebrow;
  final String title;
  final List<MapEntry<String, int>> entries;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return EditorialCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EditorialSectionHeader(eyebrow: eyebrow, title: title),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            Text(emptyText, style: Theme.of(context).textTheme.bodySmall)
          else
            ...entries.map(
              (e) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    StatusBadge.inStock('${e.value} uds'),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
