import 'package:material_ui/material_ui.dart';

class MagicThemeSpec {
  final String id;
  final String name;
  final String subtitle;
  final Brightness brightness;
  final Color swatchPrimary;
  final Color swatchAccent;
  final List<Color> bgGradient;
  final Color ornamentColor;
  final Color ornamentSecondary;
  final Color accentGold;
  final Color glassTint;
  final Color glassBorder;
  final Color userBubbleTint;
  final Color assistantBubbleTint;
  final Color textPrimary;
  final Color textSecondary;

  const MagicThemeSpec({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.brightness,
    required this.swatchPrimary,
    required this.swatchAccent,
    required this.bgGradient,
    required this.ornamentColor,
    required this.ornamentSecondary,
    required this.accentGold,
    required this.glassTint,
    required this.glassBorder,
    required this.userBubbleTint,
    required this.assistantBubbleTint,
    required this.textPrimary,
    required this.textSecondary,
  });

  bool get isLight => brightness == Brightness.light;
}

class MagicThemes {
  static const crimsonGold = MagicThemeSpec(
    id: 'crimson_gold',
    name: '绯红鎏金',
    subtitle: '默认 · 魔法典籍金红',
    brightness: Brightness.dark,
    swatchPrimary: Color(0xFFB71C2E),
    swatchAccent: Color(0xFFE6BE68),
    bgGradient: [
      Color(0xFF1A070B),
      Color(0xFF2B0B12),
      Color(0xFF18060A),
    ],
    ornamentColor: Color(0xFFE5BD66),
    ornamentSecondary: Color(0xFFC73848),
    accentGold: Color(0xFFE8C26E),
    glassTint: Color(0xFFFFD8C8),
    glassBorder: Color(0xFFE8C26E),
    userBubbleTint: Color(0xFFB52236),
    assistantBubbleTint: Color(0xFF2A0D14),
    textPrimary: Color(0xFFFAF2E6),
    textSecondary: Color(0xFFD9C2B4),
  );

  static const sapphireBlue = MagicThemeSpec(
    id: 'sapphire_blue',
    name: '星辉蔚蓝',
    subtitle: '深邃星象蓝银',
    brightness: Brightness.dark,
    swatchPrimary: Color(0xFF1D4E9E),
    swatchAccent: Color(0xFF8CC8FF),
    bgGradient: [
      Color(0xFF060E1F),
      Color(0xFF0D1E3D),
      Color(0xFF071024),
    ],
    ornamentColor: Color(0xFF8DC8FF),
    ornamentSecondary: Color(0xFF3E78D1),
    accentGold: Color(0xFF8DC8FF),
    glassTint: Color(0xFFD6EAFF),
    glassBorder: Color(0xFF8CC8FF),
    userBubbleTint: Color(0xFF1E52A8),
    assistantBubbleTint: Color(0xFF0E1D3B),
    textPrimary: Color(0xFFF0F6FF),
    textSecondary: Color(0xFFB3C7E6),
  );

