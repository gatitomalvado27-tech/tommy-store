import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/theme/app_colors.dart';

/// Utilidad para capturar/seleccionar fotografías optimizadas de productos
/// y almacenarlas en formato compacto compatible con el plan gratuito Spark
/// (sin requerir Firebase Storage Blaze), además de soportar URLs https://.
abstract final class ProductImageHelper {
  static final ImagePicker _picker = ImagePicker();

  /// Abre cámara o galería, redimensiona a formato catálogo vertical (máx 720x900)
  /// y devuelve un Data URI `data:image/jpeg;base64,...` ligero (~35-65 KB).
  static Future<String?> pickAndEncode(ImageSource source) async {
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 720,
      maxHeight: 900,
      imageQuality: 70,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    final b64 = base64Encode(bytes);
    return 'data:image/jpeg;base64,$b64';
  }

  /// Muestra un selector rápido Cámara / Galería y devuelve la imagen codificada.
  static Future<String?> showPickerSheet(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.pureWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Tomar foto con cámara'),
                subtitle: const Text('Ideal para capturar la prenda o calzado'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Elegir desde la galería'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return null;
    return pickAndEncode(source);
  }

  static Uint8List? decodeDataUri(String source) {
    if (!source.startsWith('data:image')) return null;
    final commaIdx = source.indexOf(',');
    if (commaIdx == -1) return null;
    try {
      return base64Decode(source.substring(commaIdx + 1));
    } catch (_) {
      return null;
    }
  }
}

/// Widget reutilizable para renderizar fotografías de productos tanto desde
/// Data URI (Spark gratuito) como desde URLs `https://`.
class ProductPhotoView extends StatelessWidget {
  const ProductPhotoView({
    super.key,
    required this.source,
    this.fit = BoxFit.cover,
    this.borderRadius = 6,
  });

  final String? source;
  final BoxFit fit;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final src = source?.trim() ?? '';
    Widget content;

    if (src.isEmpty) {
      content = _placeholder();
    } else if (src.startsWith('data:image')) {
      final bytes = ProductImageHelper.decodeDataUri(src);
      content = bytes != null
          ? Image.memory(bytes, fit: fit, gaplessPlayback: true)
          : _placeholder();
    } else if (src.startsWith('http')) {
      content = Image.network(
        src,
        fit: fit,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    } else {
      content = _placeholder();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: content,
    );
  }

  Widget _placeholder() {
    return Container(
      color: AppColors.surfaceCream,
      alignment: Alignment.center,
      child: const Icon(
        Icons.checkroom_outlined,
        size: 36,
        color: AppColors.taupe,
      ),
    );
  }
}
