import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:lieferpanel/delivery/domain/delivery.dart';
import 'package:lieferpanel/delivery/domain/planner.dart';

class DeliveryApiException implements Exception {
  const DeliveryApiException(this.status, this.message);
  final int status;
  final String message;
}

class DeliveryApi {
  DeliveryApi({required this.baseUri, required this.client});

  final Uri? baseUri;
  final http.Client client;

  bool get local => baseUri == null;

  Future<Map<String, dynamic>> _request(
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final uri = baseUri!.resolve(path);
    final request = body == null
        ? client.get(uri)
        : client.post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          );
    final response = await request.timeout(const Duration(seconds: 9));
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw DeliveryApiException(
        response.statusCode,
        json['error'] as String? ?? 'Backend-Anfrage fehlgeschlagen',
      );
    }
    return json;
  }

  Future<Tour> fetchTour() async => Tour.fromJson(await _request('/tour'));

  Future<Tour> plan(Tour tour, Point position, String? lockedFirst) async {
    if (!local) {
      return Tour.fromJson(
        await _request('/tour/plan', {
          'expectedRevision': tour.revision,
          'position': position.toJson(),
          'lockedFirst': lockedFirst,
        }),
      );
    }
    final open = tour.remaining.map(stopById).toList();
    final order = planStops(
      open: open,
      completed: tour.completed,
      durations: simulationDurations([
        position,
        ...open.map((stop) => stop.point),
      ]),
      lockedFirst: lockedFirst,
    );
    return Tour(tour.revision + 1, [
      ...tour.order.where(tour.completed.contains),
      ...order,
    ], tour.completed);
  }

  Future<Leg> leg(Point position, Stop stop) async {
    if (local) return simulationLeg(position, stop.point);
    return Leg.fromJson(
      await _request('/tour/leg', {
        'position': position.toJson(),
        'stopId': stop.id,
      }),
    );
  }

  Future<Tour> send(StopEvent event, Tour current) async {
    if (local) {
      return Tour(current.revision + 1, current.order, {
        ...current.completed,
        event.stopId,
      });
    }
    return Tour.fromJson(await _request('/tour/events', event.toJson()));
  }

  Future<bool> heartbeat(bool active) async {
    if (local) return active;
    return (await _request('/presence/heartbeat', {'active': active}))['online']
        as bool;
  }

  Future<void> position(Point point, DateTime at) async {
    if (local) return;
    await _request('/presence/position', {
      'position': point.toJson(),
      'recordedAt': at.toUtc().toIso8601String(),
    });
  }
}
