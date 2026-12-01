import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../app/theme/app_colors.dart';

const String kTommyLogoAsset = 'assets/images/tommy_logo.jpg';

/// Emblema oficial de Tommy Store reutilizable en barras, login y pantallas de carga.
class TommyBrandLogo extends StatelessWidget {
  const TommyBrandLogo({
    super.key,
    this.size = 40,
    this.borderRadius = 8,
  });

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: AppColors.borderSand, width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          (borderRadius - 1).clamp(0, borderRadius),
        ),
        child: Image.asset(
          kTommyLogoAsset,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

/// Contenedor editorial con capas tonales y borde hairline de 1px.
class EditorialCard extends StatelessWidget {
  const EditorialCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.backgroundColor = AppColors.pureWhite,
    this.borderColor = AppColors.borderSand,
    this.borderRadius = 8,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color backgroundColor;
  final Color borderColor;
  final double borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final container = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: child,
    );

    if (onTap == null) return container;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(borderRadius),
        child: container,
      ),
    );
  }
}

/// Etiqueta editorial de estado (En Stock, Stock Bajo, Agotado, Rol, Talla).
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    this.icon,
  });

  factory StatusBadge.inStock(String label) => StatusBadge(
        label: label,
        backgroundColor: AppColors.inStockSurface,
        textColor: AppColors.inStock,
      );

  factory StatusBadge.lowStock(String label) => StatusBadge(
        label: label,
        backgroundColor: AppColors.lowStockSurface,
        textColor: AppColors.lowStock,
      );

  factory StatusBadge.outOfStock(String label) => StatusBadge(
        label: label,
        backgroundColor: AppColors.outOfStockSurface,
        textColor: AppColors.outOfStock,
      );

  factory StatusBadge.role(String label) => StatusBadge(
        label: label.toUpperCase(),
        backgroundColor: AppColors.secondaryContainer,
        textColor: AppColors.deepAccent,
      );

  final String label;
  final Color backgroundColor;
  final Color textColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: textColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Encabezado editorial de sección con micro-etiqueta en mayúsculas.
class EditorialSectionHeader extends StatelessWidget {
  const EditorialSectionHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.taupe,
                      letterSpacing: 1.0,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// Estilo de cifra tabular para importes COP y cantidades de inventario.
TextStyle tabularCurrencyStyle(
  BuildContext context, {
  double fontSize = 20,
  FontWeight fontWeight = FontWeight.w600,
  Color color = AppColors.inkPrimary,
}) {
  return GoogleFonts.inter(
    fontSize: fontSize,
    fontWeight: fontWeight,
    color: color,
    letterSpacing: -0.3,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// Banner transparente de Fase 3 (indica claramente que la UI aún no tiene
/// datos reales conectados, cumpliendo las reglas de no mostrar datos ficticios).
class Phase3PreviewBanner extends StatelessWidget {
  const Phase3PreviewBanner({
    super.key,
    required this.message,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceCream,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.borderSand),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.design_services_outlined,
            size: 16,
            color: AppColors.deepAccent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.deepAccent,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Estado vacío editorial limpio para pantallas listas para conectarse en Fase 4.
class EditorialEmptyState extends StatelessWidget {
  const EditorialEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return EditorialCard(
      backgroundColor: AppColors.surfaceCream,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.pureWhite,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.borderSand),
            ),
            child: Icon(icon, color: AppColors.deepAccent, size: 24),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
