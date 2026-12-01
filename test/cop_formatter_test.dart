import 'package:flutter_test/flutter_test.dart';
import 'package:tommy_store/core/formatters/cop_formatter.dart';

void main() {
  test('CopFormatter formatea enteros en COP correctamente', () {
    expect(CopFormatter.format(0), equals(r'$ 0 COP'));
    expect(CopFormatter.format(125000), equals(r'$ 125.000 COP'));
    expect(CopFormatter.format(1250000, includeSuffix: false), equals(r'$ 1.250.000'));
    expect(CopFormatter.format(-50000), equals(r'-$ 50.000 COP'));
  });
}
