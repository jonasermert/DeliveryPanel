import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lieferpanel/delivery/application/delivery_controller.dart';
import 'package:lieferpanel/delivery/data/delivery_api.dart';
import 'package:lieferpanel/delivery/data/local_store.dart';

class MemoryStore extends LocalStore {
  MemoryStore() : super('test');

  DeliverySnapshot snapshot = DeliverySnapshot.initial;

  @override
  Future<DeliverySnapshot> load() async => snapshot;

  @override
  Future<void> save(DeliverySnapshot next) async => snapshot = next;
}

DeliveryController newController(MemoryStore store) => DeliveryController(
  DeliveryApi(baseUri: null, client: http.Client()),
  store,
);

void main() {
  test(
    'offline completion persists, advances active stop and syncs after restore',
    () async {
      final store = MemoryStore();
      final first = newController(store);
      await Future<void>.delayed(Duration.zero);
      expect(first.active?.id, 'pickup-17');

      first.setOffline(true);
      await first.completeStop();
      expect(store.snapshot.pending.single.stopId, 'pickup-17');
      expect(first.active?.id, 'dropoff-17');
      expect(first.routeStatus, RouteStatus.unavailable);
      first.dispose();

      final second = newController(store);
      addTearDown(second.dispose);
      await Future<void>.delayed(Duration.zero);
      expect(second.pending, isEmpty);
      expect(second.tour.completed, contains('pickup-17'));
      expect(second.active?.id, 'dropoff-17');
    },
  );

  test(
    'shows a cached route for the same stop when the connection drops',
    () async {
      final delivery = newController(MemoryStore());
      addTearDown(delivery.dispose);
      await Future<void>.delayed(Duration.zero);
      await delivery.loadRoute();
      delivery.setOffline(true);
      expect(delivery.leg?.stopId, 'pickup-17');
      expect(delivery.routeStatus, RouteStatus.cached);
    },
  );
}
