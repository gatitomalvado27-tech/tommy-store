import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/editorial_widgets.dart';
import '../../auth/application/auth_providers.dart';
import '../../auth/domain/app_user.dart';

/// Administración real de usuarios, roles (Dueño / Vendedor) y permisos (Exclusivo Dueño).
class UsersManagementScreen extends ConsumerWidget {
  const UsersManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(allUsersProvider);
    final isOwner = ref.watch(isRealOwnerProvider);
    final currentUid = ref.watch(firebaseAuthUserProvider).asData?.value?.uid;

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
      appBar: AppBar(
        title: const Text('Usuarios y Permisos'),
        actions: [
          TextButton.icon(
            onPressed: () {
              showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => const _ActivateExistingUserDialog(),
              );
            },
            icon: const Icon(Icons.how_to_reg_outlined, size: 18),
            label: const Text('Habilitar'),
          ),
        ],
      ),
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
              const SizedBox(height: 10),
              EditorialCard(
                backgroundColor: AppColors.surfaceCream,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 18,
                      color: AppColors.deepAccent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Puedes crear nuevos Dueños o Vendedores, o tocar "Habilitar" arriba si la persona ya registró su correo en la app.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ...users.map(
                (u) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _UserTile(
                    user: u,
                    isSelf: u.uid == currentUid,
                  ),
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
            builder: (_) => const _CreateUserDialog(),
          );
        },
        backgroundColor: AppColors.charcoal,
        foregroundColor: AppColors.pureWhite,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Nuevo Usuario'),
      ),
    );
  }
}

/// Diálogo para crear un usuario nuevo (Dueño o Vendedor) en Firebase Auth + Firestore.
class _CreateUserDialog extends ConsumerStatefulWidget {
  const _CreateUserDialog();

  @override
  ConsumerState<_CreateUserDialog> createState() => _CreateUserDialogState();
}

class _CreateUserDialogState extends ConsumerState<_CreateUserDialog> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  UserRole _role = UserRole.seller;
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
      await ref.read(authRepositoryProvider).createStaffAccount(
            fullName: _nameCtrl.text,
            email: _emailCtrl.text,
            password: _passCtrl.text,
            role: _role,
            phone: _phoneCtrl.text,
            permissions: _role == UserRole.owner
                ? const UserPermissions.ownerAll()
                : UserPermissions(
                    canApplyDiscount: _canDiscount,
                    maxDiscountPercent: _canDiscount ? 10 : 0,
                    canProcessReturns: _canReturns,
                    canManageCash: _canCash,
                  ),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cuenta de ${_role.label} creada correctamente.',
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = e.code == 'email-already-in-use'
            ? 'Este correo ya fue registrado. Usa el botón "Habilitar" en la barra superior con su código UID.'
            : (e.message ?? 'Error al crear usuario (${e.code}).');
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
      title: const Text('Crear Usuario'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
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
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Vendedor'),
                    selected: _role == UserRole.seller,
                    onSelected: _creating
                        ? null
                        : (_) => setState(() => _role = UserRole.seller),
                  ),
                  ChoiceChip(
                    label: const Text('Dueño (Acceso total)'),
                    selected: _role == UserRole.owner,
                    onSelected: _creating
                        ? null
                        : (_) => setState(() => _role = UserRole.owner),
                  ),
                ],
              ),
              const SizedBox(height: 12),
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
              if (_role == UserRole.seller) ...[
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
              : Text('Crear ${_role.label}'),
        ),
      ],
    );
  }
}

/// Diálogo para habilitar una cuenta que YA existe en Firebase Auth usando su UID.
class _ActivateExistingUserDialog extends ConsumerStatefulWidget {
  const _ActivateExistingUserDialog();

  @override
  ConsumerState<_ActivateExistingUserDialog> createState() =>
      _ActivateExistingUserDialogState();
}

class _ActivateExistingUserDialogState
    extends ConsumerState<_ActivateExistingUserDialog> {
  final _uidCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  UserRole _role = UserRole.owner;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _uidCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    if (_uidCtrl.text.trim().length < 10 ||
        _nameCtrl.text.trim().isEmpty ||
        !_emailCtrl.text.contains('@')) {
      setState(() {
        _error = 'Ingresa un UID válido, nombre completo y correo electrónico.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ref.read(authRepositoryProvider).activateExistingAccountByUid(
            uid: _uidCtrl.text,
            fullName: _nameCtrl.text,
            email: _emailCtrl.text,
            role: _role,
            permissions: _role == UserRole.owner
                ? const UserPermissions.ownerAll()
                : const UserPermissions(),
          );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cuenta ${_emailCtrl.text.trim()} habilitada como ${_role.label}.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Error al habilitar cuenta: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Habilitar Cuenta Existente'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pega el código UID que aparece en la pantalla "Acceso pendiente de activación" de la persona.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.outOfStock,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Dueño (Acceso total)'),
                    selected: _role == UserRole.owner,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _role = UserRole.owner),
                  ),
                  ChoiceChip(
                    label: const Text('Vendedor'),
                    selected: _role == UserRole.seller,
                    onSelected: _saving
                        ? null
                        : (_) => setState(() => _role = UserRole.seller),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _uidCtrl,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Código UID *',
                  hintText: 'Ej. 1hjL0eybZXPQWobQcVNUz0hYHYp1',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nameCtrl,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Nombre completo *',
                  hintText: 'Ej. Dueño Tommy Store',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _emailCtrl,
                enabled: !_saving,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico *',
                  hintText: 'tommy.16store@gmail.com',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _activate,
          child: _saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.pureWhite,
                  ),
                )
              : const Text('Habilitar acceso'),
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
  const _UserTile({
    required this.user,
    required this.isSelf,
  });

  final AppUser user;
  final bool isSelf;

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
                      isSelf ? '${user.fullName} (Tú)' : user.fullName,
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
          if (!isSelf) ...[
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
                ChoiceChip(
                  label: const Text('Rol Dueño'),
                  selected: isOwnerUser,
                  onSelected: (_) => ref
                      .read(authRepositoryProvider)
                      .updateUserPermissions(
                        uid: user.uid,
                        role: isOwnerUser ? UserRole.seller : UserRole.owner,
                        active: user.active,
                        permissions: user.permissions,
                      ),
                ),
                if (!isOwnerUser) ...[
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
              ],
            ),
          ],
        ],
      ),
    );
  }
}
