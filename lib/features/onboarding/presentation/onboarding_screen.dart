import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/sizing/size_system.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../settings/domain/store_config.dart';

/// Asistente real de configuración inicial (y edición de datos de la tienda)
/// conectado a Cloud Firestore (`users/{uid}` + `stores/main`).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  bool _saving = false;
  bool _initializedFromStore = false;

  final _ownerNameCtrl = TextEditingController();
  final _storeNameCtrl = TextEditingController(text: 'Tommy Store');
  final _addressCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _receiptFooterCtrl = TextEditingController(
    text: 'Gracias por tu compra. Cambios dentro de los 15 días con etiqueta.',
  );
  GlobalSizeSystem _selectedSizeSystem = GlobalSizeSystem.eu;

  @override
  void dispose() {
    _ownerNameCtrl.dispose();
    _storeNameCtrl.dispose();
    _addressCtrl.dispose();
    _phoneCtrl.dispose();
    _receiptFooterCtrl.dispose();
    super.dispose();
  }

  void _prefillIfEditing(StoreConfig? existingStore) {
    if (_initializedFromStore || existingStore == null) return;
    _initializedFromStore = true;
    _storeNameCtrl.text = existingStore.name;
    _addressCtrl.text = existingStore.address ?? '';
    _phoneCtrl.text = existingStore.phone ?? '';
    _receiptFooterCtrl.text = existingStore.receiptFooter ?? '';
    _selectedSizeSystem = existingStore.displaySizeSystem;
  }

  Future<void> _finishSetup(StoreConfig? existingStore) async {
    final fbUser = ref.read(firebaseAuthUserProvider).asData?.value;
    if (fbUser == null) return;

    final storeName = _storeNameCtrl.text.trim();
    if (storeName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El nombre de la tienda es obligatorio.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final repo = ref.read(storeConfigRepositoryProvider);
      if (existingStore == null) {
        final ownerName = _ownerNameCtrl.text.trim().isEmpty
            ? (fbUser.email?.split('@').first ?? 'Propietario')
            : _ownerNameCtrl.text.trim();
        await repo.bootstrapOwnerAndStore(
          uid: fbUser.uid,
          ownerEmail: fbUser.email ?? '',
          ownerFullName: ownerName,
          storeConfig: StoreConfig(
            id: 'main',
            name: storeName,
            displaySizeSystem: _selectedSizeSystem,
            currency: 'COP',
            address: _addressCtrl.text,
            phone: _phoneCtrl.text,
            whatsapp: _phoneCtrl.text,
            receiptFooter: _receiptFooterCtrl.text,
            ownerUid: fbUser.uid,
          ),
        );
      } else {
        await repo.updateStoreInfo(
          name: storeName,
          address: _addressCtrl.text,
          phone: _phoneCtrl.text,
          whatsapp: _phoneCtrl.text,
          receiptFooter: _receiptFooterCtrl.text,
        );
        await repo.updateDisplaySizeSystem(_selectedSizeSystem);
      }

      if (!mounted) return;
      context.go('/dashboard');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar en Firestore: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existingStore = ref.watch(storeConfigProvider).asData?.value;
    _prefillIfEditing(existingStore);
    final isBootstrap = existingStore == null;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isBootstrap ? 'Configuración Inicial' : 'Datos del Establecimiento',
        ),
        actions: [
          if (isBootstrap)
            TextButton(
              onPressed: _saving
                  ? null
                  : () async {
                      await ref.read(authRepositoryProvider).signOut();
                      if (context.mounted) context.go('/login');
                    },
              child: const Text('Salir'),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: List.generate(3, (index) {
                final active = index <= _step;
                return Expanded(
                  child: Container(
                    height: 4,
                    margin: EdgeInsets.only(right: index < 2 ? 6 : 0),
                    decoration: BoxDecoration(
                      color: active ? AppColors.charcoal : AppColors.borderSand,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            if (_step == 0) _buildStoreInfoStep(theme, isBootstrap),
            if (_step == 1) _buildRegionalStep(),
            if (_step == 2) _buildSizingStep(theme),
            const SizedBox(height: 20),
            Row(
              children: [
                if (_step > 0) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => setState(() => _step--),
                      child: const Text('Anterior'),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: _saving
                        ? null
                        : () {
                            if (_step < 2) {
                              setState(() => _step++);
                            } else {
                              _finishSetup(existingStore);
                            }
                          },
                    child: _saving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.pureWhite,
                            ),
                          )
                        : Text(
                            _step < 2 ? 'Continuar' : 'Guardar y continuar',
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoreInfoStep(ThemeData theme, bool isBootstrap) {
    return EditorialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EditorialSectionHeader(
            eyebrow: 'Paso 1 de 3',
            title: 'Datos del establecimiento',
          ),
          const SizedBox(height: 16),
          if (isBootstrap) ...[
            TextField(
              controller: _ownerNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Tu nombre (Propietario)',
                hintText: 'Ej. Julián / Propietario',
                prefixIcon: Icon(Icons.person_outline, size: 20),
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _storeNameCtrl,
            decoration: const InputDecoration(
              labelText: 'Nombre comercial',
              prefixIcon: Icon(Icons.storefront_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _addressCtrl,
            decoration: const InputDecoration(
              labelText: 'Dirección de la tienda',
              hintText: 'Ej. Calle 10 # 25-40, Local 2',
              prefixIcon: Icon(Icons.location_on_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'WhatsApp / Teléfono de contacto',
              hintText: '+57 300 000 0000',
              prefixIcon: Icon(Icons.phone_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _receiptFooterCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Nota para comprobantes digitales',
              prefixIcon: Icon(Icons.receipt_long_outlined, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRegionalStep() {
    return EditorialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EditorialSectionHeader(
            eyebrow: 'Paso 2 de 3',
            title: 'Moneda y contabilidad',
          ),
          const SizedBox(height: 16),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.payments_outlined),
            title: const Text('Moneda principal'),
            subtitle: const Text('Pesos colombianos (COP) — \$ 125.000 COP'),
            trailing: StatusBadge.inStock('COP'),
          ),
          const Divider(height: 20),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calculate_outlined),
            title: const Text('Valoración de inventario'),
            subtitle: const Text('Promedio Ponderado (migrable a FIFO)'),
            trailing: StatusBadge.role('ACTIVO'),
          ),
          const Divider(height: 20),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.receipt_outlined),
            title: const Text('Impuestos en precios'),
            subtitle: const Text('Precios finales sin desglose de IVA'),
            trailing: StatusBadge.role('ACTIVO'),
          ),
        ],
      ),
    );
  }

  Widget _buildSizingStep(ThemeData theme) {
    return EditorialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const EditorialSectionHeader(
            eyebrow: 'Paso 3 de 3',
            title: 'Sistema global de tallas',
          ),
          const SizedBox(height: 8),
          Text(
            'Define la numeración de calzado que se mostrará en toda la aplicación. Cambiarla después nunca modifica las tallas originales en Firestore.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: GlobalSizeSystem.values.map((system) {
              return ChoiceChip(
                label: Text(system.displayName),
                selected: _selectedSizeSystem == system,
                onSelected: (_) =>
                    setState(() => _selectedSizeSystem = system),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
