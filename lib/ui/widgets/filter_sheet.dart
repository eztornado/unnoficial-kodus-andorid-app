import 'package:material_ui/material_ui.dart';

import '../kodus_colors.dart';
import 'common.dart';

/// Opción de una hoja de selección.
class SheetOption<T> {
  const SheetOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
    this.color,
  });

  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
  final Color? color;
}

/// Hoja inferior de selección única con el aspecto del panel web.
///
/// Devuelve el valor elegido o `null` si se descarta la hoja.
Future<T?> showOptionSheet<T>({
  required BuildContext context,
  required String title,
  required List<SheetOption<T>> options,
  required T selected,
  String? subtitle,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: KodusColors.cardLv1,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: KodusColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: theme.textTheme.titleMedium),
                              if (subtitle != null &&
                                  subtitle.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: KodusColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cerrar',
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          icon: const Icon(Icons.close, size: 18),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: KodusColors.border),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final option in options)
                            _SheetOptionTile<T>(
                              option: option,
                              active: option.value == selected,
                              onTap: () =>
                                  Navigator.of(sheetContext).pop(option.value),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _SheetOptionTile<T> extends StatelessWidget {
  const _SheetOptionTile({
    required this.option,
    required this.active,
    required this.onTap,
  });

  final SheetOption<T> option;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = option.color ?? KodusColors.text;
    return Material(
      color: active ? KodusColors.accentSoft : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        hoverColor: KodusColors.cardLv2,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if (option.icon != null) ...[
                Icon(option.icon, size: 16, color: color),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: active ? KodusColors.text : color,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if (option.subtitle != null &&
                        option.subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        option.subtitle!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: KodusColors.textDim,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (active)
                const Icon(
                  Icons.check_rounded,
                  size: 17,
                  color: KodusColors.accent,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chip de filtro activo con botón para quitarlo.
class ActiveFilterChip extends StatelessWidget {
  const ActiveFilterChip({
    super.key,
    required this.label,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
      decoration: BoxDecoration(
        color: KodusColors.accentSoft,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: KodusColors.accent.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: KodusColors.accent,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 2),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(4),
            child: const Padding(
              padding: EdgeInsets.all(1),
              child: Icon(
                Icons.close_rounded,
                size: 12,
                color: KodusColors.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta desplegable con estética Kodus (sustituye a `ExpansionTile`).
class ExpandablePanel extends StatefulWidget {
  const ExpandablePanel({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.children = const [],
    this.initiallyExpanded = false,
    this.padding = EdgeInsets.zero,
    this.headerPadding = const EdgeInsets.all(12),
    this.onTap,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final List<Widget> children;
  final bool initiallyExpanded;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry headerPadding;
  final VoidCallback? onTap;

  @override
  State<ExpandablePanel> createState() => _ExpandablePanelState();
}

class _ExpandablePanelState extends State<ExpandablePanel> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    return KPanel(
      padding: widget.padding,
      clip: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                setState(() => _expanded = !_expanded);
                widget.onTap?.call();
              },
              splashFactory: NoSplash.splashFactory,
              hoverColor: KodusColors.cardLv2.withValues(alpha: 0.45),
              child: Padding(
                padding: widget.headerPadding,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.leading != null) ...[
                      widget.leading!,
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          widget.title,
                          if (widget.subtitle != null) ...[
                            const SizedBox(height: 3),
                            widget.subtitle!,
                          ],
                        ],
                      ),
                    ),
                    if (widget.trailing != null) ...[
                      const SizedBox(width: 8),
                      widget.trailing!,
                    ],
                    if (widget.children.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Icon(
                        _expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: KodusColors.textDim,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (_expanded && widget.children.isNotEmpty) ...[
            const Divider(height: 1, color: KodusColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: widget.children,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
