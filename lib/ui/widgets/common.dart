import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../kodus_colors.dart';
import '../theme.dart';

/// Marca de la app: cuadrado redondeado con acento Kodus + wordmark.
///
/// Marca propia del cliente (no reutiliza el logo de Kodus para respetar
/// su marca registrada); paleta y tipografía sí siguen sus tokens.
class KodusBrand extends StatelessWidget {
  const KodusBrand({super.key, this.showWordmark = true, this.iconSize = 28});

  final bool showWordmark;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: iconSize,
          height: iconSize,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [KodusColors.accent, KodusColors.accentHover],
            ),
            borderRadius: BorderRadius.circular(iconSize * 0.28),
          ),
          child: Icon(
            Icons.merge_type_rounded,
            size: iconSize * 0.62,
            color: KodusColors.accentFg,
          ),
        ),
        if (showWordmark) ...[
          const SizedBox(width: 9),
          Text(
            'Kodus',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ],
    );
  }
}

/// Superficie base del sistema: borde de 1 px, radio 10 y fondo card-lv1.
/// Sustituye a `Card` para que las pantallas no arrastren la elevación ni
/// el ripple de Material.
class KPanel extends StatelessWidget {
  const KPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = 10,
    this.clip = false,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final bool clip;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor ?? KodusColors.border),
    );
    final content = Padding(padding: padding, child: child);
    return Semantics(
      label: semanticLabel,
      button: onTap != null,
      child: Material(
        color: color ?? KodusColors.cardLv1,
        shape: shape,
        clipBehavior: clip ? Clip.antiAlias : Clip.none,
        child: onTap == null
            ? content
            : InkWell(
                onTap: onTap,
                hoverColor: KodusColors.cardLv2.withValues(alpha: 0.45),
                splashFactory: NoSplash.splashFactory,
                child: content,
              ),
      ),
    );
  }
}

/// Cabecera de pantalla: eyebrow opcional, título grande, contador,
/// subtítulo y acciones. Equivale al `Page.Header` del panel web.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.count,
    this.actions = const [],
    this.leading,
    this.padding = const EdgeInsets.fromLTRB(16, 18, 16, 12),
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final String? count;
  final List<Widget> actions;
  final Widget? leading;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // En pantallas estrechas el bloque de acciones desplazaría al título
    // hasta dejarlo sin ancho (eyebrow en vertical letra a letra): el
    // contenido se apila y las acciones pasan debajo, a lo ancho.
    final apilado = MediaQuery.of(context).size.width < 560;
    final bloqueTitulo = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (eyebrow != null && eyebrow!.isNotEmpty) ...[
            Text(
              eyebrow!.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: KodusColors.textDim,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  title,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (count != null && count!.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  count!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textDim,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (apilado)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 8),
                    ],
                    bloqueTitulo,
                  ],
                ),
                if (actions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Wrap(spacing: 6, children: actions),
                    ),
                  ),
              ],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: 8),
                ],
                bloqueTitulo,
                if (actions.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  // Ancho acotado: las acciones no comprimen el titulo.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.5,
                    ),
                    child: Wrap(spacing: 6, children: actions),
                  ),
                ],
              ],
            ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: KodusColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Cabecera de sección: título en mayúsculas con acción opcional a la
/// derecha y subtítulo opcional debajo.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.trailing,
    this.subtitle,
    this.padding = const EdgeInsets.only(top: 4, bottom: 8),
  });

  final String title;
  final Widget? trailing;
  final String? subtitle;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: KodusColors.textDim,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: KodusColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tarjeta de métrica (tokens/coste/hallazgos…): icono, valor grande y
