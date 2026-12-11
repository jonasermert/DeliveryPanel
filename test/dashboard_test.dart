import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lieferpanel/delivery/application/delivery_controller.dart';
import 'package:lieferpanel/main.dart';
import 'package:material_ui/material_ui.dart';

import 'delivery_controller_test.dart' show MemoryStore, newController;

void main() {
  testWidgets('renders the tour and queues a pickup in a simulated dead zone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1240, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final delivery = newController(MemoryStore());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [deliveryProvider.overrideWith((ref) => delivery)],
        child: const LieferPanelApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Tour & Zustellung'), findsOneWidget);
    expect(find.text('Abholung bestätigen'), findsOneWidget);
    final offline = find.text('Funkloch simulieren');
    await tester.ensureVisible(offline);
    await tester.tap(offline);
    await tester.pump();

    final pickup = find.text('Abholung bestätigen');
    await tester.ensureVisible(pickup);
    await tester.tap(pickup);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Zustellung bestätigen'), findsOneWidget);
    expect(delivery.pending.single.stopId, 'pickup-17');
    expect(tester.takeException(), isNull);
  });
}
