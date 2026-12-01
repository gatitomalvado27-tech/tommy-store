import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/sizing/size_converter.dart';
import '../../../core/sizing/size_system.dart';
import '../../../core/utils/product_image_helper.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../application/inventory_providers.dart';
import '../data/inventory_repository.dart';
import '../domain/warehouse_catalog.dart';

/// Formulario inteligente y dinámico según el tipo de producto:
/// - Calzado -> manejo explícito por PARES COMPLETOS (con equivalencia en zapatos individuales).
/// - Ropa -> manejo por UNIDADES con tallas de letras o cintura.
/// - Accesorios -> formulario simplificado por UNIDADES (marca/ref opcionales, sin matriz innecesaria).
class CreateProductScreen extends ConsumerStatefulWidget {
  const CreateProductScreen({super.key});

  @override
  ConsumerState<CreateProductScreen> createState() =>
      _CreateProductScreenState();
}

class _CreateProductScreenState extends ConsumerState<CreateProductScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _brandCtrl = TextEditingController();
  final _refCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _salePriceCtrl = TextEditingController();
  final _costPriceCtrl = TextEditingController();
  final _quickFillQtyCtrl = TextEditingController(text: '3');
  final _accessoryQtyCtrl = TextEditingController(text: '5');
  final _customColorCtrl = TextEditingController();

  ProductKind _kind = ProductKind.footwear;
  String _category = 'Calzado deportivo';
  String _subcategory = 'Running / Correr';
  ProductGender _gender = ProductGender.unisex;
  GlobalSizeSystem _baseSizeSystem = GlobalSizeSystem.eu;
  bool _accessoryMultiColor = false;
  bool _saving = false;

  static const Map<String, String> _presetColors = {
    'Negro': '#141311',
    'Blanco': '#FFFFFF',
    'Arena': '#D8C7B2',
    'Azul': '#2B4C7E',
    'Terracota': '#B85D43',
    'Café': '#594B40',
    'Gris': '#8E8E93',
    'Verde': '#386641',
    'Rojo': '#A62626',
  };

  final Map<String, String> _selectedColors = {'Negro': '#141311'};
  final Set<String> _selectedSizes = {'38', '39', '40'};
  final Map<String, int> _cellQuantities = {};
  final List<String> _encodedPhotos = [];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _brandCtrl.dispose();
    _refCtrl.dispose();
    _locationCtrl.dispose();
    _descriptionCtrl.dispose();
    _salePriceCtrl.dispose();
    _costPriceCtrl.dispose();
    _quickFillQtyCtrl.dispose();
    _accessoryQtyCtrl.dispose();
    _customColorCtrl.dispose();
    super.dispose();
  }

  StockUnitType get _unitType => _kind.defaultUnitType;

  ProductSizeCategory _resolveSizeCategory(List<WarehouseCategoryDef> allCats) {
    final match = allCats.where((c) => c.name == _category).firstOrNull;
    if (match != null) return match.recommendedSizeCategory;
    return switch (_kind) {
      ProductKind.footwear => ProductSizeCategory.footwear,
      ProductKind.accessory => ProductSizeCategory.accessories,
      ProductKind.apparel => _category.toLowerCase().contains('pantal')
          ? ProductSizeCategory.pants
          : ProductSizeCategory.tops,
    };
  }

  List<String> _availableSizes(ProductSizeCategory sizeCat) {
    return switch (sizeCat) {
      ProductSizeCategory.footwear => SizeConverter.tableForGender(_gender)
          .map((r) => r.valueFor(_baseSizeSystem))
          .toList(),
      ProductSizeCategory.tops => SizeConverter.standardTopSizes,
      ProductSizeCategory.pants => SizeConverter.standardPantSizes,
      ProductSizeCategory.accessories => const ['Única'],
    };
  }

  void _selectKind(
    ProductKind newKind,
    List<WarehouseCategoryDef> allCats,
  ) {
    final kindCats = allCats.where((c) => c.kind == newKind).toList();
    final firstCat = kindCats.isNotEmpty ? kindCats.first : allCats.first;
    setState(() {
      _kind = newKind;
      _category = firstCat.name;
      _subcategory = firstCat.subcategories.isNotEmpty
          ? firstCat.subcategories.first
          : '';
      final sizeCat = _resolveSizeCategory(allCats);
      final sizes = _availableSizes(sizeCat);
      _selectedSizes
        ..clear()
        ..addAll(sizes.take(newKind == ProductKind.footwear ? 4 : 3));
      _cellQuantities.clear();
    });
  }

  void _onCategoryChanged(
    String newCat,
    List<WarehouseCategoryDef> allCats,
  ) {
    final def = allCats.where((c) => c.name == newCat).firstOrNull;
    setState(() {
      _category = newCat;
      _subcategory = (def != null && def.subcategories.isNotEmpty)
          ? def.subcategories.first
          : '';
      final sizeCat = _resolveSizeCategory(allCats);
      final sizes = _availableSizes(sizeCat);
      _selectedSizes
        ..clear()
        ..addAll(sizes.take(_kind == ProductKind.footwear ? 4 : 3));
      _cellQuantities.clear();
    });
  }

  String _cellKey(String color, String size) => '$color||$size';

  int _qtyFor(String color, String size) {
    final key = _cellKey(color, size);
    return _cellQuantities[key] ??
        (int.tryParse(_quickFillQtyCtrl.text.trim()) ?? 1);
  }

  void _setCellQty(String color, String size, int qty) {
    setState(() {
      _cellQuantities[_cellKey(color, size)] = qty.clamp(0, 99999);
    });
  }

  void _applyQuickFillToAll() {
    final val = (int.tryParse(_quickFillQtyCtrl.text.trim()) ?? 0).clamp(0, 99999);
    setState(() {
      for (final c in _selectedColors.keys) {
        for (final s in _selectedSizes) {
          _cellQuantities[_cellKey(c, s)] = val;
        }
      }
    });
  }

  int _totalPlannedStock() {
    if (_kind == ProductKind.accessory && !_accessoryMultiColor) {
      return (int.tryParse(_accessoryQtyCtrl.text.trim()) ?? 0).clamp(0, 99999);
    }
    var sum = 0;
    final sizes = _kind == ProductKind.accessory
        ? const ['Única']
        : _selectedSizes.toList();
    for (final c in _selectedColors.keys) {
      for (final s in sizes) {
        sum += _qtyFor(c, s);
      }
    }
    return sum;
  }

  Future<void> _addPhoto() async {
    if (_encodedPhotos.length >= 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Máximo 4 fotografías por producto.')),
      );
      return;
    }
    final encoded = await ProductImageHelper.showPickerSheet(context);
    if (encoded != null && mounted) {
      setState(() => _encodedPhotos.add(encoded));
    }
  }

  Future<void> _showNewCategoryDialog() async {
    final store = ref.read(storeConfigProvider).asData?.value;
    final catCtrl = TextEditingController();
    final subCtrl = TextEditingController();
    ProductKind chosenKind = _kind;

    final created = await showDialog<WarehouseCategoryDef>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Nueva Categoría Personalizada'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<ProductKind>(
                  initialValue: chosenKind,
                  decoration:
                      const InputDecoration(labelText: 'Tipo de producto'),
                  items: ProductKind.values
                      .map(
                        (k) => DropdownMenuItem(value: k, child: Text(k.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => chosenKind = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: catCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nombre de categoría *',
                    hintText: 'Ej. Uniformes deportivos',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: subCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Subcategorías (separadas por coma)',
                    hintText: 'Ej. Local, Visitante, Arquero',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                if (catCtrl.text.trim().isEmpty) return;
                final subs = subCtrl.text
                    .split(',')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList();
                final newDef = WarehouseCategoryDef(
                  name: catCtrl.text.trim(),
                  kind: chosenKind,
                  subcategories: subs,
                  isCustom: true,
                );
                await ref.read(storeConfigRepositoryProvider).addCustomCategory(
                      existingCustom: store?.customCategories ?? const [],
                      newCategory: newDef,
                    );
                if (ctx.mounted) Navigator.pop(ctx, newDef);
              },
              child: const Text('Crear y usar'),
            ),
          ],
        ),
      ),
    );

    catCtrl.dispose();
    subCtrl.dispose();

    if (created != null && mounted) {
      setState(() {
        _kind = created.kind;
        _category = created.name;
        _subcategory = created.subcategories.isNotEmpty
            ? created.subcategories.first
            : '';
      });
    }
  }

  int _parseCop(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  Future<void> _saveProduct(List<WarehouseCategoryDef> allCats) async {
    if (!_formKey.currentState!.validate()) return;

    final appUser = ref.read(currentAppUserProvider).asData?.value;
    if (appUser == null || !appUser.isOwner) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Solo el propietario puede crear productos.'),
        ),
      );
      return;
    }

    final sizeCat = _resolveSizeCategory(allCats);
    final drafts = <NewVariantDraft>[];

    if (_kind == ProductKind.accessory && !_accessoryMultiColor) {
      final qty =
          (int.tryParse(_accessoryQtyCtrl.text.trim()) ?? 0).clamp(0, 99999);
      drafts.add(
        NewVariantDraft(
          color: 'Estándar',
          colorHex: '#141311',
          originalSize: 'Única',
          initialStock: qty,
        ),
      );
    } else {
      if (_selectedColors.isEmpty ||
          (_kind != ProductKind.accessory && _selectedSizes.isEmpty)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selecciona al menos un color y una talla.'),
          ),
        );
        return;
      }
      final sizes = _kind == ProductKind.accessory
          ? const ['Única']
          : _selectedSizes.toList();
      for (final entry in _selectedColors.entries) {
        for (final size in sizes) {
          drafts.add(
            NewVariantDraft(
              color: entry.key,
              colorHex: entry.value,
              originalSize: size,
              initialStock: _qtyFor(entry.key, size),
            ),
          );
        }
      }
    }

    final salePrice = _parseCop(_salePriceCtrl.text);
    final costPrice = _parseCop(_costPriceCtrl.text);

    setState(() => _saving = true);
    try {
      final productId =
          await ref.read(inventoryRepositoryProvider).createProductWithVariants(
                name: _nameCtrl.text,
                brand: _brandCtrl.text,
                category: _category,
                subcategory: _subcategory,
                productKind: _kind,
                unitType: _unitType,
                gender: _gender,
                sizeCategory: sizeCat,
                baseSizeSystem: _baseSizeSystem,
                reference: _refCtrl.text,
                locationLabel: _locationCtrl.text,
                description: _descriptionCtrl.text,
                salePrice: salePrice,
                acquisitionCost: costPrice,
                variants: drafts,
                performedByUid: appUser.uid,
                performedByName: appUser.fullName,
                imageUrls: _encodedPhotos,
              );
      if (!mounted) return;
      final totalSaved =
          drafts.fold<int>(0, (acc, d) => acc + d.initialStock);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _kind == ProductKind.footwear
                ? 'Calzado registrado: ${_unitType.formatLong(totalSaved)} (${totalSaved * 2} zapatos).'
                : 'Producto registrado con ${_unitType.formatLong(totalSaved)}.',
          ),
        ),
      );
      context.pushReplacement('/inventory/product/$productId');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar producto: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = ref.watch(storeConfigProvider).asData?.value;
    final allCats = store?.allCategories ?? WarehouseCatalog.builtInCategories;
    final kindCats = allCats.where((c) => c.kind == _kind).toList();
    if (kindCats.isNotEmpty && !kindCats.any((c) => c.name == _category)) {
      _category = kindCats.first.name;
      _subcategory = kindCats.first.subcategories.firstOrNull ?? '';
    }
    final activeCatDef = allCats.where((c) => c.name == _category).firstOrNull;
    final subcategories = activeCatDef?.subcategories ?? const <String>[];
    final sizeCat = _resolveSizeCategory(allCats);
    final availableSizes = _availableSizes(sizeCat);
    final totalPlanned = _totalPlannedStock();

    return Scaffold(
      appBar: AppBar(title: const Text('Agregar al Almacén')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
          children: [
            // 1. SELECTOR INTELIGENTE DE TIPO DE PRODUCTO
            EditorialCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const EditorialSectionHeader(
                    eyebrow: 'Paso 1 · Tipo de Mercancía',
                    title: '¿Qué vas a ingresar al almacén?',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _KindSelectorCard(
                          icon: Icons.ice_skating_outlined,
                          title: 'Calzado',
                          subtitle: 'Por pares',
                          selected: _kind == ProductKind.footwear,
                          onTap: () => _selectKind(ProductKind.footwear, allCats),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _KindSelectorCard(
                          icon: Icons.checkroom_outlined,
                          title: 'Ropa',
                          subtitle: 'Por unidades',
                          selected: _kind == ProductKind.apparel,
                          onTap: () => _selectKind(ProductKind.apparel, allCats),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _KindSelectorCard(
                          icon: Icons.backpack_outlined,
                          title: 'Accesorios',
                          subtitle: 'Por unidades',
                          selected: _kind == ProductKind.accessory,
                          onTap: () =>
                              _selectKind(ProductKind.accessory, allCats),
                        ),
                      ),
                    ],
                  ),
                  if (_kind == ProductKind.footwear) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.inStockSurface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AppColors.inStock.withValues(alpha: 0.4),
                        ),
                      ),
                      child: const Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 18,
                            color: AppColors.inStock,
                          ),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Modo Calzado por Pares: Ingresa siempre la cantidad de PARES COMPLETOS (izquierdo + derecho). Ejemplo: si escribes 5 pares, el sistema guarda 5 pares (= 10 zapatos individuales).',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.inStock,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            // 2. FOTOGRAFÍAS
            EditorialCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EditorialSectionHeader(
                    eyebrow: 'Catálogo Visual (${_encodedPhotos.length}/4)',
                    title: 'Fotografías del Producto',
                    trailing: TextButton.icon(
                      onPressed: _addPhoto,
                      icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                      label: const Text('Subir foto'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_encodedPhotos.isEmpty)
                    InkWell(
                      onTap: _addPhoto,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        height: 118,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceCream,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.borderSand),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.add_photo_alternate_outlined,
                              size: 32,
                              color: AppColors.deepAccent,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Toca para tomar foto o elegir de la galería (opcional)',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 112,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _encodedPhotos.length +
                            (_encodedPhotos.length < 4 ? 1 : 0),
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          if (index == _encodedPhotos.length) {
                            return InkWell(
                              onTap: _addPhoto,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 88,
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceCream,
                                  borderRadius: BorderRadius.circular(8),
                                  border:
                                      Border.all(color: AppColors.borderSand),
                                ),
                                child: const Icon(Icons.add_a_photo_outlined),
                              ),
                            );
                          }
                          return Stack(
                            children: [
                              SizedBox(
                                width: 92,
                                height: 112,
                                child: ProductPhotoView(
                                  source: _encodedPhotos[index],
                                  borderRadius: 8,
                                ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: GestureDetector(
                                  onTap: () => setState(
                                    () => _encodedPhotos.removeAt(index),
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: const BoxDecoration(
                                      color: AppColors.charcoal,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close,
                                      size: 14,
                                      color: AppColors.pureWhite,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // 3. CLASIFICACIÓN Y DATOS PRINCIPALES (DINÁMICOS)
            EditorialCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EditorialSectionHeader(
                    eyebrow: 'Paso 2 · Clasificación y Datos',
                    title: _kind == ProductKind.footwear
                        ? 'Datos del Calzado'
                        : _kind == ProductKind.apparel
                            ? 'Datos de la Prenda'
                            : 'Datos del Accesorio',
                    trailing: TextButton.icon(
                      onPressed: _showNewCategoryDialog,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Nueva categoría'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _category,
                    decoration: const InputDecoration(
                      labelText: 'Categoría del almacén *',
                    ),
                    items: kindCats
                        .map(
                          (c) =>
                              DropdownMenuItem(value: c.name, child: Text(c.name)),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) _onCategoryChanged(v, allCats);
                    },
                  ),
                  if (subcategories.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: subcategories.contains(_subcategory)
                          ? _subcategory
                          : subcategories.first,
                      decoration: const InputDecoration(
                        labelText: 'Subcategoría',
                      ),
                      items: subcategories
                          .map(
                            (s) => DropdownMenuItem(value: s, child: Text(s)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _subcategory = v);
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      labelText: _kind == ProductKind.footwear
                          ? 'Nombre del modelo *'
                          : 'Nombre del producto *',
                      hintText: _kind == ProductKind.footwear
                          ? 'Ej. Tenis deportivos Nike Air Max'
                          : _kind == ProductKind.apparel
                              ? 'Ej. Camiseta deportiva Dry-Fit'
                              : 'Ej. Gorra curva bordada',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Ingresa el nombre del producto'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _brandCtrl,
                          decoration: InputDecoration(
                            labelText: _kind == ProductKind.accessory
                                ? 'Marca (opcional)'
                                : 'Marca',
                            hintText: _kind == ProductKind.footwear
                                ? 'Ej. Nike / Adidas'
                                : 'Ej. Tommy / Puma',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _refCtrl,
                          decoration: InputDecoration(
                            labelText: _kind == ProductKind.footwear
                                ? 'Referencia / Línea'
                                : 'Referencia (opcional)',
                            hintText: _kind == ProductKind.footwear
                                ? 'Ej. Air Max 90'
                                : 'Auto si queda vacío',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_kind != ProductKind.accessory) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<ProductGender>(
                      initialValue: _gender,
                      decoration: const InputDecoration(labelText: 'Género'),
                      items: ProductGender.values
                          .map(
                            (g) => DropdownMenuItem(
                              value: g,
                              child: Text(g.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _gender = v;
                          if (_kind == ProductKind.footwear) {
                            final sizes = _availableSizes(sizeCat);
                            _selectedSizes
                              ..clear()
                              ..addAll(sizes.take(4));
                          }
                        });
                      },
                    ),
                  ],
                  if (_kind == ProductKind.footwear) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<GlobalSizeSystem>(
                      initialValue: _baseSizeSystem,
                      decoration: const InputDecoration(
                        labelText: 'Numeración impresa en la caja',
                        helperText:
                            'La talla original se conserva siempre en esta numeración',
                      ),
                      items: GlobalSizeSystem.values
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(s.displayName),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _baseSizeSystem = v;
                          final sizes = _availableSizes(sizeCat);
                          _selectedSizes
                            ..clear()
                            ..addAll(sizes.take(4));
                        });
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _locationCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Ubicación en almacén / tienda (opcional)',
                      hintText: 'Ej. Bodega > Estante Calzado A2',
                      prefixIcon: Icon(Icons.location_on_outlined, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // 4. PRECIOS CLAROS SEGÚN PAR O UNIDAD
            EditorialCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EditorialSectionHeader(
                    eyebrow: 'Paso 3 · Precios en COP',
                    title: _kind == ProductKind.footwear
                        ? 'Precio por Par Completo'
                        : 'Precio por Unidad',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _costPriceCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: InputDecoration(
                            labelText: _kind == ProductKind.footwear
                                ? 'Costo compra (por par)'
                                : 'Costo compra (por ud)',
                            prefixText: '\$ ',
                            helperText: 'Privado (solo dueño)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _salePriceCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: InputDecoration(
                            labelText: _kind == ProductKind.footwear
                                ? 'Precio venta (por par) *'
                                : 'Precio venta (por ud) *',
                            prefixText: '\$ ',
                            helperText: 'Visible en ventas',
                          ),
                          validator: (v) => _parseCop(v ?? '') <= 0
                              ? 'Ingresa el precio de venta'
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // 5. EXISTENCIAS INTELIGENTES: TABLA TALLA × COLOR O SIMPLE PARA ACCESORIOS
            EditorialCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  EditorialSectionHeader(
                    eyebrow: 'Paso 4 · Existencias en Almacén',
                    title: _kind == ProductKind.footwear
                        ? 'Pares Disponibles por Talla y Color'
                        : _kind == ProductKind.apparel
                            ? 'Unidades por Talla y Color'
                            : 'Unidades Disponibles',
                  ),
                  const SizedBox(height: 10),
                  if (_kind == ProductKind.accessory) ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('¿Manejar varios colores para este accesorio?'),
                      subtitle: const Text(
                        'Desactivado = registro directo rápido en una sola línea',
                      ),
                      value: _accessoryMultiColor,
                      onChanged: (v) =>
                          setState(() => _accessoryMultiColor = v),
                    ),
                    if (!_accessoryMultiColor) ...[
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _accessoryQtyCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: const InputDecoration(
                          labelText: 'Cantidad disponible (unidades) *',
                          helperText: 'Cuántas unidades físicas hay para vender',
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ],
                  if (_kind != ProductKind.accessory || _accessoryMultiColor) ...[
                    Text(
                      '1. ELIGE LOS COLORES DEL MODELO',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _presetColors.entries.map((entry) {
                        final selected = _selectedColors.containsKey(entry.key);
                        return FilterChip(
                          label: Text(entry.key),
                          selected: selected,
                          onSelected: (v) {
                            setState(() {
                              if (v) {
                                _selectedColors[entry.key] = entry.value;
                              } else if (_selectedColors.length > 1) {
                                _selectedColors.remove(entry.key);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _customColorCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Otro color (ej. Miel, Vino tinto)...',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: () {
                            final c = _customColorCtrl.text.trim();
                            if (c.isEmpty) return;
                            setState(() {
                              _selectedColors[c] = '#6A5C50';
                              _customColorCtrl.clear();
                            });
                          },
                          child: const Text('Añadir'),
                        ),
                      ],
                    ),
                    if (_kind != ProductKind.accessory) ...[
                      const SizedBox(height: 16),
                      Text(
                        '2. ELIGE LAS TALLAS QUE LLEGARON (${_kind == ProductKind.footwear ? _baseSizeSystem.code : sizeCat.label})',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: availableSizes.map((size) {
                          final selected = _selectedSizes.contains(size);
                          return FilterChip(
                            label: Text(size),
                            selected: selected,
                            onSelected: (v) {
                              setState(() {
                                if (v) {
                                  _selectedSizes.add(size);
                                } else if (_selectedSizes.length > 1) {
                                  _selectedSizes.remove(size);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      _kind == ProductKind.footwear
                          ? '3. DEFINE CUÁNTOS PARES HAY DE CADA TALLA (INDEPENDIENTES)'
                          : '3. DEFINE LAS UNIDADES DE CADA VARIANTE',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _quickFillQtyCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: InputDecoration(
                              labelText: _kind == ProductKind.footwear
                                  ? 'Relleno rápido (pares)'
                                  : 'Relleno rápido (unidades)',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _applyQuickFillToAll,
                          child: const Text('Aplicar a todas'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ..._buildVariantQuantityRows(),
                  ],
                  const Divider(height: 22),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCream,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.borderSand),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.inventory_2_outlined,
                          size: 20,
                          color: AppColors.charcoal,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _kind == ProductKind.footwear
                                ? 'Total a registrar: ${_unitType.formatLong(totalPlanned)} (= ${totalPlanned * 2} zapatos individuales)'
                                : 'Total a registrar: ${_unitType.formatLong(totalPlanned)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.pureWhite,
            border: Border(top: BorderSide(color: AppColors.softDivider)),
          ),
          child: FilledButton.icon(
            onPressed: _saving ? null : () => _saveProduct(allCats),
            icon: _saving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.pureWhite,
                    ),
                  )
                : const Icon(Icons.check_circle_outline),
            label: Text(
              _kind == ProductKind.footwear
                  ? 'Guardar Calzado (${_unitType.formatShort(totalPlanned)})'
                  : 'Guardar Producto (${_unitType.formatShort(totalPlanned)})',
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildVariantQuantityRows() {
    final sizes = _kind == ProductKind.accessory
        ? const ['Única']
        : _selectedSizes.toList();
    final rows = <Widget>[];

    for (final color in _selectedColors.keys) {
      for (final size in sizes) {
        final qty = _qtyFor(color, size);
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.pureWhite,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.borderSand),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _kind == ProductKind.accessory
                              ? 'Color $color'
                              : 'Talla $size · $color',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        if (_kind == ProductKind.footwear)
                          Text(
                            '${_unitType.formatShort(qty)} = ${qty * 2} zapatos ind.',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.deepAccent,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed:
                        qty > 0 ? () => _setCellQty(color, size, qty - 1) : null,
                    icon: const Icon(Icons.remove_circle_outline, size: 20),
                  ),
                  SizedBox(
                    width: 44,
                    child: Text(
                      '$qty',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _setCellQty(color, size, qty + 1),
                    icon: const Icon(Icons.add_circle_outline, size: 20),
                  ),
                  Text(
                    _unitType.pluralShort,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.deepAccent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }
    return rows;
  }
}

class _KindSelectorCard extends StatelessWidget {
  const _KindSelectorCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.surfaceBeige : AppColors.pureWhite,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.charcoal : AppColors.borderSand,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: AppColors.inkPrimary, size: 22),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                color: AppColors.inkPrimary,
              ),
            ),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 10,
                color: AppColors.deepAccent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
