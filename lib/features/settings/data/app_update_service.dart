import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../auth/application/auth_providers.dart';
import '../domain/store_config.dart';

/// Información de una versión publicada en GitHub Releases.
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    required this.releaseNotes,
    this.apkDownloadUrl,
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String releaseNotes;
  final String? apkDownloadUrl;
}

/// Servicio de actualización OTA mediante GitHub Releases (`gatitomalvado27-tech/tommy-store`).
class AppUpdateService {
  /// Compara dos versiones semánticas (`1.2.0` > `1.1.0`).
  static bool isNewerVersion(String latestRaw, String currentRaw) {
    List<int> parseParts(String v) {
      final clean = v
          .trim()
          .replaceFirst(RegExp(r'^[vV]'), '')
          .split('+')
          .first
          .split('-')
          .first;
      return clean.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    }

    final latest = parseParts(latestRaw);
    final current = parseParts(currentRaw);
    final maxLen =
        latest.length > current.length ? latest.length : current.length;

    for (var i = 0; i < maxLen; i++) {
      final l = i < latest.length ? latest[i] : 0;
      final c = i < current.length ? current[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  Future<AppReleaseInfo> checkForUpdate({
    String repoSlug = kDefaultGithubRepo,
  }) async {
    final pkg = await PackageInfo.fromPlatform();
    final currentVersion = pkg.version;

    final uri = Uri.parse(
      'https://api.github.com/repos/${repoSlug.trim()}/releases/latest',
    );
    final response = await http.get(
      uri,
      headers: const {'Accept': 'application/vnd.github+json'},
    ).timeout(const Duration(seconds: 12));

    if (response.statusCode == 404) {
      return AppReleaseInfo(
        currentVersion: currentVersion,
        latestVersion: currentVersion,
        hasUpdate: false,
        releaseNotes: 'Aún no hay versiones adicionales publicadas.',
      );
    }

    if (response.statusCode != 200) {
      throw StateError(
        'No se pudo consultar GitHub Releases (HTTP ${response.statusCode}).',
      );
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final tagName = (json['tag_name'] as String?) ?? currentVersion;
    final cleanLatest = tagName.replaceFirst(RegExp(r'^[vV]'), '');
    final body = (json['body'] as String?)?.trim() ?? '';
    final assets = (json['assets'] as List?) ?? const [];

    String? apkUrl;
    for (final a in assets) {
      if (a is Map) {
        final name = (a['name']?.toString() ?? '').toLowerCase();
        if (name.endsWith('.apk')) {
          apkUrl = a['browser_download_url']?.toString();
          break;
        }
      }
    }

    final newer = isNewerVersion(cleanLatest, currentVersion) && apkUrl != null;
    return AppReleaseInfo(
      currentVersion: currentVersion,
      latestVersion: cleanLatest,
      hasUpdate: newer,
      releaseNotes: body,
      apkDownloadUrl: apkUrl,
    );
  }

  /// Descarga el APK de la nueva versión reportando progreso (`0.0 .. 1.0`)
  /// y abre el instalador nativo de paquetes de Android.
  Future<void> downloadAndInstallApk({
    required String apkUrl,
    required String versionLabel,
    ValueChanged<double>? onProgress,
  }) async {
    if (kIsWeb || !Platform.isAndroid) {
      throw UnsupportedError(
        'La instalación directa de APK solo aplica en dispositivos Android.',
      );
    }

    final request = http.Request('GET', Uri.parse(apkUrl));
    final streamed = await http.Client().send(request);
    if (streamed.statusCode != 200) {
      throw StateError('Error al descargar APK (HTTP ${streamed.statusCode}).');
    }

    final totalBytes = streamed.contentLength ?? 0;
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/tommy_store_$versionLabel.apk');
    if (await file.exists()) {
      await file.delete();
    }

    final sink = file.openWrite();
    var received = 0;

    await for (final chunk in streamed.stream) {
      sink.add(chunk);
      received += chunk.length;
      if (totalBytes > 0 && onProgress != null) {
        onProgress((received / totalBytes).clamp(0.0, 1.0));
      }
    }
    await sink.flush();
    await sink.close();

    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw StateError(
        'No se pudo abrir el instalador de Android (${result.message}).',
      );
    }
  }
}

final appUpdateServiceProvider = Provider<AppUpdateService>(
  (ref) => AppUpdateService(),
);

/// Verificación automática silenciosa de nueva versión disponible en GitHub.
final availableUpdateProvider = FutureProvider<AppReleaseInfo?>((ref) async {
  final store = ref.watch(storeConfigProvider).asData?.value;
  final repo = store?.githubRepo ?? kDefaultGithubRepo;
  try {
    return await ref
        .read(appUpdateServiceProvider)
        .checkForUpdate(repoSlug: repo);
  } catch (_) {
    return null;
  }
});
