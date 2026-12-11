import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lieferpanel/delivery/presentation/dashboard.dart';
import 'package:lieferpanel/delivery/presentation/panel_theme.dart';

void main() => runApp(const ProviderScope(child: LieferPanelApp()));

class LieferPanelApp extends StatelessWidget {
  const LieferPanelApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LieferPanel',
    debugShowCheckedModeBanner: false,
    theme: buildPanelTheme(),
    darkTheme: buildPanelTheme(brightness: Brightness.dark),
    home: const DeliveryDashboard(),
  );
}
