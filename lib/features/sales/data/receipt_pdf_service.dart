import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../core/formatters/cop_formatter.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../inventory/domain/warehouse_catalog.dart';
import '../../settings/domain/store_config.dart';
import '../domain/sale_models.dart';

/// Generador de comprobantes digitales de venta (no fiscales) en PDF
/// listos para compartir por WhatsApp u otros medios.
abstract final class ReceiptPdfService {
  static Future<File> generateReceiptPdf({
    required SaleRecord sale,
    required StoreConfig? store,
  }) async {
    final doc = pw.Document();
    final storeName = store?.name ?? 'Tommy Store';
    final address = store?.address ?? '';
    final phone = store?.whatsapp ?? store?.phone ?? '';
    final footer = store?.receiptFooter ?? 'Gracias por tu compra.';
    final dateStr = DateFormat('dd/MM/yyyy HH:mm')
        .format(sale.createdAt ?? DateTime.now());

    pw.MemoryImage? logoImg;
    try {
      final logoBytes = await rootBundle.load(kTommyLogoAsset);
      logoImg = pw.MemoryImage(logoBytes.buffer.asUint8List());
    } catch (_) {}

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(12),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (logoImg != null) ...[
                pw.Center(
                  child: pw.ClipRRect(
                    horizontalRadius: 6,
                    verticalRadius: 6,
                    child: pw.Image(logoImg, width: 52, height: 52),
                  ),
                ),
                pw.SizedBox(height: 4),
              ],
              pw.Center(
                child: pw.Text(
                  storeName.toUpperCase(),
                  style: pw.TextStyle(
                    fontSize: 14,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              if (address.isNotEmpty)
                pw.Center(
                  child: pw.Text(address, style: const pw.TextStyle(fontSize: 8)),
                ),
              if (phone.isNotEmpty)
                pw.Center(
                  child: pw.Text(
                    'WhatsApp: $phone',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                ),
              pw.SizedBox(height: 6),
              pw.Center(
                child: pw.Text(
                  'COMPROBANTE DE VENTA (NO FISCAL)',
                  style: pw.TextStyle(
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Divider(thickness: 0.5),
              pw.Text('Venta: ${sale.saleNumber}',
                  style: const pw.TextStyle(fontSize: 8)),
              pw.Text('Fecha: $dateStr',
                  style: const pw.TextStyle(fontSize: 8)),
              pw.Text('Atendido por: ${sale.sellerName}',
                  style: const pw.TextStyle(fontSize: 8)),
              if (sale.customerName != null && sale.customerName!.isNotEmpty)
                pw.Text('Cliente: ${sale.customerName}',
                    style: const pw.TextStyle(fontSize: 8)),
              pw.Divider(thickness: 0.5),
              ...sale.items.map((item) {
                final name = item['name']?.toString() ?? '';
                final color = item['color']?.toString() ?? '';
                final size = item['displaySize']?.toString() ??
                    item['originalSize']?.toString() ??
                    '';
                final qty = (item['qty'] as num?)?.toInt() ?? 1;
                final unitType =
                    StockUnitType.fromId(item['unitType'] as String?);
                final lineTotal = (item['lineTotal'] as num?)?.toInt() ?? 0;
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              '${unitType.formatShort(qty)} x $name',
                              style: pw.TextStyle(
                                fontSize: 8.5,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.Text(
                              'Color: $color · Talla: $size',
                              style: const pw.TextStyle(fontSize: 7.5),
                            ),
                          ],
                        ),
                      ),
                      pw.Text(
                        CopFormatter.format(lineTotal, includeSuffix: false),
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                    ],
                  ),
                );
              }),
              pw.Divider(thickness: 0.5),
              _pdfRow('Subtotal', CopFormatter.format(sale.subtotal)),
              if (sale.discountTotal > 0)
                _pdfRow(
                  'Descuento',
                  '-${CopFormatter.format(sale.discountTotal)}',
                ),
              pw.SizedBox(height: 2),
              _pdfRow(
                'TOTAL',
                CopFormatter.format(sale.netTotal),
                bold: true,
              ),
              pw.SizedBox(height: 6),
              pw.Text(
                'MÉTODOS DE PAGO:',
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              ...sale.payments.map((p) {
                final label = p['label']?.toString() ?? p['method'].toString();
                final amount = (p['amount'] as num?)?.toInt() ?? 0;
                return _pdfRow(label, CopFormatter.format(amount));
              }),
              pw.Divider(thickness: 0.5),
              pw.Center(
                child: pw.Text(
                  footer,
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 8),
                ),
              ),
            ],
          );
        },
      ),
    );

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/comprobante_${sale.saleNumber}.pdf');
    await file.writeAsBytes(await doc.save());
    return file;
  }

  static pw.Widget _pdfRow(String label, String value, {bool bold = false}) {
    final style = pw.TextStyle(
      fontSize: bold ? 9.5 : 8,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }

  static Future<void> shareReceipt({
    required SaleRecord sale,
    required StoreConfig? store,
  }) async {
    final file = await generateReceiptPdf(sale: sale, store: store);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text:
            'Comprobante de compra ${sale.saleNumber} — ${store?.name ?? 'Tommy Store'} · Total: ${CopFormatter.format(sale.netTotal)}',
      ),
    );
  }
}
