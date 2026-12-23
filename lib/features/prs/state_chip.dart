import 'package:material_ui/material_ui.dart';

import '../../ui/format.dart';
import '../../ui/kodus_colors.dart';
import '../../ui/widgets/common.dart';

/// Badge de estado de un PR con los tokens del panel web.
class StateChip extends StatelessWidget {
  const StateChip({super.key, required this.state});

  final String state;

  @override
  Widget build(BuildContext context) {
    final normalized = state.toLowerCase();
    final color = switch (normalized) {
      'changes_requested' || 'changesrequested' => KodusColors.orange,
      _ => KodusColors.status(normalized),
    };
    final label = switch (normalized) {
      'changes_requested' || 'changesrequested' => 'Cambios solicitados',
      _ => prStateLabel(state),
    };
    return StatusBadge(label: label, color: color, dense: true);
  }
}
