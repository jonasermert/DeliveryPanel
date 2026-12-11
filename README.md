# LieferPanel

LieferPanel is a Flutter practice app for a single courier's delivery tour in Erfurt. It reuses the Material 3 theme and responsive dashboard patterns from [ThermoPanel-ESP32](https://github.com/jonasermert/ThermoPanel-ESP32), with Riverpod, flutter_map, foreground GPS, a Dart HTTP backend, and optional self-hosted OSRM.

**Start here for IntelliJ, emulator GPS, OSRM and offline exercises.** See [Praxisanleitung](docs/PRAXIS.md).

## Quick start

Use Flutter 3.50 or newer. The archive includes Android, iOS, macOS and Web runners. The default simulation starts with four stops and needs no backend. The public OpenStreetMap tiles need internet access on first view.

```sh
flutter pub get
flutter run -d chrome
```

For the local REST backend, run these commands in two terminals from the project root.

```sh
dart run bin/server.dart
```

```sh
flutter run -d chrome --dart-define=DELIVERY_API=http://127.0.0.1:8080
```

The backend uses an approximate distance matrix and a dotted line in simulation. Set `OSRM_URL` on the **server** to switch to street travel times from `/table` and route geometry from `/route`. See the practice guide for the Docker workflow. Use HTTPS for a deployed backend. Local cleartext HTTP on Android is enabled for debug and profile builds.

## Features

- Responsive map with rider and numbered stops, manual recentering, visible tile attribution and separate marker updates.
- Tour optimization for up to nine open stops with a fixed start, optional locked active stop, and pickup-before-delivery dependencies. No return to depot.
- GPS mode and a manual simulation step. Foreground tracking filters inaccurate fixes and independently reports position and presence.
- A cached leg for the same stop or a labeled air-line fallback, with completion controls available when routing fails.
- Local delivery outbox with stable event IDs, automatic retry while the app runs, manual synchronization, and idempotent backend acknowledgements.
- Theme follows device light and dark settings.

## Project layout

| Path | Contents |
| --- | --- |
| `lib/delivery/domain/` | Stops, tour, coordinates, planner |
| `lib/delivery/data/` | REST client, native and web persistence, GPS and upload filtering |
| `lib/delivery/application/` | Riverpod controller, shift, map state and synchronization |
| `lib/delivery/presentation/` | ThermoPanel theme, dashboard and map layers |
| `bin/server.dart` | Local REST API, OSRM adapter and persisted demo state |
| `test/` | Planner, controller, dashboard and backend tests |

Verify with `dart format --output=none --set-exit-if-changed lib bin test`, `flutter analyze`, `flutter test`, and `flutter build web`.

This archive is a single-courier lab. The backend binds to loopback by default and has no authentication. Run it on a trusted development machine. App sources are supplied in the archive. Flutter, dependencies and map data retain their respective licenses.
