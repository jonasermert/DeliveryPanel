class Point {
  const Point(this.lat, this.lon);

  final double lat;
  final double lon;

  String get osrm => '$lon,$lat';
  List<double> get geoJson => [lon, lat];
  Map<String, double> toJson() => {'lat': lat, 'lon': lon};

  factory Point.fromJson(Map<String, dynamic> json) {
    final lat = (json['lat'] as num).toDouble();
    final lon = (json['lon'] as num).toDouble();
    if (!lat.isFinite || lat.abs() > 90 || !lon.isFinite || lon.abs() > 180) {
      throw const FormatException('Ungültige Koordinaten');
    }
    return Point(lat, lon);
  }

  factory Point.fromGeoJson(List<dynamic> pair) =>
      Point.fromJson({'lat': pair[1], 'lon': pair[0]});
}

enum StopKind { pickup, dropoff }

class Stop {
  const Stop(
    this.id,
    this.name,
    this.address,
    this.point,
    this.kind, {
    this.requiresPickup,
  });

  final String id;
  final String name;
  final String address;
  final Point point;
  final StopKind kind;
  final String? requiresPickup;
}

const depot = Point(50.97284, 11.03813);

const stops = [
  Stop(
    'pickup-17',
    'Abholung am Anger',
    'Anger 1, Erfurt',
    Point(50.97652, 11.03404),
    StopKind.pickup,
  ),
  Stop(
    'dropoff-17',
    'Zustellung am Domplatz',
    'Domplatz 6, Erfurt',
    Point(50.97707, 11.02383),
    StopKind.dropoff,
    requiresPickup: 'pickup-17',
  ),
  Stop(
    'dropoff-21',
    'Zustellung am Fischmarkt',
    'Fischmarkt 1, Erfurt',
    Point(50.97805, 11.02935),
    StopKind.dropoff,
  ),
  Stop(
    'dropoff-23',
    'Zustellung an der Oper',
    'Theaterplatz 1, Erfurt',
    Point(50.97569, 11.01835),
    StopKind.dropoff,
  ),
];

Stop stopById(String id) => stops.firstWhere((stop) => stop.id == id);

enum RouteSource { road, simulation }

class Leg {
  const Leg(this.points, this.meters, this.seconds, this.source);

  final List<Point> points;
  final double meters;
  final double seconds;
  final RouteSource source;

  factory Leg.fromJson(Map<String, dynamic> json) {
    final points = (json['coordinates'] as List)
        .map((pair) => Point.fromGeoJson(pair as List))
        .toList(growable: false);
    final meters = (json['meters'] as num).toDouble();
    final seconds = (json['seconds'] as num).toDouble();
    if (points.length < 2 ||
        !meters.isFinite ||
        meters < 0 ||
        !seconds.isFinite ||
        seconds < 0) {
      throw const FormatException('Ungültiges Teilstück');
    }
    return Leg(
      points,
      meters,
      seconds,
      RouteSource.values.byName(json['source'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'coordinates': points.map((point) => point.geoJson).toList(),
    'meters': meters,
    'seconds': seconds,
    'source': source.name,
  };
}

class StopEvent {
  const StopEvent(this.id, this.stopId, this.occurredAt);

  final String id;
  final String stopId;
  final DateTime occurredAt;

  factory StopEvent.fromJson(Map<String, dynamic> json) => StopEvent(
    json['id'] as String,
    json['stopId'] as String,
    DateTime.parse(json['occurredAt'] as String),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'stopId': stopId,
    'occurredAt': occurredAt.toUtc().toIso8601String(),
  };
}

class Tour {
  const Tour(this.revision, this.order, this.completed);

  static const initial = Tour(0, [
    'pickup-17',
    'dropoff-17',
    'dropoff-21',
    'dropoff-23',
  ], {});

  final int revision;
  final List<String> order;
  final Set<String> completed;

  Iterable<String> get remaining =>
      order.where((id) => !completed.contains(id));

  factory Tour.fromJson(Map<String, dynamic> json) => Tour(
    json['revision'] as int,
    List<String>.unmodifiable((json['order'] as List).cast<String>()),
    Set<String>.unmodifiable((json['completed'] as List).cast<String>()),
  );

  Map<String, dynamic> toJson() => {
    'revision': revision,
    'order': order,
    'completed': completed.toList(),
  };
}
