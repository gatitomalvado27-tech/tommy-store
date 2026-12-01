import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Hoja individual para exportar a un libro real de Microsoft Excel (`.xlsx`).
class XlsxSheet {
  const XlsxSheet({
    required this.name,
    required this.headers,
    required this.rows,
  });

  final String name;
  final List<String> headers;
  final List<List<Object?>> rows;
}

/// Generador minimalista y 100% estándar de archivos OpenXML `.xlsx` usando `archive`.
/// Compatible con Microsoft Excel, Google Sheets y LibreOffice sin conflictos con `pdf`/`xml`.
abstract final class XlsxWriter {
  static Uint8List buildWorkbook(List<XlsxSheet> sheets) {
    final safeSheets = sheets.isEmpty
        ? [const XlsxSheet(name: 'Datos', headers: ['Sin datos'], rows: [])]
        : sheets;

    final archive = Archive();

    void addXml(String path, String xml) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    // 1. [Content_Types].xml
    final sheetOverrides = StringBuffer();
    for (var i = 0; i < safeSheets.length; i++) {
      sheetOverrides.writeln(
        '  <Override PartName="/xl/worksheets/sheet${i + 1}.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
      );
    }
    addXml(
      '[Content_Types].xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\n'
      '  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\n'
      '  <Default Extension="xml" ContentType="application/xml"/>\n'
      '  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>\n'
      '$sheetOverrides'
      '</Types>',
    );

    // 2. _rels/.rels
    addXml(
      '_rels/.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
      '  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>\n'
      '</Relationships>',
    );

    // 3. xl/workbook.xml & xl/_rels/workbook.xml.rels
    final sheetsXml = StringBuffer();
    final wbRelsXml = StringBuffer();
    for (var i = 0; i < safeSheets.length; i++) {
      final cleanName = _sanitizeSheetName(safeSheets[i].name, i + 1);
      sheetsXml.writeln(
        '    <sheet name="${_escapeXml(cleanName)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>',
      );
      wbRelsXml.writeln(
        '  <Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>',
      );
    }

    addXml(
      'xl/workbook.xml',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">\n'
      '  <sheets>\n'
      '$sheetsXml'
      '  </sheets>\n'
      '</workbook>',
    );

    addXml(
      'xl/_rels/workbook.xml.rels',
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
      '$wbRelsXml'
      '</Relationships>',
    );

    // 4. Worksheets
    for (var i = 0; i < safeSheets.length; i++) {
      addXml('xl/worksheets/sheet${i + 1}.xml', _buildSheetXml(safeSheets[i]));
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static String _buildSheetXml(XlsxSheet sheet) {
    final buf = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
      )
      ..writeln('  <sheetData>');

    var rowIdx = 1;
    _writeRow(buf, rowIdx++, sheet.headers);
    for (final row in sheet.rows) {
      _writeRow(buf, rowIdx++, row);
    }

    buf
      ..writeln('  </sheetData>')
      ..writeln('</worksheet>');
    return buf.toString();
  }

  static void _writeRow(StringBuffer buf, int rowNumber, List<Object?> cells) {
    buf.writeln('    <row r="$rowNumber">');
    for (var c = 0; c < cells.length; c++) {
      final ref = '${_colLetter(c)}$rowNumber';
      final val = cells[c];
      if (val == null) continue;
      if (val is num) {
        buf.writeln('      <c r="$ref"><v>$val</v></c>');
      } else {
        buf.writeln(
          '      <c r="$ref" t="inlineStr"><is><t>${_escapeXml(val.toString())}</t></is></c>',
        );
      }
    }
    buf.writeln('    </row>');
  }

  static String _colLetter(int index) {
    var n = index;
    final sb = StringBuffer();
    while (n >= 0) {
      sb.writeCharCode((n % 26) + 65);
      n = (n ~/ 26) - 1;
    }
    return sb.toString().split('').reversed.join();
  }

  static String _sanitizeSheetName(String raw, int fallbackIndex) {
    final cleaned =
        raw.replaceAll(RegExp(r'[\[\]\*\?\/\\:]'), '').trim();
    if (cleaned.isEmpty) return 'Hoja$fallbackIndex';
    return cleaned.length > 31 ? cleaned.substring(0, 31) : cleaned;
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
