import 'package:material_ui/material_ui.dart';

const panelAccent = Color(0xff6929df);
const panelLavender = Color(0xffeee6ff);
const panelInk = Color(0xff171619);
const panelBorder = Color(0xffdedbe2);
const panelMuted = Color(0xff615b69);

ThemeData buildPanelTheme({Brightness brightness = Brightness.light}) {
  final dark = brightness == Brightness.dark;
  final border = dark ? const Color(0xff463e4e) : panelBorder;
  final colors =
      ColorScheme.fromSeed(
        seedColor: panelAccent,
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xffc7a8ff) : panelAccent,
        onPrimary: dark ? panelInk : Colors.white,
        primaryContainer: panelLavender,
        onPrimaryContainer: panelInk,
        surface: dark ? const Color(0xff242127) : Colors.white,
        onSurface: dark ? const Color(0xfff8f2fd) : panelInk,
        onSurfaceVariant: dark ? const Color(0xffc7bdce) : panelMuted,
        outline: dark ? const Color(0xffa99db2) : panelMuted,
        outlineVariant: border,
      );
  return ThemeData(
    colorScheme: colors,
    scaffoldBackgroundColor: dark
        ? const Color(0xff18161b)
        : const Color(0xfffaf9fb),
    dividerColor: border,
    cardTheme: CardThemeData(
      color: colors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        side: BorderSide(color: border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        side: BorderSide(color: border),
      ),
    ),
  );
}
