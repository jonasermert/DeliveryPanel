import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:lieferpanel/delivery/data/delivery_api.dart';
import 'package:lieferpanel/delivery/data/local_store.dart';
import 'package:lieferpanel/delivery/data/tracking.dart';
import 'package:lieferpanel/delivery/domain/delivery.dart';
import 'package:lieferpanel/delivery/domain/planner.dart';

final deliveryProvider = ChangeNotifierProvider<DeliveryController>((ref) {
  const url = String.fromEnvironment('DELIVERY_API');
  return DeliveryController(
    DeliveryApi(
      baseUri: url.isEmpty ? null : Uri.parse(url),
      client: http.Client(),
    ),
    LocalStore(url.isEmpty ? 'standalone' : url),
  );
});

enum TrackingMode { simulation, gps }

enum RouteStatus { idle, loading, current, cached, unavailable }

class DeliveryController extends ChangeNotifier {
  DeliveryController(this.api, this.store) {
    unawaited(_restore());
  }

  final DeliveryApi api;
  final LocalStore store;
  final location = ValueNotifier<Fix?>(null);
  DeliverySnapshot _snapshot = DeliverySnapshot.initial;
  Future<void> _writes = Future.value();

  bool ready = false;
  bool busy = false;
  bool offline = false;
  bool onShift = false;
  bool trackingBusy = false;
  TrackingMode mode = TrackingMode.simulation;
  RouteStatus routeStatus = RouteStatus.idle;
  DateTime? lastHeartbeat;
  String? notice;
  String? trackingNotice;
  bool _disposed = false;
  bool _heartbeatBusy = false;
  bool _heartbeatAgain = false;
  bool _endingShift = false;
  bool _routeBusy = false;
  int _routeVersion = 0;
  DateTime? _lastRouteRequest;
  Timer? _timer;
  StreamSubscription<Position>? _gps;
  int _offRouteFixes = 0;
  FixUploader? _uploader;