/// etiqueta, sobre tarjeta con borde.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.accent = KodusColors.accent,
    this.detail,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  final String? detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KPanel(
      onTap: onTap,
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const Spacer(),
              if (onTap != null)
                Icon(
                  Icons.arrow_outward,
                  size: 13,
                  color: KodusColors.textDim,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: kTabularFigures,
              letterSpacing: -0.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: KodusColors.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (detail != null && detail!.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              detail!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: KodusColors.textDim,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

/// Métrica compacta para filas de resumen.
class MiniMetric extends StatelessWidget {
  const MiniMetric({
    super.key,
    required this.label,
    required this.value,
    this.color = KodusColors.text,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: kTabularFigures,
          ),
        ),
        Text(
          label.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(
            color: KodusColors.textDim,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }
}

/// Badge de estado con punto de color (Success, Error, Merged…).
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.dense = false,
  });

  final String label;
  final Color color;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 6 : 8,
        vertical: dense ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Badge de severidad (Critical/High/Medium/Low).
class SeverityBadge extends StatelessWidget {
  const SeverityBadge({
    super.key,
    required this.severity,
    this.dense = false,
  });

  final String severity;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final color = KodusColors.severity(severity.toLowerCase());
    return StatusBadge(
      label: severityLabel(severity),
      color: color,
      dense: dense,
    );
  }
}

/// Chip de metadato con icono (repo, rama, autor…).
class MetaChip extends StatelessWidget {
  const MetaChip({
    super.key,
    required this.icon,
    required this.label,
    this.color,
    this.maxWidth,
  });

  final IconData icon;
  final String label;
  final Color? color;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = color ?? KodusColors.textSecondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: KodusColors.textDim),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth ?? 220),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: fg),
          ),
        ),
      ],
    );
  }
}

/// Contador con icono (sugerencias enviadas/sin resolver, reviews…).
class CountBadge extends StatelessWidget {
  const CountBadge({
    super.key,
    required this.icon,
    required this.count,
    required this.color,
    this.tooltip,
  });

  final IconData icon;
  final int count;
  final Color color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 3),
        Text(
          '$count',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
    );
    return tooltip == null ? child : Tooltip(message: tooltip!, child: child);
  }
}

/// Chip de "pulso" clicable: etiqueta + contador, con estado activo.
class PulseChip extends StatelessWidget {
  const PulseChip({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.active = false,
    this.color = KodusColors.text,
    this.tooltip,
  });

  final String label;
  final int? value;
  final VoidCallback onTap;
  final bool active;
  final Color color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = value == null || value == 0;
    final child = Material(
      color: active ? KodusColors.accentSoft : KodusColors.cardLv1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(
          color: active ? KodusColors.accent.withValues(alpha: 0.55) : KodusColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        splashFactory: NoSplash.splashFactory,
        hoverColor: KodusColors.cardLv2,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: active ? KodusColors.text : KodusColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                value?.toString() ?? '—',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: muted ? KodusColors.textDim : color,
                  fontWeight: FontWeight.w700,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? child : Tooltip(message: tooltip!, child: child);
  }
}

/// Botón de filtro del toolbar (Repository, Status…), con estado activo.
class FilterButton extends StatelessWidget {
  const FilterButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.active = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: active ? KodusColors.accentSoft : KodusColors.cardLv1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(
          color: active ? KodusColors.accent.withValues(alpha: 0.55) : KodusColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        splashFactory: NoSplash.splashFactory,
        hoverColor: KodusColors.cardLv2,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 13,
                  color: active ? KodusColors.accent : KodusColors.textDim,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: active ? KodusColors.text : KodusColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down,
                size: 14,
                color: active ? KodusColors.accent : KodusColors.textDim,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Control segmentado genérico (Title | Number | Author, Overview | Runs…).
class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.expand = false,
    this.compact = false,
  });

  final List<SegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool expand;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final children = options.map((option) {
      final active = option.value == selected;
      return Material(
        color: active ? KodusColors.cardLv3 : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
        child: InkWell(
          onTap: () => onChanged(option.value),
          borderRadius: BorderRadius.circular(5),
          splashFactory: NoSplash.splashFactory,
          hoverColor: KodusColors.cardLv2,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 7 : 10,
              vertical: compact ? 4 : 5,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (option.icon != null) ...[
                  Icon(
                    option.icon,
                    size: 12,
                    color: active ? KodusColors.accent : KodusColors.textDim,
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  option.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: active ? KodusColors.text : KodusColors.textDim,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }).toList();

    final body = Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: KodusColors.cardLv1,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: KodusColors.border),
      ),
      child: expand
          ? Row(
              children: [
                for (final child in children) Expanded(child: child),
              ],
            )
          : Row(mainAxisSize: MainAxisSize.min, children: children),
    );
    return body;
  }
}

