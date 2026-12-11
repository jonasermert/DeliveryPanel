import 'package:flutter_test/flutter_test.dart';
import 'package:lieferpanel/delivery/domain/delivery.dart';
import 'package:lieferpanel/delivery/domain/planner.dart';

void main() {
  test('finds the best open tour from an asymmetric duration matrix', () {
    final order = planStops(
      open: [stops[0], stops[2], stops[3]],
      completed: {},
      durations: [
        [0, 300, 420, 240],
        [300, 0, 180, 360],
        [460, 240, 0, 90],
        [250, 240, 480, 0],
      ],
    );
    expect(order, ['pickup-17', 'dropoff-21', 'dropoff-23']);
  });

  test('keeps the active stop and requires pickup before dropoff', () {
    final order = planStops(
      open: [stops[0], stops[1], stops[2]],
      completed: {},
      lockedFirst: stops[2].id,
      durations: [
        [0, 5, 1, 4],
        [6, 0, 8, 8],
        [2, 6, 0, 9],
        [3, 5, 1, 0],
      ],
    );
    expect(order, ['dropoff-21', 'pickup-17', 'dropoff-17']);
  });

  test('returns an explicit failure for disconnected stops', () {
    expect(
      () => planStops(
        open: [stops.first],
        completed: {},
        durations: [
          [0, null],
          [null, 0],
        ],
      ),
      throwsA(isA<NoTour>()),
    );
  });

  test('converts GeoJSON longitude and latitude without swapping points', () {
    final point = Point.fromGeoJson([11.03404, 50.97652]);
    expect(point.lat, 50.97652);
    expect(point.lon, 11.03404);
    expect(point.osrm, '11.03404,50.97652');
  });
}