  Tour get tour => _snapshot.tour;
  List<StopEvent> get pending => _snapshot.pending;
  CachedLeg? get leg =>
      _snapshot.cached?.stopId == active?.id ? _snapshot.cached : null;
  Set<String> get completed => {
    ...tour.completed,
    ...pending.map((event) => event.stopId),
  };
  Point get position => location.value?.point ?? depot;
  Stop? get active => tour.order
      .where((id) => !completed.contains(id))
      .map(stopById)
      .firstOrNull;
  bool get presenceConfirmed =>
      lastHeartbeat != null &&
      DateTime.now().difference(lastHeartbeat!) < const Duration(seconds: 150);

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _restore() async {
    try {
      _snapshot = await store.load();
    } catch (_) {
      notice = 'Lokale Tour konnte nicht gelesen werden.';
    }
    if (_disposed) return;
    ready = true;
    _changed();
    if (!api.local || pending.isNotEmpty) await synchronize();
    if (_disposed) return;
    unawaited(loadRoute());
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!offline && pending.isNotEmpty) unawaited(synchronize());
      if ((onShift || _endingShift) &&
          !offline &&
          (lastHeartbeat == null ||
              DateTime.now().difference(lastHeartbeat!) >=
                  const Duration(seconds: 60))) {
        unawaited(_heartbeat());
      }
      _changed();
    });
  }

  Future<void> _write(DeliverySnapshot Function() update) {
    final write = _writes.then((_) async {
      if (_disposed) return;
      final next = update();
      await store.save(next);
      _snapshot = next;
    });
    _writes = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return write;
  }

  Future<void> _action(Future<void> Function() work) async {
    if (busy || !ready || _disposed) return;
    busy = true;
    notice = null;
    _changed();
    try {
      await work();
    } on DeliveryApiException catch (error) {
      notice = error.message;
    } catch (_) {
      notice =
          'Aktion konnte nicht abgeschlossen werden. Bitte erneut versuchen.';
    } finally {
      busy = false;
      _changed();
    }
  }

  Future<void> _flush() async {
    while (pending.isNotEmpty && !offline && !_disposed) {
      final event = pending.first;
      final updated = await api.send(event, tour);
      await _write(
        () => DeliverySnapshot(
          updated,
          pending.where((item) => item.id != event.id).toList(),
          _snapshot.cached,
        ),
      );
    }
  }

  Future<void> synchronize() => _action(() async {
    if (offline) return;
    final before = active?.id;
    try {
      await _flush();
      if (!api.local && !offline) {
        final remote = await api.fetchTour();
        await _write(() => DeliverySnapshot(remote, pending, _snapshot.cached));
      }
    } finally {
      if (before != active?.id) unawaited(loadRoute());
    }
  });

  Future<void> completeStop() => _action(() async {
    final stop = active;
    if (stop == null) return;
    final now = DateTime.now().toUtc();
    final random = math.Random.secure().nextInt(1 << 30);
    final event = StopEvent(
      '${now.microsecondsSinceEpoch}-$random',
      stop.id,
      now,
    );
    await _write(() => DeliverySnapshot(tour, [...pending, event], null));
    _changed();
    unawaited(loadRoute());
    if (!offline) await _flush();
  });

  Future<void> optimize() => _action(() async {
    if (offline || active == null) return;
    await _flush();
    try {
      final next = await api.plan(tour, position, onShift ? active?.id : null);
      await _write(() => DeliverySnapshot(next, pending, _snapshot.cached));
    } on DeliveryApiException catch (error) {
      if (error.status != 409 || api.local) rethrow;
      final remote = await api.fetchTour();
      await _write(() => DeliverySnapshot(remote, pending, _snapshot.cached));
      notice =
          'Neuere Tour geladen. Du kannst die Planung jetzt erneut starten.';
    }
    unawaited(loadRoute());
  });

  Future<void> resetSimulation() => _action(() async {
    if (!api.local || onShift || trackingBusy) return;
    _routeVersion++;
    await _write(() => DeliverySnapshot.initial);
    if (_disposed) return;
    location.value = null;
    unawaited(loadRoute());
  });

  void setOffline(bool value) {
    offline = value;
    if (value) {
      lastHeartbeat = null;
      _uploader?.clearPending();
    }
    unawaited(loadRoute());
    if (!value) {
      unawaited(synchronize());
      unawaited(_heartbeat());
    }
    _changed();
  }

  Future<void> loadRoute() async {
    if (_disposed) return;
    final version = ++_routeVersion;
    final target = active;
    _routeBusy = false;
    _offRouteFixes = 0;
    if (target == null || offline) {
      routeStatus = target == null
          ? RouteStatus.idle
          : (leg == null ? RouteStatus.unavailable : RouteStatus.cached);
      _changed();
      return;
    }
    routeStatus = RouteStatus.loading;
    _routeBusy = true;
    _lastRouteRequest = DateTime.now();
    _changed();
    try {
      final result = await api.leg(position, target);
      if (_disposed || version != _routeVersion || active?.id != target.id) {
        return;
      }
      await _write(() {
        if (version != _routeVersion || active?.id != target.id) {
          return _snapshot;
        }
        return DeliverySnapshot(
          tour,
          pending,
          CachedLeg(target.id, result, DateTime.now()),
        );
      });
      if (version == _routeVersion) routeStatus = RouteStatus.current;
    } catch (_) {
      if (version == _routeVersion) {
        routeStatus = leg == null
            ? RouteStatus.unavailable
            : RouteStatus.cached;
      }
    } finally {
      if (version == _routeVersion) {
        _routeBusy = false;
        _changed();
      }
    }
  }

  void selectMode(TrackingMode value) {
    if (onShift || trackingBusy || value == mode) return;
    mode = value;
    trackingNotice = null;
    location.value = null;
    _changed();
    unawaited(loadRoute());
  }

  Future<void> toggleShift() async {
    if (_disposed || trackingBusy) return;
    trackingBusy = true;
    trackingNotice = null;
    _changed();
    try {
      if (onShift) {
        onShift = false;
        _endingShift = true;
        lastHeartbeat = null;
        _uploader?.clearPending();
        await _gps?.cancel();
        _gps = null;
      } else {
        final stream = mode == TrackingMode.gps ? await gpsStream() : null;
        if (_disposed) return;
        if (stream != null) location.value = null;
        _endingShift = false;
        onShift = true;
        _uploader = FixUploader(
          send: (fix) async {
            if (offline || !onShift) throw StateError('Upload pausiert');
            await api.position(fix.point, fix.at);
          },
          onFailure: () {
            if (!offline && onShift) {
              trackingNotice = 'Standort konnte nicht übertragen werden.';
              _changed();
            }
          },
        );
        _gps = stream?.listen(
          (position) {
            if (!onShift || position.accuracy > 30) return;
            _acceptFix((
              point: Point(position.latitude, position.longitude),
              at: position.timestamp,
              accuracy: position.accuracy,
            ));
          },
          onError: (Object _) {
            trackingNotice =
                'GPS-Signal fehlt. Prüfe Standortdienst und Berechtigung.';
            _changed();
          },
        );
        if (mode == TrackingMode.simulation) {
          _acceptFix((point: position, at: DateTime.now(), accuracy: 0));
        }
      }
      unawaited(_heartbeat());
    } on StateError catch (error) {
      trackingNotice = error.message;
    } catch (_) {
      trackingNotice = 'Standortdienst konnte nicht gestartet werden.';
    } finally {
      trackingBusy = false;
      _changed();
    }
  }

  Future<void> _heartbeat() async {
    if (_disposed || offline || (!onShift && !_endingShift)) return;
    if (_heartbeatBusy) {
      _heartbeatAgain = true;
      return;
    }
    final active = onShift;
    _heartbeatBusy = true;
    try {
      final online = await api.heartbeat(active);
      if (!_disposed && !offline && onShift == active) {
        lastHeartbeat = online ? DateTime.now() : null;
        if (!active) _endingShift = false;
      }
    } catch (_) {
      // The last acknowledged heartbeat still determines freshness.
    } finally {
      _heartbeatBusy = false;
      if (_heartbeatAgain) {
        _heartbeatAgain = false;
        unawaited(_heartbeat());
      }
      _changed();
    }
  }

  void simulateStep() {
    final target = active;
    if (!onShift || mode != TrackingMode.simulation || target == null) return;
    final from = position;
    final to = target.point;
    final remaining = distanceMeters(from, to);
    final fraction = remaining <= 95 ? 1.0 : 95 / remaining;
    _acceptFix((
      point: Point(
        from.lat + (to.lat - from.lat) * fraction,
        from.lon + (to.lon - from.lon) * fraction,
      ),
      at: DateTime.now(),
      accuracy: 0,
    ));
  }

  void _acceptFix(Fix fix) {
    if (_disposed) return;
    final previous = location.value;
    if (previous != null && fix.at.isBefore(previous.at)) return;
    location.value = fix;
    if ((offline, _uploader) case (false, final uploader?)) {
      unawaited(uploader.accept(fix));
    }
    if (mode != TrackingMode.gps || offline || active == null) {
      return;
    }
    if (previous == null) {
      unawaited(loadRoute());
      return;
    }
    if (_routeBusy) return;
    final cached = leg;
    final lastRequest = _lastRouteRequest;
    if (cached != null && cached.leg.source == RouteSource.road) {
      final offset = _distanceToRoute(fix.point, cached.leg.points);
      _offRouteFixes = offset > 45 ? _offRouteFixes + 1 : 0;
      if (_offRouteFixes < 3) return;
    }
    if (lastRequest == null ||
        DateTime.now().difference(lastRequest) >= const Duration(seconds: 25)) {
      unawaited(loadRoute());
    }
  }

  double _distanceToRoute(Point point, List<Point> line) {
    final scale = 111195 * math.cos(point.lat * math.pi / 180);
    var best = double.infinity;
    for (var index = 1; index < line.length; index++) {
      final a = line[index - 1];
      final b = line[index];
      final ax = (a.lon - point.lon) * scale;
      final ay = (a.lat - point.lat) * 111195;
      final dx = (b.lon - a.lon) * scale;
      final dy = (b.lat - a.lat) * 111195;
      final lengthSquared = dx * dx + dy * dy;
      final t = lengthSquared == 0
          ? 0.0
          : (-(ax * dx + ay * dy) / lengthSquared).clamp(0, 1);
      final x = ax + t * dx;
      final y = ay + t * dy;
      best = math.min(best, math.sqrt(x * x + y * y));
    }
    return best;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_gps?.cancel());
    _uploader?.clearPending();
    api.client.close();
    location.dispose();
    super.dispose();
  }
}
