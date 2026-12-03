import 'package:material_ui/material_ui.dart';

import '../models/item.dart';

const _seed = Color(0xFF1D5C96);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: brightness);
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    fontFamily: 'Roboto',
  );
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.secondaryContainer,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Farbe für Warnungen (Mindestbestand), unabhängig vom Farbschema gut lesbar.
Color warningColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFFB74D)
    : const Color(0xFFB26A00);

Color conditionColor(BuildContext context, ItemCondition c) {
  final scheme = Theme.of(context).colorScheme;
  switch (c) {
    case ItemCondition.good:
      return Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF81C784)
          : const Color(0xFF2E7D32);
    case ItemCondition.used:
      return scheme.onSurfaceVariant;
    case ItemCondition.repair:
      return warningColor(context);
    case ItemCondition.broken:
      return scheme.error;
  }
}

IconData conditionIcon(ItemCondition c) {
  switch (c) {
    case ItemCondition.good:
      return Icons.check_circle_outline;
    case ItemCondition.used:
      return Icons.history_toggle_off;
    case ItemCondition.repair:
      return Icons.build_outlined;
    case ItemCondition.broken:
      return Icons.report_gmailerrorred;
  }
}

/// Wählt anhand des Kategorienamens ein passendes Symbol.
IconData categoryIcon(String category) {
  final c = category.toLowerCase();
  bool has(List<String> words) => words.any(c.contains);
  if (has(['zelt', 'blache', 'plane'])) return Icons.festival_outlined;
  if (has(['koch', 'küche', 'kueche', 'geschirr', 'essen'])) {
    return Icons.soup_kitchen_outlined;
  }
  if (has(['spiel', 'sport', 'ball'])) return Icons.sports_soccer_outlined;
  if (has(['werkzeug', 'bau', 'holz'])) return Icons.handyman_outlined;
  if (has(['bastel', 'farbe', 'papier'])) return Icons.palette_outlined;
  if (has(['licht', 'strom', 'lampe', 'kabel'])) {
    return Icons.lightbulb_outline;
  }
  if (has(['erste hilfe', 'apotheke', 'sanität', 'sani'])) {
    return Icons.medical_services_outlined;
  }
  if (has(['musik', 'ton'])) return Icons.music_note_outlined;
  if (has(['seil', 'pionier', 'knoten'])) return Icons.linear_scale;
  if (has(['büro', 'buero', 'schreib'])) return Icons.edit_note;
  if (has(['deko', 'fest'])) return Icons.celebration_outlined;
  return Icons.inventory_2_outlined;
}

String formatDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