class SegmentOption<T> {
  const SegmentOption({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Estado vacío con icono destacado y acción opcional.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KPanel(
      padding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: compact ? 24 : 40,
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: KodusColors.cardLv2,
                shape: BoxShape.circle,
                border: Border.all(color: KodusColors.border),
              ),
              child: Icon(icon, size: 20, color: KodusColors.textSecondary),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            if (detail != null && detail!.isNotEmpty) ...[
              const SizedBox(height: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  detail!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.refresh, size: 16),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Panel de error con detalle técnico y reintento.
class ErrorPanel extends StatelessWidget {
  const ErrorPanel({
    super.key,
    required this.message,
    this.detail,
    this.onRetry,
    this.compact = false,
  });

  final String message;
  final String? detail;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KPanel(
      padding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: compact ? 24 : 40,
      ),
      borderColor: KodusColors.red.withValues(alpha: 0.35),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: KodusColors.red.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: KodusColors.red.withValues(alpha: 0.4),
                ),
              ),
              child: const Icon(
                Icons.cloud_off_outlined,
                size: 20,
                color: KodusColors.red,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: theme.textTheme.titleSmall,
              textAlign: TextAlign.center,
            ),
            if (detail != null && detail!.isNotEmpty) ...[
              const SizedBox(height: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  detail!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: KodusColors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Reintentar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Panel de carga con la silueta de las filas del web.
class LoadingPanel extends StatelessWidget {
  const LoadingPanel({super.key, this.rows = 4});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return KPanel(
      padding: EdgeInsets.zero,
      clip: true,
      child: Column(
        children: [
          for (var i = 0; i < rows; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : const Border(top: BorderSide(color: KodusColors.border)),
              ),
              child: Row(
                children: [
                  const SkeletonBlock(width: 16, height: 16, radius: 4),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        SkeletonBlock(width: 180, height: 11),
                        SizedBox(height: 7),
                        SkeletonBlock(width: 120, height: 9),
                      ],
                    ),
                  ),
                  const SkeletonBlock(width: 58, height: 18, radius: 5),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Bloque de esqueleto (sin animación infinita).
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({
    super.key,
    required this.width,
    required this.height,
    this.radius = 4,
  });

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: KodusColors.cardLv2,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Fila clave/valor para paneles de metadatos.
class KeyValueRow extends StatelessWidget {
  const KeyValueRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.icon,
    this.monospace = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final IconData? icon;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: KodusColors.textDim),
            const SizedBox(width: 6),
          ],
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: KodusColors.textDim,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                color: valueColor ?? KodusColors.textSecondary,
                fontFamily: monospace ? 'monospace' : null,
                fontSize: monospace ? 11.5 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bloque de código con desplazamiento horizontal.
class CodeBlock extends StatelessWidget {
  const CodeBlock({
    super.key,
    required this.code,
    this.label,
    this.color,
  });

  final String code;
  final String? label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: KodusColors.bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: KodusColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: const BoxDecoration(
                color: KodusColors.cardLv2,
                borderRadius: BorderRadius.vertical(top: Radius.circular(5)),
                border: Border(bottom: BorderSide(color: KodusColors.border)),
              ),
              child: Text(
                label!.toUpperCase(),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color ?? KodusColors.textDim,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(10),
            child: Text(
              code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                height: 1.45,
                color: KodusColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Avatar de iniciales.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.name,
    this.size = 26,
    this.color = KodusColors.secondary,
  });

  final String name;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        initials(name),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
        ),
      ),
    );
  }
}

/// Barra de progreso fina con color de estado.
class ThinProgress extends StatelessWidget {
  const ThinProgress({
    super.key,
    required this.value,
    this.color = KodusColors.accent,
    this.height = 4,
  });

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.clamp(0, 1),
        minHeight: height,
        color: color,
        backgroundColor: KodusColors.cardLv3,
      ),
    );
  }
}

/// Contenedor centrado con ancho máximo, como el `Page.Content` del web.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = 1180,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// Rejilla responsive de tarjetas: reparte el ancho en columnas según el
/// espacio disponible (`minItemWidth`) con separación uniforme.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.minItemWidth = 200,
    this.maxColumns = 4,
    this.spacing = 10,
  });

  final List<Widget> children;
  final double minItemWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        var columns = ((available + spacing) / (minItemWidth + spacing))
            .floor();
        if (columns < 1) columns = 1;
        if (columns > maxColumns) columns = maxColumns;
        if (columns > children.length) columns = children.length;
        final width = (available - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children)
              SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}
