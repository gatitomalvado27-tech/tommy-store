import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/editorial_widgets.dart';
import '../../features/auth/application/auth_providers.dart';
import '../theme/app_colors.dart';

/// Contenedor principal adaptable con soporte de navegación por gestos
/// (deslizar izquierda/derecha entre las 5 pestañas principales) + barra inferior
/// en móvil o barra lateral en tablet/escritorio.
class MainShellScreen extends ConsumerWidget {
  const MainShellScreen({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  static const _titles = [
    'Inventario',
    'Punto de Venta',
    'Dashboard',
    'Clientes',
    'Más',
  ];

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  void _handleHorizontalSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity;
    if (velocity == null || velocity.abs() < 350) return;

    final current = navigationShell.currentIndex;
    if (velocity < 0 && current < _titles.length - 1) {
      // Deslizar hacia la izquierda -> siguiente pestaña
      _onDestinationSelected(current + 1);
    } else if (velocity > 0 && current > 0) {
      // Deslizar hacia la derecha -> pestaña anterior
      _onDestinationSelected(current - 1);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storeName = ref.watch(activeStoreNameProvider);
    final sizeSystem = ref.watch(activeSizeSystemProvider);
    final appUser = ref.watch(currentAppUserProvider).asData?.value;
    final isRealOwner = ref.watch(isRealOwnerProvider);

    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= 900;
    final currentTitle = _titles[navigationShell.currentIndex];

    final appBar = AppBar(
      titleSpacing: 16,
      title: Row(
        children: [
          const TommyBrandLogo(size: 38, borderRadius: 8),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  storeName.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.taupe,
                        letterSpacing: 1.1,
                        fontSize: 10,
                      ),
                ),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        currentTitle,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (appUser != null) ...[
                      const SizedBox(width: 8),
                      StatusBadge.role(appUser.role.label),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ActionChip(
            label: Text('Tallas: ${sizeSystem.code}'),
            avatar: const Icon(Icons.straighten, size: 15),
            onPressed: isRealOwner ? () => context.push('/settings') : null,
          ),
        ),
        IconButton(
          tooltip: 'Cerrar sesión',
          onPressed: () async {
            await ref.read(authRepositoryProvider).signOut();
          },
          icon: const Icon(Icons.logout_rounded, size: 20),
        ),
      ],
    );

    const destinations = [
      NavigationDestination(
        icon: Icon(Icons.inventory_2_outlined),
        selectedIcon: Icon(Icons.inventory_2),
        label: 'Inventario',
      ),
      NavigationDestination(
        icon: Icon(Icons.point_of_sale_outlined),
        selectedIcon: Icon(Icons.point_of_sale),
        label: 'POS',
      ),
      NavigationDestination(
        icon: Icon(Icons.insights_outlined),
        selectedIcon: Icon(Icons.insights),
        label: 'Dashboard',
      ),
      NavigationDestination(
        icon: Icon(Icons.people_outline),
        selectedIcon: Icon(Icons.people),
        label: 'Clientes',
      ),
      NavigationDestination(
        icon: Icon(Icons.grid_view_outlined),
        selectedIcon: Icon(Icons.grid_view_rounded),
        label: 'Más',
      ),
    ];

    final swipeableBody = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: _handleHorizontalSwipe,
      child: navigationShell,
    );

    if (useRail) {
      return Scaffold(
        appBar: appBar,
        body: Row(
          children: [
            NavigationRail(
              backgroundColor: AppColors.pureWhite,
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _onDestinationSelected,
              labelType: NavigationRailLabelType.all,
              indicatorColor: AppColors.surfaceBeige,
              destinations: destinations
                  .map(
                    (d) => NavigationRailDestination(
                      icon: d.icon,
                      selectedIcon: d.selectedIcon,
                      label: Text(d.label),
                    ),
                  )
                  .toList(),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: swipeableBody),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: swipeableBody,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.softDivider, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: _onDestinationSelected,
          destinations: destinations,
        ),
      ),
    );
  }
}
