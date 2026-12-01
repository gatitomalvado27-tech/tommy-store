import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/app_user.dart';

/// Administración real de usuarios y permisos (Exclusivo Dueño).
class UsersManagementScreen extends ConsumerWidget {
  const UsersManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(allUsersProvider);
    final isOwner = ref.watch(isRealOwnerProvider);

    if (!isOwner) {
      return Scaffold(
        appBar: AppBar(title: const Text('Usuarios y Permisos')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Acceso restringido al propietario.'),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Usuarios y Permisos')),
      body: usersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text('Error al cargar usuarios: $err'),
          ),
        ),
        data: (users) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              const EditorialSectionHeader(
                eyebrow: 'Seguridad · Firebase Auth + Firestore Rules',
                title: 'Equipo de la Tienda',
              ),
              const SizedBox(height: 12),
              ...users.map(
                (u) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _UserTile(user: u),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => const _CreateSellerDialog(),
          );
        },
        backgroundColor: AppColors.charcoal,
        foregroundColor: AppColors.pureWhite,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Nuevo Vendedor'),
      ),
    );
  }
}

/// Diálogo con estado propio para gestionar y liberar sus TextEditingControllers
/// de forma segura en `dispose()` (evita el error `_dependents.isEmpty`).
class _CreateSellerDialog extends ConsumerStatefulWidget {
  const _CreateSellerDialog();

  @override
  ConsumerState<_CreateSellerDialog> createState() =>
      _CreateSellerDialogState();
}

class _CreateSellerDialogState extends ConsumerState<_CreateSellerDialog> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  bool _canDiscount = false;
  bool _canReturns = false;
  bool _canCash = false;
  bool _creating = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty ||
        !_emailCtrl.text.contains('@') ||
        _passCtrl.text.length < 6) {
      setState(() {
        _error =
            'Completa nombre, correo válido y contraseña de al menos 6 caracteres.';
      });
      return;
    }

    setState(() {
      _creating = true;
      _error = null;
    });

    try {
      await ref.read(authRepositoryProvider).createSellerAccount(
            fullName: _nameCtrl.text,
            email: _emailCtrl.text,
            password: _passCtrl.text,
            phone: _phoneCtrl.text,
            permissions: UserPermissions(
              canApplyDiscount: _canDiscount,
              maxDiscountPercent: _canDiscount ? 10 : 0,
              canProcessReturns: _canReturns,
              canManageCash: _canCash,
            ),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cuenta de vendedor creada correctamente.')),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = e.message ?? 'Error al crear vendedor (${e.code}).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = 'Error: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Crear cuenta de Vendedor'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.outOfStockSurface,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: AppColors.outOfStock,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _nameCtrl,
                enabled: !_creating,
                decoration: const InputDecoration(labelText: 'Nombre completo'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _emailCtrl,
                enabled: !_creating,
                keyboardType: TextInputType.emailAddress,
                decoration:
                    const InputDecoration(labelText: 'Correo electrónico'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _passCtrl,
                enabled: !_creating,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Contraseña inicial (mín. 6)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _phoneCtrl,
                enabled: !_creating,
                keyboardType: TextInputType.phone,
                decoration:
                    const InputDecoration(labelText: 'Teléfono (opcional)'),
              ),
              const SizedBox(height: 12),
              _PermissionToggleRow(
                label: 'Permitir descuentos (hasta 10%)',
                value: _canDiscount,
                onChanged: _creating
                    ? null
                    : (v) => setState(() => _canDiscount = v),
              ),
              _PermissionToggleRow(
                label: 'Permitir cambios y devoluciones',
                value: _canReturns,
                onChanged: _creating
                    ? null
                    : (v) => setState(() => _canReturns = v),
              ),
              _PermissionToggleRow(
                label: 'Permitir apertura/cierre de su caja',
                value: _canCash,
                onChanged:
                    _creating ? null : (v) => setState(() => _canCash = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _creating ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _creating ? null : _submit,
          child: _creating
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.pureWhite,
                  ),
                )
              : const Text('Crear Vendedor'),
        ),
      ],
    );
  }
}

class _PermissionToggleRow extends StatelessWidget {
  const _PermissionToggleRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _UserTile extends ConsumerWidget {
  const _UserTile({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwnerUser = user.role == UserRole.owner;

    return EditorialCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.fullName,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      user.email,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              StatusBadge.role(user.role.label),
              const SizedBox(width: 6),
              user.active
                  ? StatusBadge.inStock('Activo')
                  : StatusBadge.outOfStock('Inactivo'),
            ],
          ),
          if (!isOwnerUser) ...[
            const Divider(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilterChip(
                  label: const Text('Cuenta Activa'),
                  selected: user.active,
                  onSelected: (v) => ref
                      .read(authRepositoryProvider)
                      .updateUserPermissions(
                        uid: user.uid,
                        active: v,
                        permissions: user.permissions,
                      ),
                ),
                FilterChip(
                  label: const Text('Cambios/Devol.'),
                  selected: user.permissions.canProcessReturns,
                  onSelected: (v) => ref
                      .read(authRepositoryProvider)
                      .updateUserPermissions(
                        uid: user.uid,
                        active: user.active,
                        permissions:
                            user.permissions.copyWith(canProcessReturns: v),
                      ),
                ),
                FilterChip(
                  label: const Text('Descuentos'),
                  selected: user.permissions.canApplyDiscount,
                  onSelected: (v) => ref
                      .read(authRepositoryProvider)
                      .updateUserPermissions(
                        uid: user.uid,
                        active: user.active,
                        permissions: user.permissions.copyWith(
                          canApplyDiscount: v,
                          maxDiscountPercent: v ? 10 : 0,
                        ),
                      ),
                ),
                FilterChip(
                  label: const Text('Caja'),
                  selected: user.permissions.canManageCash,
                  onSelected: (v) => ref
                      .read(authRepositoryProvider)
                      .updateUserPermissions(
                        uid: user.uid,
                        active: user.active,
                        permissions:
                            user.permissions.copyWith(canManageCash: v),
                      ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