  static const ivoryGold = MagicThemeSpec(
    id: 'ivory_gold',
    name: '圣洁羊皮',
    subtitle: '典雅象牙白鎏金',
    brightness: Brightness.light,
    swatchPrimary: Color(0xFFF6EFE2),
    swatchAccent: Color(0xFFC4923A),
    bgGradient: [
      Color(0xFFF8F3E8),
      Color(0xFFF1E6D2),
      Color(0xFFF9F4EA),
    ],
    ornamentColor: Color(0xFFB8842E),
    ornamentSecondary: Color(0xFFD4A759),
    accentGold: Color(0xFFAD7924),
    glassTint: Color(0xFFFFFFFF),
    glassBorder: Color(0xFFC99B48),
    userBubbleTint: Color(0xFFD49B3E),
    assistantBubbleTint: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF2B2016),
    textSecondary: Color(0xFF6B5744),
  );

  static const emeraldGreen = MagicThemeSpec(
    id: 'emerald_green',
    name: '翡翠秘境',
    subtitle: '秘林祖母绿银金',
    brightness: Brightness.dark,
    swatchPrimary: Color(0xFF146B4A),
    swatchAccent: Color(0xFF7BE0B2),
    bgGradient: [
      Color(0xFF061611),
      Color(0xFF0C2A20),
      Color(0xFF061510),
    ],
    ornamentColor: Color(0xFF8CE0B8),
    ornamentSecondary: Color(0xFFD8B86A),
    accentGold: Color(0xFF7DE0B3),
    glassTint: Color(0xFFD2F7E7),
    glassBorder: Color(0xFF7CE0B4),
    userBubbleTint: Color(0xFF146E4C),
    assistantBubbleTint: Color(0xFF0B241C),
    textPrimary: Color(0xFFECFBF4),
    textSecondary: Color(0xFFACD4C3),
  );

  static const arcanePurple = MagicThemeSpec(
    id: 'arcane_purple',
    name: '秘法星紫',
    subtitle: '暗夜奥术紫金',
    brightness: Brightness.dark,
    swatchPrimary: Color(0xFF6332A8),
    swatchAccent: Color(0xFFD8B4FE),
    bgGradient: [
      Color(0xFF11081F),
      Color(0xFF1F0F38),
      Color(0xFF0F071C),
    ],
    ornamentColor: Color(0xFFD7B2FF),
    ornamentSecondary: Color(0xFFE5BD66),
    accentGold: Color(0xFFDAB6FF),
    glassTint: Color(0xFFECD9FF),
    glassBorder: Color(0xFFD7B2FF),
    userBubbleTint: Color(0xFF6B35B8),
    assistantBubbleTint: Color(0xFF1D0E33),
    textPrimary: Color(0xFFF6F0FF),
    textSecondary: Color(0xFFCBBCE0),
  );

  static const all = <MagicThemeSpec>[
    crimsonGold,
    sapphireBlue,
    ivoryGold,
    emeraldGreen,
    arcanePurple,
  ];

  static MagicThemeSpec byId(String id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return crimsonGold;
  }

  static ThemeData buildThemeData(MagicThemeSpec spec) {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: spec.swatchPrimary,
      brightness: spec.brightness,
      primary: spec.accentGold,
      secondary: spec.swatchPrimary,
      tertiary: spec.ornamentSecondary,
      surface: spec.bgGradient[1],
    );

    return ThemeData(
      useMaterial3: true,
      brightness: spec.brightness,
      colorScheme: baseScheme.copyWith(
        onSurface: spec.textPrimary,
        onSurfaceVariant: spec.textSecondary,
        primaryContainer: spec.swatchPrimary.withValues(
          alpha: spec.isLight ? 0.22 : 0.45,
        ),
        onPrimaryContainer: spec.textPrimary,
      ),
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: spec.textPrimary,
        titleTextStyle: TextStyle(
          color: spec.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: spec.isLight
            ? const Color(0xFFF9F3E8).withValues(alpha: 0.94)
            : spec.bgGradient[1].withValues(alpha: 0.92),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: spec.glassBorder.withValues(alpha: 0.42),
            width: 1,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: spec.isLight
            ? const Color(0xFFF9F3E8).withValues(alpha: 0.94)
            : spec.bgGradient[1].withValues(alpha: 0.92),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          side: BorderSide(
            color: spec.glassBorder.withValues(alpha: 0.35),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: spec.glassTint.withValues(alpha: spec.isLight ? 0.45 : 0.08),
        labelStyle: TextStyle(color: spec.textSecondary),
        hintStyle: TextStyle(color: spec.textSecondary.withValues(alpha: 0.7)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: spec.glassBorder.withValues(alpha: 0.3),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: spec.glassBorder.withValues(alpha: 0.28),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(
            color: spec.accentGold.withValues(alpha: 0.85),
            width: 1.4,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor:
            spec.glassTint.withValues(alpha: spec.isLight ? 0.38 : 0.10),
        selectedColor: spec.accentGold.withValues(alpha: 0.32),
        side: BorderSide(
          color: spec.glassBorder.withValues(alpha: 0.35),
        ),
        labelStyle: TextStyle(color: spec.textPrimary, fontSize: 12.5),
      ),
    );
  }
}
