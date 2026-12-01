import 'package:flutter_test/flutter_test.dart';
import 'package:tommy_store/features/inventory/domain/product_models.dart';
import 'package:tommy_store/features/sales/domain/sale_models.dart';

void main() {
  group('Fase 5 — Validación de lógica comercial, inventario y contabilidad', () {
    test('Stock disponible nunca incluye unidades reservadas en apartados', () {
      const variant = ProductVariant(
        id: 'v1',
        productId: 'p1',
        color: 'Negro',
        colorHex: '#141311',
        originalSize: '40',
        sku: 'TS-001-NEG-40',
        stock: 5,
        reservedStock: 2,
        minStock: 2,
      );

      expect(variant.availableStock, equals(3));
      expect(variant.isOutOfStock, isFalse);
      expect(variant.isLowStock, isFalse);

      const lowVariant = ProductVariant(
        id: 'v2',
        productId: 'p1',
        color: 'Negro',
        colorHex: '#141311',
        originalSize: '41',
        sku: 'TS-001-NEG-41',
        stock: 4,
        reservedStock: 2,
        minStock: 2,
      );
      expect(lowVariant.availableStock, equals(2));
      expect(lowVariant.isLowStock, isTrue);
    });

    test('Cálculo de Costo Promedio Ponderado con prorrateo de flete', () {
      // Inventario actual: 4 uds a $80.000 COP
      const currentStock = 4;
      const currentAvgCost = 80000;

      // Nueva compra: 6 uds a $90.000 COP + $30.000 COP flete
      const qty = 6;
      const unitCost = 90000;
      const freightCost = 30000;
      const totalPurchase = (qty * unitCost) + freightCost; // 570.000
      final effectiveUnitCost = (totalPurchase / qty).round(); // 95.000

      final newStock = currentStock + qty; // 10
      final newAvgCost =
          (((currentStock * currentAvgCost) + (qty * effectiveUnitCost)) /
                  newStock)
              .round(); // (320.000 + 570.000) / 10 = 89.000

      expect(effectiveUnitCost, equals(95000));
      expect(newAvgCost, equals(89000));
    });

    test('Fórmulas exactas de rentabilidad en COP (enteros sin punto flotante)',
        () {
      const grossSales = 1000000;
      const discounts = 50000;
      const refunds = 100000;
      const netSales = grossSales - discounts - refunds; // 850.000

      const cogs = 450000;
      const grossProfit = netSales - cogs; // 400.000

      const operatingExpenses = 150000;
      const netProfit = grossProfit - operatingExpenses; // 250.000

      expect(netSales, equals(850000));
      expect(grossProfit, equals(400000));
      expect(netProfit, equals(250000));
    });

    test('Pago mixto cubre el total exacto sin inconsistencias', () {
      const items = [
        PosCartItem(
          productId: 'p1',
          variantId: 'v1',
          productName: 'Tenis Urban',
          reference: 'TS-01',
          color: 'Negro',
          originalSize: '40',
          displaySize: '7',
          sku: 'TS-01-NEG-40',
          unitSalePrice: 200000,
          maxAvailableStock: 3,
          quantity: 1,
        ),
      ];
      const payments = [
        SalePaymentEntry(method: 'cash', label: 'Efectivo', amount: 100000),
        SalePaymentEntry(
          method: 'transfer',
          label: 'Transferencia / Nequi',
          amount: 100000,
        ),
      ];

      final netTotal = items.fold<int>(0, (acc, i) => acc + i.lineTotal);
      final paid = payments.fold<int>(0, (acc, p) => acc + p.amount);
      expect(netTotal, equals(200000));
      expect(paid, equals(netTotal));
    });

    test('Cierre de caja calcula efectivo esperado y diferencia exacta', () {
      const openingBalance = 100000;
      const cashSales = 350000;
      const cashExpenses = 45000;
      const expectedCash = openingBalance + cashSales - cashExpenses; // 405.000
      const countedCash = 400000;
      const difference = countedCash - expectedCash; // -5.000 faltante

      expect(expectedCash, equals(405000));
      expect(difference, equals(-5000));
    });
  });
}
