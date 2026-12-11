import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:lieferpanel/delivery/domain/delivery.dart';
import 'package:lieferpanel/delivery/domain/planner.dart';

typedef Fix = ({Point point, DateTime at, double accuracy});

Future<Stream<Position>> gpsStream() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw StateError('Bitte aktiviere den Standortdienst.');
  }

  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.deniedForever) {
    throw StateError(
      'Standortzugriff wurde gesperrt. Öffne die App-Einstellungen.',
    );
  }
  if (permission != LocationPermission.always &&
      permission != LocationPermission.whileInUse) {
    throw StateError('Für GPS ist Standortzugriff erforderlich.');
  }

  return Geolocator.getPositionStream(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 3,
    ),
  );
}

class FixUploader {
  FixUploader({required this.send, required this.onFailure});

  final Future<void> Function(Fix fix) send;
  final void Function() onFailure;
  Fix? _sent;
  Fix? _pending;
  var _active = false;

  Future<void> accept(Fix fix) async {
    _pending = fix;
    if (_active) return;

    _active = true;
    try {
      while (_pending != null) {
        final next = _pending!;
        _pending = null;
        final sent = _sent;
        if (sent != null &&
            (next.at.difference(sent.at) < const Duration(seconds: 5) ||
                distanceMeters(next.point, sent.point) < 10)) {
          continue;
        }
        try {
          await send(next);
          _sent = next;
        } catch (_) {
          onFailure();
        }
      }
    } finally {
      _active = false;
    }
  }

  void clearPending() => _pending = null;
}
