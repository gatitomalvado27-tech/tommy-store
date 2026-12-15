import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/formatters/cop_formatter.dart';
import '../../../core/sizing/size_converter.dart';
import '../../../core/sizing/size_system.dart';
import '../../../core/utils/product_image_helper.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../application/inventory_providers.dart';
import '../domain/product_models.dart';
import '../domain/warehouse_catalog.dart';

class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({
    super.key,
    required this.productId,
  });

  final String productId;

  Color _parseHex(String hex) {
    final cleaned = hex.replaceAll('#', '');
    final value = int.tryParse('FF$cleaned', radix: 16);
    return value != null ? Color(value) : AppColors.charcoal;
  }

  Future<void> _showAdjustStockSheet(
    BuildContext context,
    WidgetRef ref,
    Product product,
    ProductVariant variant,
    String displaySize,
  ) async {
    final appUser = ref.read(currentAppUserProvider).asData?.value;
    if (appUser == null || !appUser.isOwner) return;

    final qtyCtrl = TextEditingController(text: '1');
    final reasonCtrl = TextEditingController();
    String movementType = 'adjustment';
    bool isAddition = true;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.pureWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.viewInsetsOf(context).bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Ajustar ${product.isFootwear ? 'Pares' : 'Stock'} · ${variant.color} / Talla $displaySize',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    product.isFootwear
                        ? 'Actual: ${product.formatStock(variant.stock)} (= ${variant.stock * 2} zapatos ind.) · Reservado: ${product.formatStock(variant.reservedStock)}'
                        : 'Stock actual: ${product.formatStock(variant.stock)} (Reservado: ${product.formatStock(variant.reservedStock)})',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.add),
                        label: Text('Sumar entrada'),
                      ),
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.remove),
                        label: Text('Descontar salida'),
                      ),
                    ],
                    selected: {isAddition},
                    onSelectionChanged: (s) => setLocal(() {
                      isAddition = s.first;
                      movementType = isAddition ? 'adjustment' : 'loss';
                    }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: product.isFootwear
                          ? 'Cantidad de pares completos'
                          : 'Cantidad de unidades',
                      helperText: product.isFootwear
                          ? '1 par = zapato izquierdo + derecho'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: movementType,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de movimiento',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'adjustment',
                        child: Text('Ajuste de conteo físico'),
                      ),
                      DropdownMenuItem(
                        value: 'purchase',
                        child: Text('Ingreso por compra'),
                      ),
                      DropdownMenuItem(
                        value: 'loss',
                        child: Text('Pérdida'),
                      ),
                      DropdownMenuItem(
                        value: 'damage',
                        child: Text('Daño / Merma'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => movementType = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Motivo (se guarda en historial inmutable)',
                      hintText: 'Ej. Conteo físico bodega',
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: saving
                        ? null
                        : () async {
                            final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                            if (qty <= 0) return;
                            setLocal(() => saving = true);
                            try {
                              await ref
                                  .read(inventoryRepositoryProvider)
                                  .adjustVariantStock(
                                    productId: product.id,
                                    variantId: variant.id,
                                    quantityDelta: isAddition ? qty : -qty,
                                    type: movementType,
                                    reason: reasonCtrl.text,
                                    performedByUid: appUser.uid,
                                    performedByName: appUser.fullName,
                                  );
                              if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            } catch (e) {
                              setLocal(() => saving = false);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('$e')),
                                );
                              }
                            }
                          },
                    child: saving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.pureWhite,
                            ),
                          )
                        : const Text('Aplicar Movimiento'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    qtyCtrl.dispose();
    reasonCtrl.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sizeSystem = ref.watch(activeSizeSystemProvider);
    final showOwnerCost = ref.watch(showOwnerFinancialUiProvider);
    final isOwner = ref.watch(isRealOwnerProvider);

    final productAsync = ref.watch(productByIdProvider(productId));
    final variantsAsync = ref.watch(productVariantsProvider(productId));
    final costsAsync = ref.watch(productVariantCostsProvider(productId));
    final movementsAsync = ref.watch(productMovementsProvider(productId));
    final theme = Theme.of(context);

    final loadedProduct = productAsync.asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ficha de Producto'),
        actions: [
          if (isOwner && loadedProduct != null)
            IconButton(
              tooltip: 'Editar o eliminar producto',
              onPressed: () async {
                final deleted = await showDialog<bool>(
                  context: context,
                  builder: (_) => _EditProductDialog(product: loadedProduct),
                );
                if (deleted == true && context.mounted) {
                  context.pop();
                }
              },
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: productAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (product) {
          if (product == null) {
            return const Center(child: Text('Producto no encontrado.'));
          }

          final variants = variantsAsync.asData?.value ?? const <ProductVariant>[];
          final costsMap = costsAsync.asData?.value ?? const <String, VariantCost>{};
          final movements =
              movementsAsync.asData?.value ?? const <InventoryMovement>[];

          // Costo promedio representativo del producto (solo Dueño)
          final avgCost = costsMap.isEmpty
              ? 0
              : (costsMap.values.fold<int>(0, (s, c) => s + c.averageCost) ~/
                  costsMap.length);
          final grossProfit = product.effectiveSalePrice - avgCost;
          final marginPct = product.effectiveSalePrice > 0
              ? ((grossProfit / product.effectiveSalePrice) * 100)
              : 0.0;

          // Construir matriz Color x Talla
          final uniqueColors = <String, String>{};
          final uniqueSizes = <String>[];
          for (final v in variants) {
            uniqueColors.putIfAbsent(v.color, () => v.colorHex);
            if (!uniqueSizes.contains(v.originalSize)) {
              uniqueSizes.add(v.originalSize);
            }
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: [
              Row(
                children: [
                  Text('REF: ${product.reference}',
                      style: theme.textTheme.labelMedium),
                  const SizedBox(width: 8),
                  product.availableStock <= 0
                      ? StatusBadge.outOfStock('Agotado')
                      : product.availableStock <= 2
                          ? StatusBadge.lowStock(
                              'Bajo (${product.formatStock(product.availableStock)})')
                          : StatusBadge.inStock(
                              'En Stock (${product.formatStock(product.availableStock)})'),
                  const Spacer(),
                  if (product.isFootwear) StatusBadge.role(sizeSystem.code),
                ],
              ),
              if (product.isFootwear) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.inStockSurface,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Control por pares: ${product.formatStock(product.availableStock)} disponibles equivalen a ${product.availableStock * 2} zapatos individuales.',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.inStock,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _ProductPhotoGallery(
                product: product,
                isOwner: isOwner,
              ),
              const SizedBox(height: 14),
              Text(
                [
                  product.brand.isEmpty
                      ? 'TOMMY STORE'
                      : product.brand.toUpperCase(),
                  product.category.toUpperCase(),
                  if (product.subcategory.isNotEmpty)
                    product.subcategory.toUpperCase(),
                  product.gender.label.toUpperCase(),
                ].join(' · '),
                style:
                    theme.textTheme.labelSmall?.copyWith(color: AppColors.taupe),
              ),
              const SizedBox(height: 4),
              Text(product.name, style: theme.textTheme.headlineMedium),
              if (product.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(product.description, style: theme.textTheme.bodySmall),
              ],
              const SizedBox(height: 12),
              EditorialCard(
                backgroundColor: AppColors.surfaceCream,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.store_mall_directory_outlined,
                      size: 20,
                      color: AppColors.deepAccent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'UBICACIÓN FÍSICA',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.taupe,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            product.locationLabel.isEmpty
                                ? 'Sin ubicación asignada'
                                : product.locationLabel,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              EditorialCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          product.isFootwear
                              ? 'PRECIO DE VENTA (POR PAR)'
                              : 'PRECIO DE VENTA (POR UNIDAD)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.taupe,
                          ),
                        ),
                        const Spacer(),
                        StatusBadge.role('Precio Final COP'),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      CopFormatter.format(product.effectiveSalePrice),
                      style: tabularCurrencyStyle(context, fontSize: 24),
                    ),
                    if (showOwnerCost) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceCream,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.borderSand),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.lock_outline,
                                  size: 15,
                                  color: AppColors.deepAccent,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'COSTO DE ADQUISICIÓN (PRIVADO)',
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ),
                                StatusBadge.role('Solo Dueño'),
                                if (isOwner && variants.isNotEmpty) ...[
                                  const SizedBox(width: 4),
                                  IconButton(
                                    tooltip: 'Editar costo de adquisición',
                                    constraints: const BoxConstraints(),
                                    padding: const EdgeInsets.all(4),
                                    onPressed: () => showDialog<void>(
                                      context: context,
                                      builder: (_) => _EditProductCostDialog(
                                        product: product,
                                        variants: variants,
                                        initialCost: avgCost,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    CopFormatter.format(avgCost),
                                    style: tabularCurrencyStyle(
                                      context,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                Text(
                                  'Ganancia: ${CopFormatter.format(grossProfit, includeSuffix: false)}',
                                  style: theme.textTheme.bodySmall,
                                ),
                                const SizedBox(width: 8),
                                StatusBadge.inStock(
                                  '${marginPct.toStringAsFixed(0)}% Mgn',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              EditorialSectionHeader(
                eyebrow:
                    'Variantes · Visualización ${sizeSystem.code} (Talla original intacta)',
                title: 'Matriz Tallas × Colores',
                trailing: isOwner
                    ? Text(
                        'Toca celda para ajustar',
                        style: theme.textTheme.bodySmall,
                      )
                    : null,
              ),
              const SizedBox(height: 10),
              if (variants.isEmpty)
                const EditorialEmptyState(
                  icon: Icons.grid_off_outlined,
                  title: 'Sin variantes',
                  subtitle: 'Este producto no tiene variantes registradas.',
                )
              else
                EditorialCard(
                  padding: const EdgeInsets.all(12),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 14,
                      horizontalMargin: 4,
                      headingRowHeight: 36,
                      dataRowMinHeight: 42,
                      dataRowMaxHeight: 46,
                      columns: [
                        const DataColumn(label: Text('COLOR')),
                        ...uniqueSizes.map((origSize) {
                          final display = SizeConverter.formatDisplaySize(
                            originalSize: origSize,
                            category: product.sizeCategory,
                            gender: product.gender,
                            originalSystem: product.baseSizeSystem,
                            targetSystem: sizeSystem,
                          );
                          return DataColumn(label: Text(display));
                        }),
                        const DataColumn(label: Text('TOTAL')),
                      ],
                      rows: uniqueColors.entries.map((colorEntry) {
                        var rowTotal = 0;
                        final cells = <DataCell>[
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: _parseHex(colorEntry.value),
                                    shape: BoxShape.circle,
                                    border:
                                        Border.all(color: AppColors.borderSand),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(colorEntry.key),
                              ],
                            ),
                          ),
                        ];

                        for (final origSize in uniqueSizes) {
                          final match = variants.where(
                            (v) =>
                                v.color == colorEntry.key &&
                                v.originalSize == origSize,
                          );
                          final v = match.isEmpty ? null : match.first;
                          final stock = v?.availableStock ?? 0;
                          rowTotal += stock;

                          final displaySize = SizeConverter.formatDisplaySize(
                            originalSize: origSize,
                            category: product.sizeCategory,
                            gender: product.gender,
                            originalSystem: product.baseSizeSystem,
                            targetSystem: sizeSystem,
                            variantCustomMap: v?.sizeMap,
                          );

                          final bg = v == null || stock <= 0
                              ? AppColors.outOfStockSurface
                              : stock <= v.minStock
                                  ? AppColors.lowStockSurface
                                  : AppColors.inStockSurface;
                          final fg = v == null || stock <= 0
                              ? AppColors.outOfStock
                              : stock <= v.minStock
                                  ? AppColors.lowStock
                                  : AppColors.inStock;

                          cells.add(
                            DataCell(
                              InkWell(
                                onTap: (v != null && isOwner)
                                    ? () => _showAdjustStockSheet(
                                          context,
                                          ref,
                                          product,
                                          v,
                                          displaySize,
                                        )
                                    : null,
                                borderRadius: BorderRadius.circular(4),
                                child: Container(
                                  width: 38,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: bg,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    v == null ? '-' : '$stock',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: fg,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }

                        cells.add(
                          DataCell(
                            Text(
                              product.formatStock(rowTotal),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        );

                        return DataRow(cells: cells);
                      }).toList(),
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              const EditorialSectionHeader(
                eyebrow: 'Etiquetado Propio',
                title: 'Código QR del Producto',
              ),
              const SizedBox(height: 10),
              EditorialCard(
                backgroundColor: AppColors.surfaceCream,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppColors.pureWhite,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.borderSand),
                      ),
                      child: QrImageView(
                        data: 'TOMMY:${product.id}',
                        size: 92,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'REF: ${product.reference}',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Escanea este QR desde el botón de cámara en Inventario para abrir esta ficha al instante.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const EditorialSectionHeader(
                eyebrow: 'Trazabilidad Inmutable',
                title: 'Movimientos Recientes',
              ),
              const SizedBox(height: 10),
              if (movements.isEmpty)
                const EditorialEmptyState(
                  icon: Icons.history,
                  title: 'Sin movimientos registrados',
                  subtitle:
                      'Cada entrada, venta o ajuste quedará registrado aquí con fecha y usuario.',
                )
              else
                ...movements.map(
                  (m) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: EditorialCard(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            m.quantityDelta >= 0
                                ? Icons.arrow_downward_rounded
                                : Icons.arrow_upward_rounded,
                            size: 18,
                            color: m.quantityDelta >= 0
                                ? AppColors.inStock
                                : AppColors.outOfStock,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${m.quantityDelta >= 0 ? '+' : ''}${m.quantityDelta} ${product.unitType.pluralShort} · ${m.sku}',
                                  style: theme.textTheme.titleSmall,
                                ),
                                Text(
                                  '${m.reason} · ${m.performedByName}',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (m.createdAt != null)
                            Text(
                              DateFormat('dd/MM HH:mm').format(m.createdAt!),
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.pureWhite,
            border: Border(top: BorderSide(color: AppColors.softDivider)),
          ),
          child: FilledButton.icon(
            onPressed: () => context.go('/pos'),
            icon: const Icon(Icons.shopping_bag_outlined, size: 18),
            label: const Text('Ir a Punto de Venta'),
          ),
        ),
      ),
    );
  }
}

class _ProductPhotoGallery extends ConsumerStatefulWidget {
  const _ProductPhotoGallery({
    required this.product,
    required this.isOwner,
  });

  final Product product;
  final bool isOwner;

  @override
  ConsumerState<_ProductPhotoGallery> createState() =>
      _ProductPhotoGalleryState();
}

class _ProductPhotoGalleryState extends ConsumerState<_ProductPhotoGallery> {
  int _activeIndex = 0;
  bool _uploading = false;

  Future<void> _pickAndUpload() async {
    final encoded = await ProductImageHelper.showPickerSheet(context);
    if (encoded == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      await ref.read(inventoryRepositoryProvider).addProductPhoto(
            productId: widget.product.id,
            currentImageUrls: widget.product.imageUrls,
            newEncodedImage: encoded,
          );
      if (mounted) {
        setState(() => _activeIndex = widget.product.imageUrls.length);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al subir foto: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photos = widget.product.imageUrls;
    final safeIndex = photos.isEmpty
        ? 0
        : _activeIndex.clamp(0, photos.length - 1);

    return Column(
      children: [
        AspectRatio(
          aspectRatio: 4 / 4.3,
          child: EditorialCard(
            padding: EdgeInsets.zero,
            borderRadius: 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ProductPhotoView(
                  source: photos.isNotEmpty ? photos[safeIndex] : null,
                  borderRadius: 9,
                ),
                if (photos.isNotEmpty)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.isOwner)
                          GestureDetector(
                            onTap: () async {
                              await ref
                                  .read(inventoryRepositoryProvider)
                                  .deleteProductPhoto(
                                    productId: widget.product.id,
                                    currentImageUrls: photos,
                                    index: safeIndex,
                                  );
                            },
                            child: Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: AppColors.outOfStock.withValues(alpha: 0.9),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Icon(
                                Icons.delete_outline,
                                size: 15,
                                color: AppColors.pureWhite,
                              ),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.charcoal.withValues(alpha: 0.78),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${safeIndex + 1} / ${photos.length}',
                            style: const TextStyle(
                              color: AppColors.pureWhite,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 64,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              ...List.generate(photos.length, (i) {
                final selected = i == safeIndex;
                return GestureDetector(
                  onTap: () => setState(() => _activeIndex = i),
                  child: Container(
                    width: 56,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: selected
                            ? AppColors.charcoal
                            : AppColors.borderSand,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: ProductPhotoView(
                      source: photos[i],
                      borderRadius: 5,
                    ),
                  ),
                );
              }),
              if (widget.isOwner && photos.length < 4)
                InkWell(
                  onTap: _uploading ? null : _pickAndUpload,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 72,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCream,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.borderSand),
                    ),
                    child: _uploading
                        ? const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined, size: 18),
                              SizedBox(height: 2),
                              Text('+ Foto', style: TextStyle(fontSize: 11)),
                            ],
                          ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EditProductDialog extends ConsumerStatefulWidget {
  const _EditProductDialog({required this.product});

  final Product product;

  @override
  ConsumerState<_EditProductDialog> createState() => _EditProductDialogState();
}

class _EditProductDialogState extends ConsumerState<_EditProductDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _brandCtrl;
  late final TextEditingController _refCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _priceCtrl;
  late String _category;
  late String _subcategory;
  late ProductGender _gender;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _nameCtrl = TextEditingController(text: p.name);
    _brandCtrl = TextEditingController(text: p.brand);
    _refCtrl = TextEditingController(text: p.reference);
    _locationCtrl = TextEditingController(text: p.locationLabel);
    _descCtrl = TextEditingController(text: p.description);
    _priceCtrl = TextEditingController(text: '${p.salePrice}');
    _category = p.category.isNotEmpty
        ? p.category
        : WarehouseCatalog.builtInCategories.first.name;
    _subcategory = p.subcategory;
    _gender = p.gender;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _brandCtrl.dispose();
    _refCtrl.dispose();
    _locationCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar producto'),
        content: Text(
          '¿Seguro que deseas eliminar "${widget.product.name}" y sus variantes? El historial de ventas pasadas no se borrará.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.outOfStock,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(inventoryRepositoryProvider)
          .deleteProduct(widget.product.id);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al eliminar: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(storeConfigProvider).asData?.value;
    final allCats = store?.allCategories ?? WarehouseCatalog.builtInCategories;
    final catNames = {
      ...allCats.map((c) => c.name),
      _category,
    }.toList();
    final selectedDef = allCats.where((c) => c.name == _category).firstOrNull;

    return AlertDialog(
      title: const Text('Editar Producto'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nombre *'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _brandCtrl,
                      decoration: const InputDecoration(labelText: 'Marca'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _refCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Referencia'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Categoría'),
                items: catNames
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    final def =
                        allCats.where((c) => c.name == v).firstOrNull;
                    setState(() {
                      _category = v;
                      _subcategory = def?.subcategories.firstOrNull ?? '';
                    });
                  }
                },
              ),
              if (selectedDef != null &&
                  selectedDef.subcategories.isNotEmpty) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedDef.subcategories.contains(_subcategory)
                      ? _subcategory
                      : selectedDef.subcategories.first,
                  decoration: const InputDecoration(labelText: 'Subcategoría'),
                  items: selectedDef.subcategories
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _subcategory = v);
                  },
                ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<ProductGender>(
                initialValue: _gender,
                decoration: const InputDecoration(labelText: 'Género'),
                items: ProductGender.values
                    .map((g) => DropdownMenuItem(value: g, child: Text(g.label)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _gender = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _priceCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Precio de Venta (COP) *',
                  prefixText: '\$ ',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _locationCtrl,
                decoration:
                    const InputDecoration(labelText: 'Ubicación física'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Descripción'),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _confirmDelete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.outOfStock,
                    side: const BorderSide(color: AppColors.outOfStock),
                  ),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Eliminar producto'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving
              ? null
              : () async {
                  final price = int.tryParse(
                        _priceCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                      ) ??
                      0;
                  if (_nameCtrl.text.trim().isEmpty || price <= 0) return;
                  setState(() => _saving = true);
                  try {
                    final def =
                        allCats.where((c) => c.name == _category).firstOrNull;
                    final resolvedKind = def?.kind ??
                        WarehouseCatalog.inferKind(category: _category);
                    await ref.read(inventoryRepositoryProvider).updateProduct(
                          productId: widget.product.id,
                          name: _nameCtrl.text,
                          brand: _brandCtrl.text,
                          category: _category,
                          subcategory: _subcategory,
                          productKind: resolvedKind,
                          unitType: resolvedKind.defaultUnitType,
                          gender: _gender,
                          reference: _refCtrl.text,
                          locationLabel: _locationCtrl.text,
                          description: _descCtrl.text,
                          salePrice: price,
                        );
                    if (context.mounted) Navigator.pop(context, false);
                  } catch (e) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error al guardar: $e')),
                      );
                    }
                  }
                },
          child: const Text('Guardar cambios'),
        ),
      ],
    );
  }
}

class _EditProductCostDialog extends ConsumerStatefulWidget {
  const _EditProductCostDialog({
    required this.product,
    required this.variants,
    required this.initialCost,
  });

  final Product product;
  final List<ProductVariant> variants;
  final int initialCost;

  @override
  ConsumerState<_EditProductCostDialog> createState() =>
      _EditProductCostDialogState();
}

class _EditProductCostDialogState
    extends ConsumerState<_EditProductCostDialog> {
  late final TextEditingController _costCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _costCtrl = TextEditingController(text: '${widget.initialCost}');
  }

  @override
  void dispose() {
    _costCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar Costo de Adquisición'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Producto: ${widget.product.name} (${widget.variants.length} variantes)',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _costCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Costo de adquisición (COP)',
              prefixText: '\$ ',
            ),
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
                  final appUser =
                      ref.read(currentAppUserProvider).asData?.value;
                  if (appUser == null || !appUser.isOwner) return;
                  final cost = int.tryParse(
                        _costCtrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                      ) ??
                      0;
                  setState(() => _saving = true);
                  try {
                    await ref
                        .read(inventoryRepositoryProvider)
                        .updateProductAcquisitionCost(
                          productId: widget.product.id,
                          variants: widget.variants,
                          newCost: cost,
                          performedByUid: appUser.uid,
                        );
                    if (context.mounted) Navigator.pop(context);
                  } catch (e) {
                    setState(() => _saving = false);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error al guardar costo: $e')),
                      );
                    }
                  }
                },
          child: const Text('Guardar costo'),
        ),
      ],
    );
  }
}
