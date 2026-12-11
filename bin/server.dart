import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:lieferpanel/delivery/domain/delivery.dart';
import 'package:lieferpanel/delivery/domain/planner.dart';

Future<void> main() async {
  final env = Platform.environment;
  final service = DeliveryServer(
    File(env['TOUR_FILE'] ?? 'var/tour.json'),
    env['OSRM_URL'] == null ? null : Uri.parse(env['OSRM_URL']!),
  );
  final server = await HttpServer.bind(
    env['BIND_ADDRESS'] ?? '127.0.0.1',
    int.parse(env['PORT'] ?? '8080'),
  );
  stdout.writeln(
    'LieferPanel: http://${server.address.address}:${server.port}',
  );
  await for (final request in server) {
    service.handle(request);
  }
}

class ApiError implements Exception {
  const ApiError(this.status, this.message);
  final int status;
  final String message;
}

class DeliveryServer {
  DeliveryServer(this.file, this.osrm) {
    if (file.existsSync()) {
      final saved = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      tour = Tour.fromJson(saved['tour'] as Map<String, dynamic>);
      events = Map<String, String>.from(saved['events'] as Map);
    }
  }

  final File file;
  final Uri? osrm;
  final client = http.Client();
  Tour tour = Tour.initial;
  Map<String, String> events = {};
  DateTime? lastHeartbeat;
  Point? lastPosition;
  DateTime? lastPositionAt;

  bool get online {
    final heartbeat = lastHeartbeat;
    return heartbeat != null &&
        DateTime.now().difference(heartbeat) < const Duration(seconds: 150);
  }

  void save(Tour value, Map<String, String> receipts) {
    file.parent.createSync(recursive: true);
    final temp = File('${file.path}.tmp');
    temp.writeAsStringSync(
      jsonEncode({'tour': value.toJson(), 'events': receipts}),
      flush: true,
    );
    temp.renameSync(file.path);
    tour = value;
    events = receipts;
  }

