import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/editorial_widgets.dart';
import '../../features/accounting/presentation/finance_screen.dart';
import '../../features/auth/application/auth_providers.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/customers/presentation/customers_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/inventory/presentation/barcode_scanner_screen.dart';
import '../../features/inventory/presentation/create_product_screen.dart';
import '../../features/inventory/presentation/inventory_screen.dart';
import '../../features/inventory/presentation/product_detail_screen.dart';
import '../../features/more/presentation/more_hub_screen.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/purchases/presentation/purchases_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/returns_exchanges/presentation/returns_screen.dart';
import '../../features/sales/presentation/pos_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/users/presentation/users_management_screen.dart';
import '../shell/main_shell_screen.dart';
import '../theme/app_colors.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

const _ownerOnlyRoutes = {
  '/purchases',
  '/finance',
  '/reports',
  '/settings',
  '/users',
  '/inventory/new',
};

/// Notificador persistente para que `GoRouter` evalúe redirecciones al instante
/// SIN destruirse ni reconstruirse en cada cambio de stream.
class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen(firebaseAuthUserProvider, (_, _) => notifyListeners());
    ref.listen(currentAppUserProvider, (_, _) => notifyListeners());
    ref.listen(storeConfigProvider, (_, _) => notifyListeners());
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final isAuthRoute = loc == '/login' || loc == '/forgot-password';
      final isSplash = loc == '/splash';

      final authAsync = ref.read(firebaseAuthUserProvider);
      if (authAsync.isLoading) {
        return isSplash ? null : '/splash';
      }

      final fbUser = authAsync.asData?.value;

      // 1. No autenticado -> /login
      if (fbUser == null) {
        return isAuthRoute ? null : '/login';
      }

      final userAsync = ref.read(currentAppUserProvider);
      final storeAsync = ref.read(storeConfigProvider);

      // Mantener splash mientras cargan perfil y configuración persistida
      if (userAsync.isLoading || storeAsync.isLoading) {
        return isSplash ? null : null;
      }

      final appUser = userAsync.asData?.value;
      final store = storeAsync.asData?.value;

      // 2. Primer ingreso: stores/main aún no existe -> /onboarding
      if (store == null) {
        return loc == '/onboarding' ? null : '/onboarding';
      }

      // 3. La tienda ya existe, pero este usuario no tiene perfil activo en users/{uid}
      if (appUser == null || !appUser.active) {
        return loc == '/access-pending' ? null : '/access-pending';
      }

      // 4. Sesión persistida activa -> entrar directo a /dashboard sin pasar por /login
      if (isSplash || isAuthRoute || loc == '/access-pending') {
        return '/dashboard';
      }

      // 5. Protección de rutas exclusivas del Dueño
      if (_ownerOnlyRoutes.contains(loc) && !appUser.isOwner) {
        return '/dashboard';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const _SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/access-pending',
        builder: (context, state) => const _AccessPendingScreen(),
      ),
      GoRoute(
        path: '/scanner',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const BarcodeScannerScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShellScreen(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/inventory',
                builder: (context, state) => const InventoryScreen(),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => const CreateProductScreen(),
                  ),
                  GoRoute(
                    path: 'product/:id',
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => ProductDetailScreen(
                      productId: state.pathParameters['id'] ?? '',
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/pos',
                builder: (context, state) => const PosScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/customers',
                builder: (context, state) => const CustomersScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/more',
                builder: (context, state) => const MoreHubScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/purchases',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PurchasesScreen(),
      ),
      GoRoute(
        path: '/returns',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ReturnsScreen(),
      ),
      GoRoute(
        path: '/finance',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const FinanceScreen(),
      ),
      GoRoute(
        path: '/reports',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/users',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const UsersManagementScreen(),
      ),
    ],
  );
});

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TommyBrandLogo(size: 104, borderRadius: 16),
            const SizedBox(height: 16),
            Text(
              'TOMMY STORE',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    letterSpacing: 2.2,
                    color: AppColors.deepAccent,
                  ),
            ),
            const SizedBox(height: 18),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.charcoal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccessPendingScreen extends ConsumerWidget {
  const _AccessPendingScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fbUser = ref.watch(firebaseAuthUserProvider).asData?.value;
    final email = fbUser?.email ?? '';
    final uid = fbUser?.uid ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Acceso pendiente de activación')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_person_outlined, size: 52),
              const SizedBox(height: 16),
              Text(
                'Tu cuenta ($email) aún no está activada en esta tienda.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Envía tu código UID al administrador actual para que te habilite como Dueño o Vendedor desde "Más → Usuarios y Permisos → Habilitar".',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (uid.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCream,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.borderSand),
                  ),
                  child: SelectableText(
                    uid,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: uid));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Código UID copiado al portapapeles.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: const Text('Copiar código UID'),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  await ref.read(authRepositoryProvider).signOut();
                },
                icon: const Icon(Icons.logout),
                label: const Text('Cerrar sesión'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
