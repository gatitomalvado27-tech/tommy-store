import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/sizing/size_system.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import 'app_update_dialog.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeSystem = ref.watch(activeSizeSystemProvider);
    final store = ref.watch(storeConfigProvider).asData?.value;
    final isOwner = ref.watch(isRealOwnerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Configuración del Negocio')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const EditorialSectionHeader(
            eyebrow: 'Sistema Global de Tallas (Firestore)',
            title: 'Visualización de Numeración',
          ),
          const SizedBox(height: 8),
          EditorialCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cambia el sistema en que toda la app muestra las tallas de calzado. Se guarda en Firestore (stores/main) sin modificar las tallas originales del inventario.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: GlobalSizeSystem.values.map((system) {
                    return ChoiceChip(
                      label: Text(system.displayName),
                      selected: activeSystem == system,
                      onSelected: !isOwner
                          ? null
                          : (_) async {
                              try {
                                await ref
                                    .read(storeConfigRepositoryProvider)
                                    .updateDisplaySizeSystem(system);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Sistema global actualizado a ${system.code}.',
                                      ),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Error al actualizar: $e'),
                                    ),
                                  );
                                }
                              }
                            },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const EditorialSectionHeader(
            eyebrow: 'Administración · Solo Propietario',
            title: 'Tienda, Usuarios y Respaldos',
          ),
          const SizedBox(height: 10),
          EditorialCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.storefront_outlined),
                  title: Text(store?.name ?? 'Tommy Store'),
                  subtitle: Text(
                    store?.address?.isNotEmpty == true
                        ? store!.address!
                        : 'Editar nombre, dirección, WhatsApp y comprobante',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: isOwner ? () => context.push('/onboarding') : null,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.admin_panel_settings_outlined),
                  title: const Text('Usuarios, Roles y Permisos'),
                  subtitle: const Text('Gestionar cuentas de vendedores'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: isOwner ? () => context.push('/users') : null,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.system_update_outlined),
                  title: const Text('Actualizaciones Automáticas (GitHub)'),
                  subtitle: Text(
                    'Repositorio: ${store?.githubRepo ?? 'gatitomalvado27-tech/tommy-store'}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showAppUpdateDialog(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('Copias de Seguridad y Exportaciones'),
                  subtitle: const Text(
                    'Exportar Excel/CSV/PDF y guía de respaldo Firestore',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: isOwner
                      ? () => showDialog<void>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('Respaldos y Exportaciones'),
                              content: const SingleChildScrollView(
                                child: Text(
                                  '1. Exportación operativa (Excel .xlsx / CSV / PDF): '
                                  'Descarga desde Reportes y guárdala semanalmente en tu Google Drive o correo.\n\n'
                                  '2. Respaldo completo de base de datos (Firestore): '
                                  'La exportación no reemplaza un backup completo. En Google Cloud Console → Firestore → Backups puedes activar respaldos programados y Point-in-Time Recovery (PITR) para restaurar datos ante borrados accidentales.',
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Cerrar'),
                                ),
                                FilledButton(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    context.push('/reports');
                                  },
                                  child: const Text('Ir a Exportar'),
                                ),
                              ],
                            ),
                          )
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