  Future<Map<String, dynamic>> osrmGet(
    String path,
    List<Point> points,
    Map<String, String> query,
  ) async {
    final coordinates = points.map((point) => point.osrm).join(';');
    final uri = osrm!
        .resolve('/$path/v1/driving/$coordinates')
        .replace(queryParameters: query);
    final response = await client.get(uri).timeout(const Duration(seconds: 6));
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200 || json['code'] != 'Ok') {
      throw const ApiError(502, 'OSRM konnte die Anfrage nicht berechnen');
    }
    return json;
  }

  Future<List<List<double?>>> table(List<Point> points) async {
    if (osrm == null || points.length < 2) return simulationDurations(points);
    final json = await osrmGet('table', points, {'annotations': 'duration'});
    return (json['durations'] as List)
        .map(
          (row) => (row as List)
              .map((value) => (value as num?)?.toDouble())
              .toList(),
        )
        .toList();
  }

  Future<Leg> route(Point from, Point to) async {
    if (osrm == null) return simulationLeg(from, to);
    final json = await osrmGet(
      'route',
      [from, to],
      {'overview': 'full', 'geometries': 'geojson', 'steps': 'false'},
    );
    final route = (json['routes'] as List).first as Map<String, dynamic>;
    return Leg.fromJson({
      'coordinates': route['geometry']['coordinates'],
      'meters': route['distance'],
      'seconds': route['duration'],
      'source': 'road',
    });
  }

  Future<Map<String, dynamic>> body(HttpRequest request) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request) {
      if (bytes.length + chunk.length > 8192) {
        throw const ApiError(413, 'Anfrage ist zu groß');
      }
      bytes.add(chunk);
    }
    return jsonDecode(utf8.decode(bytes.takeBytes())) as Map<String, dynamic>;
  }

  Stop stop(Object? id) {
    if (id is! String || !stops.any((stop) => stop.id == id)) {
      throw const ApiError(400, 'Unbekannter Stopp');
    }
    return stopById(id);
  }

  Future<Object> dispatch(HttpRequest request) async {
    final path = request.uri.path;
    if (request.method == 'GET') {
      return switch (path) {
        '/health' => {
          'ok': true,
          'routing': osrm == null ? 'simulation' : 'osrm',
        },
        '/tour' => tour.toJson(),
        '/presence' => {
          'online': online,
          'position': lastPosition?.toJson(),
          'positionAt': lastPositionAt?.toUtc().toIso8601String(),
        },
        _ => throw const ApiError(404, 'Unbekannter Endpunkt'),
      };
    }

    if (request.method != 'POST') {
      throw const ApiError(405, 'Methode nicht erlaubt');
    }
    final input = await body(request);
    switch (path) {
      case '/tour/plan':
        final before = tour;
        if (input['expectedRevision'] != before.revision) {
          throw const ApiError(409, 'Tour hat eine neuere Revision');
        }
        final open = before.remaining.map(stopById).toList();
        final lockedFirst = input['lockedFirst'] as String?;
        if (lockedFirst != null &&
            lockedFirst != before.remaining.firstOrNull) {
          throw const ApiError(409, 'Aktiver Stopp hat sich geändert');
        }
        final start = Point.fromJson(input['position'] as Map<String, dynamic>);
        final durations = await table([
          start,
          ...open.map((stop) => stop.point),
        ]);
        final next = planStops(
          open: open,
          completed: before.completed,
          durations: durations,
          lockedFirst: lockedFirst,
        );
        if (tour.revision != before.revision) {
          throw const ApiError(
            409,
            'Tour wurde während der Planung aktualisiert',
          );
        }
        save(
          Tour(before.revision + 1, [
            ...before.order.where(before.completed.contains),
            ...next,
          ], before.completed),
          events,
        );
        return tour.toJson();
      case '/tour/leg':
        final start = Point.fromJson(input['position'] as Map<String, dynamic>);
        final target = stop(input['stopId']);
        return (await route(start, target.point)).toJson();
      case '/tour/events':
        final event = StopEvent.fromJson(input);
        final target = stop(event.stopId);
        if (event.id.isEmpty || event.id.length > 160) {
          throw const ApiError(400, 'Ungültige Ereignis-ID');
        }
        final receipt = events[event.id];
        if (receipt != null && receipt != target.id) {
          throw const ApiError(
            409,
            'Ereignis-ID gehört zu einem anderen Stopp',
          );
        }
        if (receipt != null) return tour.toJson();
        if (!tour.completed.contains(target.id)) {
          if (target.requiresPickup != null &&
              !tour.completed.contains(target.requiresPickup)) {
            throw const ApiError(409, 'Zugehörige Abholung fehlt');
          }
          save(
            Tour(tour.revision + 1, tour.order, {...tour.completed, target.id}),
            {...events, event.id: target.id},
          );
        } else {
          save(tour, {...events, event.id: target.id});
        }
        return tour.toJson();
      case '/presence/heartbeat':
        lastHeartbeat = (input['active'] as bool) ? DateTime.now() : null;
        return {'online': online};
      case '/presence/position':
        final position = Point.fromJson(
          input['position'] as Map<String, dynamic>,
        );
        final recordedAt = DateTime.parse(input['recordedAt'] as String);
        if (lastPositionAt == null || recordedAt.isAfter(lastPositionAt!)) {
          lastPosition = position;
          lastPositionAt = recordedAt;
        }
        return {'ok': true};
      default:
        throw const ApiError(404, 'Unbekannter Endpunkt');
    }
  }

  Future<void> handle(HttpRequest request) async {
    final response = request.response;
    final origin = request.headers.value('origin');
    final originUri = origin == null ? null : Uri.tryParse(origin);
    if (origin != null &&
        (originUri?.host == 'localhost' || originUri?.host == '127.0.0.1')) {
      response.headers.set('Access-Control-Allow-Origin', origin);
      response.headers.set('Vary', 'Origin');
      response.headers.set(
        'Access-Control-Allow-Methods',
        'GET, POST, OPTIONS',
      );
      response.headers.set('Access-Control-Allow-Headers', 'Content-Type');
    }
    if (request.method == 'OPTIONS') {
      response.statusCode = HttpStatus.noContent;
      await response.close();
      return;
    }
    response.headers.contentType = ContentType.json;
    try {
      response.write(jsonEncode(await dispatch(request)));
    } on ApiError catch (error) {
      response.statusCode = error.status;
      response.write(jsonEncode({'error': error.message}));
    } on NoTour {
      response.statusCode = 422;
      response.write(jsonEncode({'error': 'Keine erreichbare Tour'}));
    } on FormatException {
      response.statusCode = 400;
      response.write(jsonEncode({'error': 'Ungültige Eingabedaten'}));
    } on TypeError {
      response.statusCode = 400;
      response.write(jsonEncode({'error': 'Ungültige Eingabedaten'}));
    } catch (error) {
      stderr.writeln(error);
      response.statusCode = 502;
      response.write(
        jsonEncode({'error': 'Dienst vorübergehend nicht verfügbar'}),
      );
    } finally {
      await response.close();
    }
  }
}
