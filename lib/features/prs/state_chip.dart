import 'package:material_ui/material_ui.dart';

/// Chip de estado de un PR (ABIERTO, MERGEADO, CERRADO, CAMBIOS…).
class StateChip extends StatelessWidget {
  const StateChip({super.key, required this.state});

  final String state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (color, label) = switch (state.toLowerCase()) {
      'open' || 'opened' => (Colors.green, 'ABIERTO'),
      'merged' => (Colors.indigo, 'MERGEADO'),
      'closed' => (Colors.red, 'CERRADO'),
      'changes_requested' || 'changesrequested' => (Colors.orange, 'CAMBIOS'),
      _ => (theme.colorScheme.onSurfaceVariant, state.toUpperCase()),
    };
    return Chip(
      visualDensity: VisualDensity.compact,
      backgroundColor: color.withValues(alpha: 0.15),
      side: BorderSide(color: color.withValues(alpha: 0.4)),
      label: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}
