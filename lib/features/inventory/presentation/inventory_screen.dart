import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/formatters/cop_formatter.dart';
import '../../../core/sizing/size_converter.dart';
import '../../../core/utils/product_image_helper.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../application/inventory_providers.dart';
import '../domain/product_models.dart';
import '../domain/warehouse_catalog.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _selectedCategory = 'Todos';
  String? _selectedBrand;
  String? _selectedColor;
  String? _selectedSize;
  bool _showAdvancedFilters = false;
  bool _gridView = true;
  bool _onlyLowStock = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _clearAllFilters() {
    setState(() {
      _selectedCategory = 'Todos';
      _selectedBrand = null;
      _selectedColor = null;
      _selectedSize = null;
      _onlyLowStock = false;
      _searchCtrl.clear();
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final sizeSystem = ref.watch(activeSizeSystemProvider);
    final isOwner = ref.watch(isRealOwnerProvider);
    final store = ref.watch(storeConfigProvider).asData?.value;
    final productsAsync = ref.watch(productsStreamProvider);

    final allCatDefs =
        store?.allCategories ?? WarehouseCatalog.builtInCategories;

    return Scaffold(
      body: productsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text('Error al cargar almacén: $err'),
          ),
        ),
        data: (allProducts) {
          final totalPairs = allProducts
              .where((p) => p.isFootwear)
              .fold<int>(0, (acc, p) => acc + p.totalStock);
          final totalUnits = allProducts
              .where((p) => !p.isFootwear)
              .fold<int>(0, (acc, p) => acc + p.totalStock);
          final lowStockCount =
              allProducts.where((p) => p.availableStock <= 2).length;

          // Categorías visibles (catálogo oficial + cualquier categoría existente en productos)
          final categoryNames = <String>{
            'Todos',
            ...allCatDefs.map((c) => c.name),
            ...allProducts.map((p) => p.category).where((c) => c.isNotEmpty),
          }.toList();

          final brands = allProducts
              .map((p) => p.brand.trim())
              .where((b) => b.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
          final colors = allProducts
              .expand((p) => p.availableColors)
              .where((c) => c.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
          final sizes = allProducts
              .expand((p) => p.availableSizes)
              .where((s) => s.isNotEmpty)
              .toSet()
              .toList()
            ..sort();

          final filtered = allProducts.where((p) {
            if (_selectedCategory != 'Todos' &&
                p.category != _selectedCategory) {
              return false;
            }
            if (_selectedBrand != null && p.brand.trim() != _selectedBrand) {
              return false;
            }
            if (_selectedColor != null &&
                !p.availableColors.contains(_selectedColor)) {
              return false;
            }
            if (_selectedSize != null) {
              final hasSize = p.availableSizes.any(
                (orig) =>
                    orig == _selectedSize ||
                    SizeConverter.matchesSearchQuery(
                      query: _selectedSize!,
                      originalSize: orig,
                      category: p.sizeCategory,
                      gender: p.gender,
                      activeSystem: sizeSystem,
                      originalSystem: p.baseSizeSystem,
                    ),
              );
              if (!hasSize) return false;
            }
            if (_onlyLowStock && p.availableStock > 2) return false;
            if (_query.isNotEmpty) {
              final q = _query.toLowerCase();
              final matches = p.name.toLowerCase().contains(q) ||
                  p.brand.toLowerCase().contains(q) ||
                  p.reference.toLowerCase().contains(q) ||
                  p.category.toLowerCase().contains(q) ||
                  p.subcategory.toLowerCase().contains(q);
              if (!matches) return false;
            }
            return true;
          }).toList();

          final activeExtraFilters = [
            _selectedBrand,
            _selectedColor,
            _selectedSize,
          ].whereType<String>().length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              EditorialSectionHeader(
                eyebrow: 'Almacén & Catálogo · Calzado en ${sizeSystem.code}',
                title: 'Inventario de Mercancía',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _InventoryStatCard(
                      label: 'CALZADO',
                      value: '$totalPairs pares',
                      sub: '${totalPairs * 2} zapatos ind.',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _InventoryStatCard(
                      label: 'ROPA / ACC.',
                      value: '$totalUnits uds',
                      sub: '${allProducts.length} referencias',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _InventoryStatCard(
                      label: 'STOCK BAJO',
                      value: '$lowStockCount refs',
                      sub: 'Por reponer',
                      highlightWarning: lowStockCount > 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _query = v.trim()),
                      decoration: InputDecoration(
                        hintText: 'Buscar modelo, marca, ref o subcategoría...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.close, size: 18),
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Escanear código de barras o QR',
                    onPressed: () => context.push('/scanner'),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      side: const BorderSide(color: AppColors.borderSand),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    icon: const Icon(Icons.qr_code_scanner),
                  ),
                  if (isOwner) ...[
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => context.push('/inventory/new'),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Agregar'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.grid_view_rounded, size: 16),
                      ),
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.view_list_rounded, size: 16),
                      ),
                    ],
                    selected: {_gridView},
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    onSelectionChanged: (v) =>
                        setState(() => _gridView = v.first),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: Text(
                      activeExtraFilters > 0
                          ? 'Filtros ($activeExtraFilters)'
                          : 'Marca / Talla / Color',
                    ),
                    avatar: const Icon(Icons.tune, size: 15),
                    selected: _showAdvancedFilters || activeExtraFilters > 0,
                    onSelected: (v) =>
                        setState(() => _showAdvancedFilters = !_showAdvancedFilters),
                  ),
                  const Spacer(),
                  FilterChip(
                    label: const Text('Stock Bajo'),
                    selected: _onlyLowStock,
                    onSelected: (v) => setState(() => _onlyLowStock = v),
                  ),
                ],
              ),
              if (_showAdvancedFilters) ...[
                const SizedBox(height: 10),
                EditorialCard(
                  backgroundColor: AppColors.surfaceCream,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              initialValue: _selectedBrand,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Marca',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Todas'),
                                ),
                                ...brands.map(
                                  (b) => DropdownMenuItem<String?>(
                                    value: b,
                                    child: Text(b),
                                  ),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _selectedBrand = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              initialValue: _selectedSize,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Talla',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Todas'),
                                ),
                                ...sizes.map(
                                  (s) => DropdownMenuItem<String?>(
                                    value: s,
                                    child: Text(s),
                                  ),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _selectedSize = v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String?>(
                              initialValue: _selectedColor,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Color',
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('Todos'),
                                ),
                                ...colors.map(
                                  (c) => DropdownMenuItem<String?>(
                                    value: c,
                                    child: Text(c),
                                  ),
                                ),
                              ],
                              onChanged: (v) =>
                                  setState(() => _selectedColor = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: _clearAllFilters,
                            child: const Text('Limpiar todo'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: categoryNames.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final cat = categoryNames[index];
                    final selected = _selectedCategory == cat;
                    return ChoiceChip(
                      label: Text(cat),
                      selected: selected,
                      onSelected: (_) =>
                          setState(() => _selectedCategory = cat),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              if (filtered.isEmpty)
                EditorialEmptyState(
                  icon: Icons.checkroom_outlined,
                  title: allProducts.isEmpty
                      ? 'Almacén sin productos registrados'
                      : 'Sin productos para este filtro',
                  subtitle: allProducts.isEmpty
                      ? 'Usa el botón "Agregar" para registrar calzado por pares, ropa o accesorios.'
                      : 'Prueba limpiar los filtros o cambiar de categoría.',
                  actionLabel: allProducts.isEmpty && isOwner
                      ? 'Agregar Primer Producto'
                      : 'Limpiar filtros',
                  onAction: allProducts.isEmpty && isOwner
                      ? () => context.push('/inventory/new')
                      : _clearAllFilters,
                )
              else if (_gridView)
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.63,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, i) => _ProductGridCard(
                    product: filtered[i],
                    onTap: () =>
                        context.push('/inventory/product/${filtered[i].id}'),
                  ),
                )
              else
                Column(
                  children: filtered
                      .map(
                        (p) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _ProductListTile(
                            product: p,
                            onTap: () =>
                                context.push('/inventory/product/${p.id}'),
                          ),
                        ),
                      )
                      .toList(),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ProductGridCard extends StatelessWidget {
  const _ProductGridCard({required this.product, required this.onTap});

  final Product product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stockText = product.formatStock(product.availableStock);
    final badge = product.availableStock <= 0
        ? StatusBadge.outOfStock('Agotado')
        : product.availableStock <= 2
            ? StatusBadge.lowStock('$stockText · Bajo')
            : StatusBadge.inStock(stockText);

    final mainPhoto =
        product.imageUrls.isNotEmpty ? product.imageUrls.first : null;

    return EditorialCard(
      padding: EdgeInsets.zero,
      borderRadius: 10,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(9)),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProductPhotoView(
                    source: mainPhoto,
                    borderRadius: 0,
                  ),
                  if (product.imageUrls.isNotEmpty)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.charcoal.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.photo_outlined,
                              size: 11,
                              color: AppColors.pureWhite,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${product.imageUrls.length}',
                              style: const TextStyle(
                                color: AppColors.pureWhite,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: badge,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        product.brand.isEmpty
                            ? product.category.toUpperCase()
                            : product.brand.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: AppColors.taupe,
                              fontSize: 10,
                            ),
                      ),
                    ),
                    Text(
                      product.reference,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 10,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        CopFormatter.format(
                          product.effectiveSalePrice,
                          includeSuffix: false,
                        ),
                        style: tabularCurrencyStyle(context, fontSize: 14),
                      ),
                    ),
                    Text(
                      product.isFootwear ? '/ par' : '/ ud',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 10,
                          ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductListTile extends StatelessWidget {
  const _ProductListTile({required this.product, required this.onTap});

  final Product product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stockText = product.formatStock(product.availableStock);

    return EditorialCard(
      padding: const EdgeInsets.all(12),
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(
            width: 54,
            height: 64,
            child: ProductPhotoView(
              source: product.imageUrls.isNotEmpty
                  ? product.imageUrls.first
                  : null,
              borderRadius: 6,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  [
                    product.reference,
                    product.category,
                    if (product.subcategory.isNotEmpty) product.subcategory,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                CopFormatter.format(
                  product.effectiveSalePrice,
                  includeSuffix: false,
                ),
                style: tabularCurrencyStyle(context, fontSize: 14),
              ),
              const SizedBox(height: 4),
              product.availableStock <= 0
                  ? StatusBadge.outOfStock('Agotado')
                  : product.availableStock <= 2
                      ? StatusBadge.lowStock(stockText)
                      : StatusBadge.inStock(stockText),
            ],
          ),
        ],
      ),
    );
  }
}

class _InventoryStatCard extends StatelessWidget {
  const _InventoryStatCard({
    required this.label,
    required this.value,
    required this.sub,
    this.highlightWarning = false,
  });

  final String label;
  final String value;
  final String sub;
  final bool highlightWarning;

  @override
  Widget build(BuildContext context) {
    return EditorialCard(
      backgroundColor: highlightWarning
          ? AppColors.secondaryContainer.withValues(alpha: 0.45)
          : AppColors.surfaceCream,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: AppColors.taupe,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: tabularCurrencyStyle(context, fontSize: 15),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10),
          ),
        ],
      ),
    );
  }
}
