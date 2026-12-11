import 'dart:math' as math;

import 'package:lieferpanel/delivery/domain/delivery.dart';

class NoTour implements Exception {
  const NoTour();
}

List<String> planStops({
  required List<Stop> open,
  required Set<String> completed,
  required List<List<double?>> durations,
  String? lockedFirst,
}) {
  final size = open.length + 1;
  if (open.length > 9 ||
      durations.length != size ||
      durations.any(
        (row) =>
            row.length != size ||
            row.any((cost) => cost != null && (!cost.isFinite || cost < 0)),
      )) {
    throw ArgumentError(
      'Die Matrix muss zum Start und zu den offenen Stopps passen',
    );
  }

  var bestCost = double.infinity;
  List<String>? bestOrder;
  final path = <String>[];
  final visited = {...completed};

  void search(int previous, double cost) {
    if (cost >= bestCost) return;
    if (path.length == open.length) {
      bestCost = cost;
      bestOrder = List.unmodifiable(path);
      return;
    }

    for (var index = 0; index < open.length; index++) {
      final stop = open[index];
      final edge = durations[previous][index + 1];
      if (edge == null ||
          visited.contains(stop.id) ||
          (path.isEmpty && lockedFirst != null && stop.id != lockedFirst) ||
          (stop.requiresPickup != null &&
              !visited.contains(stop.requiresPickup))) {
        continue;
      }

      path.add(stop.id);
      visited.add(stop.id);
      search(index + 1, cost + edge);
      visited.remove(stop.id);
      path.removeLast();
    }
  }

  search(0, 0);
  return bestOrder ?? (throw const NoTour());
}

double distanceMeters(Point a, Point b) {
  const radians = math.pi / 180;
  final lat = (b.lat - a.lat) * radians / 2;
  final lon = (b.lon - a.lon) * radians / 2;
  final h =
      math.pow(math.sin(lat), 2) +
      math.cos(a.lat * radians) *
          math.cos(b.lat * radians) *
          math.pow(math.sin(lon), 2);
  return 12742000 * math.asin(math.sqrt(h.clamp(0, 1)));
}

List<List<double?>> simulationDurations(List<Point> points) => [
  for (final from in points)
    [for (final to in points) distanceMeters(from, to) / 5],
];

Leg simulationLeg(Point from, Point to) {
  final meters = distanceMeters(from, to);
  return Leg([from, to], meters, meters / 5, RouteSource.simulation);
}
