import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../core/formatters/cop_formatter.dart';
import '../../../core/utils/xlsx_writer.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../accounting/data/accounting_repository.dart';
import '../../inventory/domain/product_models.dart';
import '../../sales/domain/sale_models.dart';
import '../../settings/domain/store_config.dart';

/// Servicio real de exportación de reportes a Excel (`.xlsx`), CSV (`.csv`) y PDF (`.pdf`).
abstract final class ReportExportService {
  static String _stamp() => DateFormat('yyyyMMdd_HHmm').format(DateTime.now());

  /// Exporta un libro real de Microsoft Excel (`.xlsx`) con 4 hojas:
  /// Inventario, Ventas, Gastos y Resumen Rentabilidad.
  static Future<void> exportExcel({
    required StoreConfig? store,
    required List<Product> products,
    required List<SaleRecord> sales,
    required List<SaleFinancialRecord> financials,
    required List<ExpenseRecord> expenses,
  }) async {
    final grossSales = sales.fold<int>(0, (acc, s) => acc + s.subtotal);
    final discounts = sales.fold<int>(0, (acc, s) => acc + s.discountTotal);
    final netSales = sales.fold<int>(0, (acc, s) => acc + s.netTotal);
    final totalCogs = financials.fold<int>(0, (acc, f) => acc + f.totalCost);
    final grossProfit = netSales - totalCogs;
    final totalExpenses = expenses.fold<int>(0, (acc, e) => acc + e.amount);
    final netProfit = grossProfit - totalExpenses;

    final bytes = XlsxWriter.buildWorkbook([
      XlsxSheet(
        name: 'Rentabilidad',
        headers: const ['Concepto', 'Valor COP'],
        rows: [
          ['Tienda', store?.name ?? 'Tommy Store'],
          ['Ventas Brutas', grossSales],
          ['Descuentos', discounts],
          ['Ventas Netas', netSales],
          ['Costo Mercancia Vendida (CMV)', totalCogs],
          ['Utilidad Bruta', grossProfit],
          ['Gastos Operativos', totalExpenses],
          ['Utilidad Neta', netProfit],
        ],
      ),
      XlsxSheet(
        name: 'Inventario',
        headers: const [
          'Referencia',
          'Producto',
          'Marca',
          'Categoria',
          'Subcategoria',
          'Unidad',
          'Precio Venta COP',
          'Stock Total',
          'Reservado',
          'Ubicacion',
        ],
        rows: products
            .map(
              (p) => [
                p.reference,
                p.name,
                p.brand,
                p.category,
                p.subcategory,
                p.isFootwear ? 'Pares' : 'Unidades',
                p.effectiveSalePrice,
                p.totalStock,
                p.reservedStock,
                p.locationLabel,
              ],
            )
            .toList(),
      ),
      XlsxSheet(
        name: 'Ventas',
        headers: const [
          'Numero',
          'Fecha',
          'Vendedor',
          'Cliente',
          'Prendas',
          'Subtotal COP',
          'Descuento COP',
          'Total Neto COP',
          'Efectivo',
          'Transferencia',
          'Tarjeta',
        ],
        rows: sales
            .map(
              (s) => [
                s.saleNumber,
                s.createdAt != null
                    ? DateFormat('yyyy-MM-dd HH:mm').format(s.createdAt!)
                    : '',
                s.sellerName,
                s.customerName ?? 'General',
                s.totalPieces,
                s.subtotal,
                s.discountTotal,
                s.netTotal,
                s.cashAmount,
                s.transferAmount,
                s.cardAmount,
              ],
            )
            .toList(),
      ),
      XlsxSheet(
        name: 'Gastos',
        headers: const [
          'Fecha',
          'Categoria',
          'Descripcion',
          'Metodo Pago',
          'Valor COP',
        ],
        rows: expenses
            .map(
              (e) => [
                e.date != null
                    ? DateFormat('yyyy-MM-dd').format(e.date!)
                    : '',
                e.category,
                e.description,
                e.paymentMethod,
                e.amount,
              ],
            )
            .toList(),
      ),
    ]);

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/tommy_store_reporte_${_stamp()}.xlsx');
    await file.writeAsBytes(bytes);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Reporte Excel completo — ${store?.name ?? 'Tommy Store'}',
      ),
    );
  }

  /// Exporta las ventas e inventario en formato CSV (con BOM UTF-8 para Excel).
  static Future<void> exportCsv({
    required StoreConfig? store,
    required List<SaleRecord> sales,
  }) async {
    final rows = <List<dynamic>>[
      [
        'Numero',
        'Fecha',
        'Vendedor',
        'Cliente',
        'Prendas',
        'Subtotal COP',
        'Descuento COP',
        'Total Neto COP',
        'Efectivo',
        'Transferencia',
        'Tarjeta',
      ],
      ...sales.map(
        (s) => [
          s.saleNumber,
          s.createdAt != null
              ? DateFormat('yyyy-MM-dd HH:mm').format(s.createdAt!)
              : '',
          s.sellerName,
          s.customerName ?? 'General',
          s.totalPieces,
          s.subtotal,
          s.discountTotal,
          s.netTotal,
          s.cashAmount,
          s.transferAmount,
          s.cardAmount,
        ],
      ),
    ];

    final csvData = const CsvEncoder().convert(rows);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/tommy_store_ventas_${_stamp()}.csv');
    // BOM UTF-8 para tildes correctas en Excel
    await file.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(csvData)]);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Exportación CSV de ventas — ${store?.name ?? 'Tommy Store'}',
      ),
    );
  }

  /// Exporta un informe financiero ejecutivo en PDF listo para compartir.
  static Future<void> exportPdfReport({
    required StoreConfig? store,
    required List<Product> products,
    required List<SaleRecord> sales,
    required List<SaleFinancialRecord> financials,
    required List<ExpenseRecord> expenses,
    required String periodLabel,
  }) async {
    final grossSales = sales.fold<int>(0, (acc, s) => acc + s.subtotal);
    final discounts = sales.fold<int>(0, (acc, s) => acc + s.discountTotal);
    final netSales = sales.fold<int>(0, (acc, s) => acc + s.netTotal);
    final totalCogs = financials.fold<int>(0, (acc, f) => acc + f.totalCost);
    final grossProfit = netSales - totalCogs;
    final totalExpenses = expenses.fold<int>(0, (acc, e) => acc + e.amount);
    final netProfit = grossProfit - totalExpenses;

    pw.MemoryImage? logoImg;
    try {
      final logoBytes = await rootBundle.load(kTommyLogoAsset);
      logoImg = pw.MemoryImage(logoBytes.buffer.asUint8List());
    } catch (_) {}

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Row(
            children: [
              if (logoImg != null) ...[
                pw.Image(logoImg, width: 42, height: 42),
                pw.SizedBox(width: 10),
              ],
              pw.Expanded(
                child: pw.Text(
                  '${(store?.name ?? 'Tommy Store').toUpperCase()} — INFORME FINANCIERO',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'Periodo: $periodLabel · Generado: ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 10),
          ),
          pw.Divider(),
          pw.SizedBox(height: 8),
          pw.Text(
            'ESTADO DE RESULTADOS (COP)',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: const ['Concepto', 'Monto'],
            data: [
              ['Ventas Brutas (${sales.length} ops)', CopFormatter.format(grossSales)],
              ['(-) Descuentos', CopFormatter.format(discounts)],
              ['Ventas Netas', CopFormatter.format(netSales)],
              ['(-) Costo Mercancía Vendida (CMV)', CopFormatter.format(totalCogs)],
              ['Utilidad Bruta', CopFormatter.format(grossProfit)],
              ['(-) Gastos Operativos (${expenses.length})', CopFormatter.format(totalExpenses)],
              ['UTILIDAD NETA', CopFormatter.format(netProfit)],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'RESUMEN DE INVENTARIO (${products.length} REFERENCIAS)',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: const ['Ref', 'Producto', 'Categoría', 'Stock', 'Precio Venta'],
            data: products
                .take(40)
                .map(
                  (p) => [
                    p.reference,
                    p.name,
                    p.category,
                    p.formatStock(p.totalStock),
                    CopFormatter.format(p.effectiveSalePrice),
                  ],
                )
                .toList(),
          ),
        ],
      ),
    );

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/tommy_store_informe_${_stamp()}.pdf');
    await file.writeAsBytes(await doc.save());

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: 'Informe financiero PDF — ${store?.name ?? 'Tommy Store'}',
      ),
    );
  }
}
