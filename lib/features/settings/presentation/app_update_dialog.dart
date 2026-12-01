import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../auth/application/auth_providers.dart';
import '../data/app_update_service.dart';
import '../domain/store_config.dart';

/// Diálogo interactivo para buscar, descargar e instalar actualizaciones OTA
/// desde GitHub Releases sin necesidad de compartir el APK manualmente.
Future<void> showAppUpdateDialog(BuildContext context, WidgetRef ref) async {
  final store = ref.read(storeConfigProvider).asData?.value;
  final repoSlug = store?.githubRepo ?? kDefaultGithubRepo;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _AppUpdateDialog(repoSlug: repoSlug),
  );
}

class _AppUpdateDialog extends ConsumerStatefulWidget {
  const _AppUpdateDialog({required this.repoSlug});

  final String repoSlug;

  @override
  ConsumerState<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends ConsumerState<_AppUpdateDialog> {
  AppReleaseInfo? _info;
  String? _error;
  bool _checking = true;
  bool _downloading = false;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final res = await ref
          .read(appUpdateServiceProvider)
          .checkForUpdate(repoSlug: widget.repoSlug);
      if (mounted) {
        setState(() {
          _info = res;
          _checking = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _checking = false;
        });
      }
    }
  }

  Future<void> _install() async {
    final url = _info?.apkDownloadUrl;
    if (url == null) return;
    setState(() {
      _downloading = true;
      _progress = 0;
      _error = null;
    });
    try {
      await ref.read(appUpdateServiceProvider).downloadAndInstallApk(
            apkUrl: url,
            versionLabel: _info!.latestVersion,
            onProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
          );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Actualizaciones de Tommy Store'),
      content: SizedBox(
        width: 340,
        child: _checking
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Consultando GitHub Releases...'),
                  ],
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_error != null) ...[
                    Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.outOfStock,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_info != null) ...[
                    Text('Versión instalada: v${_info!.currentVersion}'),
                    const SizedBox(height: 4),
                    Text(
                      'Última versión en GitHub: v${_info!.latestVersion}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _info!.hasUpdate
                          ? '¡Hay una nueva actualización lista para descargar e instalar!'
                          : 'Ya tienes la última versión instalada.',
                      style: TextStyle(
                        color: _info!.hasUpdate
                            ? AppColors.inStock
                            : AppColors.deepAccent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_info!.releaseNotes.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        _info!.releaseNotes,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                  if (_downloading) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(
                      value: _progress > 0 ? _progress : null,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Descargando APK... ${(_progress * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _downloading ? null : () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
        if (!_checking && !_downloading && (_info?.hasUpdate ?? false))
          FilledButton.icon(
            onPressed: _install,
            icon: const Icon(Icons.system_update, size: 18),
            label: const Text('Descargar e Instalar'),
          ),
      ],
    );
  }
}
