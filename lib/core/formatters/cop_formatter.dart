import 'package:intl/intl.dart';

/// Formateador monetario oficial para pesos colombianos (COP).
/// Utiliza exclusivamente enteros (`int`) para evitar imprecisiones de punto flotante.
abstract final class CopFormatter {
  static final NumberFormat _decimalFormat = NumberFormat('#,##0', 'es_CO');

  /// Ejemplo: `125000` -> `\$ 125.000 COP`
  static String format(int amountCop, {bool includeSuffix = true}) {
    final isNegative = amountCop < 0;
    final formatted = _decimalFormat.format(amountCop.abs());
    final sign = isNegative ? '-' : '';
    return includeSuffix ? '$sign\$ $formatted COP' : '$sign\$ $formatted';
  }
}
