import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../settings/data/app_update_service.dart';
import '../../settings/presentation/app_update_dialog.dart';

class MoreHubScreen extends ConsumerWidget {
  const MoreHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = ref.watch(isRealOwnerProvider);
    final sizeSystem = ref.watch(activeSizeSystemProvider);
    final appUser = ref.watch(currentAppUserProvider).asData?.value;
    final updateInfo = ref.watch(availableUpdateProvider).asData?.value;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const EditorialSectionHeader(
            eyebrow: 'Módulos de Tommy Store',
            title: 'Operación y Administración',
          ),
          if (updateInfo != null && updateInfo.hasUpdate) ...[
            const SizedBox(height: 10),
            EditorialCard(
              backgroundColor: AppColors.inStockSurface,
              borderColor: AppColors.inStock,
              padding: const EdgeInsets.all(12),
              onTap: () => showAppUpdateDialog(context, ref),
              child: Row(
                children: [
                  const Icon(Icons.system_update, color: AppColors.inStock),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Nueva versión v${updateInfo.latestVersion} disponible en GitHub · Toca para actualizar',
                      style: const TextStyle(
                        color: AppColors.inStock,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const Icon(Icons.download, color: AppColors.inStock, size: 18),
                ],
              ),
            ),
          ],
          if (appUser != null) ...[
            const SizedBox(height: 10),
            EditorialCard(
              backgroundColor: AppColors.surfaceCream,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.person_outline, color: AppColors.charcoal),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          appUser.fullName,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          appUser.email,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  StatusBadge.role(appUser.role.label),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          _MenuTile(
            icon: Icons.swap_horiz_rounded,
            title: 'Cambios y Devoluciones',
            subtitle: 'Cambios de talla, diferencias de precio y prendas dañadas',
            onTap: () => context.push('/returns'),
          ),
          const SizedBox(height: 8),
          _MenuTile(
            icon: Icons.system_update_outlined,
            title: 'Actualizar Aplicación (GitHub)',
            subtitle:
                'Buscar e instalar actualizaciones automáticas sin compartir APK',
            onTap: () => showAppUpdateDialog(context, ref),
          ),
          if (isOwner) ...[
            const SizedBox(height: 18),
            Text(
              'EXCLUSIVO PROPIETARIO',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.taupe,
                    letterSpacing: 1.0,
                  ),
            ),
            const SizedBox(height: 8),
            _MenuTile(
              icon: Icons.local_shipping_outlined,
              title: 'Compras y Proveedores',
              subtitle: 'Ingresos de mercancía, distribución por tallas y fletes',
              onTap: () => context.push('/purchases'),
            ),
            const SizedBox(height: 8),
            _MenuTile(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Finanzas, Gastos y Caja',
              subtitle: 'Rentabilidad, costos, gastos operativos y cierre de caja',
              onTap: () => context.push('/finance'),
            ),
            const SizedBox(height: 8),
            _MenuTile(
              icon: Icons.bar_chart_rounded,
              title: 'Reportes y Exportación',
              subtitle: 'Gráficos, mercancía estancada, Excel, CSV y PDF',
              onTap: () => context.push('/reports'),
            ),
            const SizedBox(height: 8),
            _MenuTile(
              icon: Icons.admin_panel_settings_outlined,
              title: 'Usuarios y Permisos',
              subtitle: 'Crear vendedores y controlar permisos individuales',
              onTap: () => context.push('/users'),
            ),
            const SizedBox(height: 8),
            _MenuTile(
              icon: Icons.tune_outlined,
              title: 'Configuración y Tallas Globales',
              subtitle:
                  'Sistema activo (${sizeSystem.code}), datos de tienda y respaldos',
              onTap: () => context.push('/settings'),
            ),
          ] else ...[
            const SizedBox(height: 14),
            const EditorialCard(
              backgroundColor: AppColors.surfaceCream,
              child: Row(
                children: [
                  Icon(Icons.lock_outline, color: AppColors.deepAccent),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Compras, costos, gastos, contabilidad, reportes y configuración de usuarios están restringidos al perfil Propietario.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () async {
              await ref.read(authRepositoryProvider).signOut();
            },
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return EditorialCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.surfaceCream,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.borderSand),
            ),
            child: Icon(icon, color: AppColors.charcoal, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.taupe),
        ],
      ),
    );
  }
}
