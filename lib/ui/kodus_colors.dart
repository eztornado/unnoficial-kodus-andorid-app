import 'package:material_ui/material_ui.dart';

/// Paleta oficial de Kodus, tomada de los tokens del panel web
/// (`apps/web/src/app/globals.css` de kodustech/kodus-ai).
///
/// Kodus es **dark-first**: la app arranca en modo oscuro con estos valores.
/// Los nombres `cardLv*` y `textPrimary/Secondary/Tertiary` replican los
/// tokens de Tailwind del web (`--color-card-lv1`, `--color-text-secondary`…)
/// para que la interfaz móvil hable el mismo idioma visual.
abstract final class KodusColors {
  // ── Fondos ────────────────────────────────────────────────────────
  static const Color bg = Color(0xFF101019); // fondo base
  static const Color bg2 = Color(0xFF181825); // tarjetas (card-lv1)
  static const Color bg3 = Color(0xFF202032); // elevado (card-lv2)
  static const Color bg4 = Color(0xFF30304B); // card-lv3
  static const Color bgInput = Color(0xFF181825);
  static const Color bgElevated = Color(0xFF202032);

  /// Tokens del web: card-lv1 / card-lv2 / card-lv3.
  static const Color cardLv1 = bg2;
  static const Color cardLv2 = bg3;
  static const Color cardLv3 = bg4;

  // ── Bordes ────────────────────────────────────────────────────────
  static const Color border = Color(0xFF30304B);
  static const Color borderStrong = Color(0xFF3D3D5C);

  // ── Texto ─────────────────────────────────────────────────────────
  static const Color text = Color(0xFFF3F3F7);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textMuted = Color(0xFFCDCDDF);
  static const Color textSecondary = Color(0xFFCDCDDF);
  static const Color textDim = Color(0x80F3F3F7); // 50 %
  static const Color textTertiary = textDim;

  // ── Acento de marca (naranja Kodus) ───────────────────────────────
  static const Color accent = Color(0xFFF8B76D);
  static const Color accentHover = Color(0xFFFFCA8A);
  static const Color accentDark = Color(0xFF443024);
  static const Color accentSoft = Color(0x1AF8B76D); // 10 %
  static const Color accentGlow = Color(0x38F8B76D); // 22 %
  static const Color accentFg = Color(0xFF1A0F04); // texto sobre acento
  static const Color primaryLight = accent;
  static const Color primaryDark = accentDark;

  // ── Secundarios (Kody: violeta) ───────────────────────────────────
  static const Color secondary = Color(0xFFC9BBF2);
  static const Color secondaryDark = Color(0xFF312B4B);
  static const Color tertiary = Color(0xFFFDBFBF);
  static const Color tertiaryDark = Color(0xFF592830);

  // ── Estado ────────────────────────────────────────────────────────
  static const Color green = Color(0xFF42BE65);
  static const Color red = Color(0xFFFA5867);
  static const Color yellow = Color(0xFFF2C631);
  static const Color orange = Color(0xFFFF8B40);
  static const Color info = Color(0xFF5190FF);

  static const Color success = green;
  static const Color warning = orange;
  static const Color alert = yellow;
  static const Color danger = red;

  /// Severidad → color (issues, sugerencias, reglas, escaneos).
  static Color severity(String normalized) => switch (normalized) {
    'critical' => red,
    'high' => orange,
    'medium' => yellow,
    'low' => info,
    _ => textDim,
  };

  /// Color de estado de PR / escaneo / run de review.
  static Color status(String normalized) => switch (normalized) {
    'open' || 'opened' || 'queued' || 'running' || 'pending' => info,
    'merged' || 'completed' || 'success' => green,
    'closed' || 'failed' || 'error' => red,
    'partial_error' => orange,
    'stopped_by_budget' || 'cancelled' || 'changes_requested' || 'skipped' =>
      yellow,
    'in_progress' || 'executing' => info,
    _ => textDim,
  };

  /// Color de estado de un issue.
  static Color issueStatus(String normalized) => switch (normalized) {
    'open' => red,
    'resolved' => green,
    'dismissed' => textDim,
    _ => info,
  };
}
