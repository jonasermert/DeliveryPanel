import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lieferpanel/delivery/domain/delivery.dart';

import '../bin/server.dart';

void main() {
  test(
    'plans with OSRM, checks revision and persists idempotent deliveries',
    () async {
      final scratch = await Directory.systemTemp.createTemp(
        'lieferpanel-server',
      );
      addTearDown(() => scratch.delete(recursive: true));
      final file = File('${scratch.path}/state.json');

      final mock = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => mock.close(force: true));
      final requests = <Uri>[];
      mock.listen((request) async {
        requests.add(request.uri);
        request.response.headers.contentType = ContentType.json;
        final cost = List.generate(
          5,
          (i) => List.generate(5, (j) => i == j ? 0 : 20),
        );
        request.response.write(
          jsonEncode({
            'code': 'Ok',
            if (request.uri.path.startsWith('/table')) 'durations': cost,
            if (request.uri.path.startsWith('/route'))
              'routes': [
                {
                  'distance': 800,
                  'duration': 240,
                  'geometry': {
                    'coordinates': [depot.geoJson, stops.first.point.geoJson],
                  },
                },
              ],
          }),
        );
        await request.response.close();
      });
      final osrm = Uri.parse('http://127.0.0.1:${mock.port}');
      final backend = DeliveryServer(file, osrm);
      addTearDown(backend.client.close);
      final listener = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => listener.close(force: true));
      listener.listen(backend.handle);

      Future<http.Response> post(String path, Map<String, dynamic> body) =>
          http.post(
            Uri.parse('http://127.0.0.1:${listener.port}$path'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          );

      final plan = {'position': depot.toJson(), 'expectedRevision': 0};
      final planned = await post('/tour/plan', plan);
      expect(planned.statusCode, 200);
      expect(
        requests.first.path,
        startsWith('/table/v1/driving/${depot.osrm}'),
      );
      expect((await post('/tour/plan', plan)).statusCode, 409);

      final route = await post('/tour/leg', {
        'position': depot.toJson(),
        'stopId': stops.first.id,
      });
      final leg = Leg.fromJson(jsonDecode(route.body) as Map<String, dynamic>);
      expect(leg.source, RouteSource.road);
      expect(leg.seconds, 240);
      expect(requests.last.queryParameters['geometries'], 'geojson');

      final now = DateTime.utc(2026, 12, 10);
      final pickup = StopEvent('abc', 'pickup-17', now).toJson();
      final dropoff = StopEvent('def', 'dropoff-17', now).toJson();
      expect((await post('/tour/events', dropoff)).statusCode, 409);
      final accepted = await post('/tour/events', pickup);
      final duplicate = await post('/tour/events', pickup);
      expect(accepted.statusCode, 200);
      expect(duplicate.body, accepted.body);
      expect((await post('/tour/events', dropoff)).statusCode, 200);

      final restored = DeliveryServer(file, osrm);
      addTearDown(restored.client.close);
      expect(restored.tour.completed, containsAll(['pickup-17', 'dropoff-17']));
      expect(restored.events.keys, containsAll(['abc', 'def']));
    },
  );
}
