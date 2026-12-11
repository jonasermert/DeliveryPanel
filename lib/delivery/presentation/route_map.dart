import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:lieferpanel/delivery/application/delivery_controller.dart';
import 'package:lieferpanel/delivery/data/tracking.dart';
import 'package:lieferpanel/delivery/domain/delivery.dart';
import 'package:lieferpanel/delivery/presentation/panel_theme.dart';
import 'package:url_launcher/url_launcher.dart';

LatLng _latLng(Point point) => LatLng(point.lat, point.lon);

class RouteMap extends StatefulWidget {
  const RouteMap({super.key, required this.delivery});
  final DeliveryController delivery;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

class _RouteMapState extends State<RouteMap> {
  final _map = MapController();
  bool _mapReady = false;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final delivery = widget.delivery;
    final target = delivery.active;
    final cache = delivery.leg;
    final road = cache?.leg.source == RouteSource.road;
    final stale = delivery.routeStatus == RouteStatus.cached;
    final color = road ? panelAccent : panelMuted;

    return Stack(
      fit: StackFit.expand,
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: _latLng(const Point(50.9760, 11.0292)),
            initialZoom: 14.5,
            minZoom: 3,
            maxZoom: 19,
            onMapReady: () => _mapReady = true,
            backgroundColor: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest,
          ),
          children: [
            TileLayer(
              urlTemplate: const String.fromEnvironment(
                'TILE_URL',
                defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              ),
              userAgentPackageName: 'dev.ermert.lieferpanel',
              maxNativeZoom: 19,
            ),
            if (cache != null)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: cache.leg.points.map(_latLng).toList(),
                    strokeWidth: road ? 5 : 4,
                    borderStrokeWidth: road ? 2 : 0,
                    borderColor: Colors.white,
                    color: color,
                    pattern: road && !stale
                        ? const StrokePattern.solid()
                        : const StrokePattern.dotted(),
                  ),
                ],
              ),
            if (cache == null &&
                target != null &&
                delivery.routeStatus == RouteStatus.unavailable)
              ValueListenableBuilder<Fix?>(
                valueListenable: delivery.location,
                builder: (context, fix, child) => PolylineLayer(
                  polylines: [
                    Polyline(
                      points: [
                        _latLng(fix?.point ?? depot),
                        _latLng(target.point),
                      ],
                      strokeWidth: 4,
                      color: color,
                      pattern: const StrokePattern.dotted(),
                    ),
                  ],
                ),
              ),
            MarkerLayer(
              markers: [
                for (final (index, id) in delivery.tour.order.indexed)
                  Marker(
                    point: _latLng(stopById(id).point),
                    width: 34,
                    height: 34,
                    child: Tooltip(
                      message: stopById(id).name,
                      child: _MapPin(
                        color: id == target?.id ? panelAccent : panelInk,
                        child: delivery.completed.contains(id)
                            ? const Icon(
                                Icons.check,
                                color: Colors.white,
                                size: 15,
                              )
                            : Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
            ValueListenableBuilder<Fix?>(
              valueListenable: delivery.location,
              builder: (context, fix, child) => MarkerLayer(
                markers: [
                  Marker(
                    point: _latLng(fix?.point ?? depot),
                    width: 38,
                    height: 38,
                    child: Tooltip(
                      message: fix == null ? 'Startpunkt' : 'Fahrerposition',
                      child: const _MapPin(
                        color: panelAccent,
                        child: Icon(
                          Icons.delivery_dining,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SimpleAttributionLayer.singleLink(
              text: const String.fromEnvironment(
                'TILE_ATTRIBUTION',
                defaultValue: '© OpenStreetMap contributors',
              ),
              onTap: () => launchUrl(
                Uri.parse(
                  const String.fromEnvironment(
                    'TILE_ATTRIBUTION_URL',
                    defaultValue: 'https://www.openstreetmap.org/copyright',
                  ),
                ),
              ),
            ),
          ],
        ),
        Positioned(
          top: 10,
          right: 10,
          child: Card(
            child: IconButton(
              tooltip: 'Fahrer auf der Karte zentrieren',
              onPressed: () {
                if (_mapReady) {
                  _map.move(_latLng(delivery.position), _map.camera.zoom);
                }
              },
              icon: const Icon(Icons.my_location),
            ),
          ),
        ),
      ],
    );
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2),
    ),
    child: Center(child: child),
  );
}
