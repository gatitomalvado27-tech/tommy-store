import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tommy_store/core/utils/xlsx_writer.dart';

void main() {
  test('XlsxWriter genera un libro Excel .xlsx válido con múltiples hojas', () {
    final bytes = XlsxWriter.buildWorkbook(const [
      XlsxSheet(
        name: 'Rentabilidad',
        headers: ['Concepto', 'Valor COP'],
        rows: [
          ['Ventas Netas', 250000],
          ['Utilidad Neta', 95000],
        ],
      ),
      XlsxSheet(
        name: 'Inventario',
        headers: ['Producto', 'Stock'],
        rows: [
          ['Camisa Polo', 12],
        ],
      ),
    ]);

    final archive = ZipDecoder().decodeBytes(bytes);
    final paths = archive.files.map((f) => f.name).toSet();

    expect(paths.contains('[Content_Types].xml'), isTrue);
    expect(paths.contains('xl/workbook.xml'), isTrue);
    expect(paths.contains('xl/worksheets/sheet1.xml'), isTrue);
    expect(paths.contains('xl/worksheets/sheet2.xml'), isTrue);
  });
}
