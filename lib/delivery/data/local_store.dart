import 'dart:convert';

import 'package:lieferpanel/delivery/domain/delivery.dart';

import 'snapshot_web.dart' if (dart.library.io) 'snapshot_io.dart';

class CachedLeg {
  const CachedLeg(this.stopId, this.leg, this.savedAt);

  final String stopId;
  final Leg leg;
  final DateTime savedAt;

  factory CachedLeg.fromJson(Map<String, dynamic> json) => CachedLeg(
    json['stopId'] as String,
    Leg.fromJson(json['leg'] as Map<String, dynamic>),
    DateTime.parse(json['savedAt'] as String),
  );

  Map<String, dynamic> toJson() => {
    'stopId': stopId,
    'leg': leg.toJson(),
    'savedAt': savedAt.toUtc().toIso8601String(),
  };
}

class DeliverySnapshot {
  const DeliverySnapshot(this.tour, this.pending, this.cached);

  static const initial = DeliverySnapshot(Tour.initial, [], null);

  final Tour tour;
  final List<StopEvent> pending;
  final CachedLeg? cached;

  factory DeliverySnapshot.fromJson(Map<String, dynamic> json) =>
      DeliverySnapshot(
        Tour.fromJson(json['tour'] as Map<String, dynamic>),
        (json['pending'] as List)
            .map((event) => StopEvent.fromJson(event as Map<String, dynamic>))
            .toList(),
        json['cached'] == null
            ? null
            : CachedLeg.fromJson(json['cached'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
    'tour': tour.toJson(),
    'pending': pending.map((event) => event.toJson()).toList(),
    'cached': cached?.toJson(),
  };
}

class LocalStore {
  LocalStore(String environment) : key = 'lieferpanel.v1.$environment';

  final String key;

  Future<DeliverySnapshot> load() async {
    final value = await readSnapshot(key);
    return value == null
        ? DeliverySnapshot.initial
        : DeliverySnapshot.fromJson(jsonDecode(value) as Map<String, dynamic>);
  }

  Future<void> save(DeliverySnapshot snapshot) =>
      writeSnapshot(key, jsonEncode(snapshot.toJson()));
}
