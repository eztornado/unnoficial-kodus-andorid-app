import 'package:material_ui/material_ui.dart';

/// Paleta oficial de Kodus, tomada de los tokens del panel web
/// (`apps/web/src/app/globals.css` de kodustech/kodus-ai).
///
/// Kodus es **dark-first**: la app arranca en modo oscuro con estos valores.
abstract final class KodusColors {
  // ── Fondos ────────────────────────────────────────────────────────
  static const Color bg = Color(0xFF101019); // fondo base
  static const Color bg2 = Color(0xFF181825); // tarjetas
  static const Color bg3 = Color(0xFF202032); // elevado
  static const Color bg4 = Color(0xFF30304B);
  static const Color bgInput = Color(0xFF181825);
  static const Color bgElevated = Color(0xFF202032);

  // ── Bordes ────────────────────────────────────────────────────────
  static const Color border = Color(0xFF30304B);
  static const Color borderStrong = Color(0xFF3D3D5C);

  // ── Texto ─────────────────────────────────────────────────────────
  static const Color text = Color(0xFFF3F3F7);
  static const Color textMuted = Color(0xFFCDCDDF);
  static const Color textDim = Color(0x80F3F3F7); // 50 %

  // ── Acento de marca (naranja Kodus) ───────────────────────────────
  static const Color accent = Color(0xFFF8B76D);
  static const Color accentHover = Color(0xFFFFCA8A);
  static const Color accentDark = Color(0xFF443024);
  static const Color accentSoft = Color(0x1AF8B76D); // 10 %
  static const Color accentGlow = Color(0x38F8B76D); // 22 %
  static const Color accentFg = Color(0xFF1A0F04); // texto sobre acento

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

  /// Severidad → color (issues, sugerencias, reglas, escaneos).
  static Color severity(String normalized) => switch (normalized) {
    'critical' => red,
    'high' => orange,
    'low' => info,
    _ => yellow,
  };

  /// Color de estado de PR / escaneo.
  static Color status(String normalized) => switch (normalized) {
    'open' || 'opened' || 'queued' || 'running' => info,
    'merged' || 'completed' => green,
    'closed' || 'failed' => red,
    'stopped_by_budget' || 'cancelled' || 'changes_requested' => orange,
    _ => textDim,
  };
}
