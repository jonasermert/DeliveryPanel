import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lieferpanel/delivery/application/delivery_controller.dart';
import 'package:lieferpanel/delivery/data/tracking.dart';
import 'package:lieferpanel/delivery/domain/delivery.dart';
import 'package:lieferpanel/delivery/presentation/panel_theme.dart';
import 'package:lieferpanel/delivery/presentation/route_map.dart';

class DeliveryDashboard extends ConsumerWidget {
  const DeliveryDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final delivery = ref.watch(deliveryProvider);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 850;
            return ListView(
              padding: EdgeInsets.fromLTRB(
                wide ? 40 : 16,
                16,
                wide ? 40 : 16,
                32,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Header(wide: wide, delivery: delivery),
                        const SizedBox(height: 24),
                        if (!delivery.ready)
                          const LinearProgressIndicator()
                        else if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 2,
                                child: _MapCard(delivery: delivery),
                              ),
                              const SizedBox(width: 20),
                              Expanded(child: _SidePanel(delivery: delivery)),
                            ],
                          )
                        else ...[
                          _MapCard(delivery: delivery),
                          const SizedBox(height: 16),
                          _SidePanel(delivery: delivery),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.wide, required this.delivery});

  final bool wide;
  final DeliveryController delivery;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: panelInk,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Padding(
              padding: EdgeInsets.all(8),
              child: Icon(
                Icons.local_shipping_outlined,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'LieferPanel',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          Text(
            delivery.api.local ? 'Lokale Demo' : 'Backend-Modus',
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
      const SizedBox(height: 12),
      const Divider(),
      const SizedBox(height: 16),
      Semantics(
        header: true,
        child: Text(
          'Tour & Zustellung',
          style: TextStyle(
            fontSize: wide ? 66 : 42,
            height: .99,
            fontWeight: FontWeight.w900,
            letterSpacing: wide ? -4 : -2,
          ),
        ),
      ),
      const SizedBox(height: 18),
      SegmentedButton<TrackingMode>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(
            value: TrackingMode.simulation,
            label: Text('Simulation'),
          ),
          ButtonSegment(value: TrackingMode.gps, label: Text('Geräte-GPS')),
        ],
        selected: {delivery.mode},
        onSelectionChanged:
            !delivery.ready || delivery.onShift || delivery.trackingBusy
            ? null
            : (selection) => delivery.selectMode(selection.single),
      ),
    ],
  );
}

class _MapCard extends StatelessWidget {
  const _MapCard({required this.delivery});

  final DeliveryController delivery;

  @override
  Widget build(BuildContext context) {
    final stop = delivery.active;
    final cache = delivery.leg;
    final leg = cache?.leg;
    final km = leg == null
        ? null
        : (leg.meters / 1000).toStringAsFixed(1).replaceAll('.', ',');
    final time = cache == null
        ? ''
        : TimeOfDay.fromDateTime(cache.savedAt).format(context);
    final label = switch (delivery.routeStatus) {
      RouteStatus.idle => 'Alle Stopps sind abgeschlossen',
      RouteStatus.loading => 'Route wird geladen …',
      RouteStatus.current when leg?.source == RouteSource.road =>
        '$km km · ${(leg!.seconds / 60).ceil()} min Fahrzeit',
      RouteStatus.current => 'Simulation · $km km Luftlinie',
      RouteStatus.cached when leg?.source == RouteSource.road =>
        'Gespeicherte Straßenroute von $time · $km km',
      RouteStatus.cached => 'Gespeicherte Simulation von $time · Luftlinie',
      RouteStatus.unavailable => 'Straßenroute nicht verfügbar · Luftlinie',
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: panelLavender,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Aktiver Stopp',
                    style: TextStyle(
                      color: panelInk,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    stop?.name ?? 'Tour abgeschlossen',
                    style: const TextStyle(
                      color: panelInk,
                      fontSize: 33,
                      height: 1.05,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.5,
                    ),
                  ),
                  if (stop != null) ...[
                    const SizedBox(height: 8),
                    Text(stop.address, style: const TextStyle(color: panelInk)),
                  ],
                ],
              ),
            ),
          ),
          SizedBox(
            height: MediaQuery.sizeOf(context).width >= 850 ? 455 : 330,
            child: RouteMap(delivery: delivery),
          ),
          if (delivery.routeStatus == RouteStatus.loading)
            const LinearProgressIndicator(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(liveRegion: true, child: Text(label)),
                ),
                if (stop != null)
                  IconButton(
                    tooltip: 'Straßenroute neu laden',
                    onPressed:
                        delivery.offline ||
                            delivery.routeStatus == RouteStatus.loading
                        ? null
                        : delivery.loadRoute,
                    icon: const Icon(Icons.refresh),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({required this.delivery});

  final DeliveryController delivery;

  @override
  Widget build(BuildContext context) {
    final stop = delivery.active;
    final pending = delivery.pending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          title: 'Stopps',
          children: [
            Text(
              '${delivery.completed.length} von ${delivery.tour.order.length} abgeschlossen',
            ),
            const SizedBox(height: 8),
            for (final (index, id) in delivery.tour.order.indexed)
              _StopRow(
                stop: stopById(id),
                number: index + 1,
                active: id == stop?.id,
                done: delivery.completed.contains(id),
                queued: pending.any((event) => event.stopId == id),
              ),
            const SizedBox(height: 12),
            if (stop != null) ...[
              FilledButton.icon(
                onPressed: delivery.busy ? null : delivery.completeStop,
                icon: const Icon(Icons.check),
                label: Text(
                  stop.kind == StopKind.pickup
                      ? 'Abholung bestätigen'
                      : 'Zustellung bestätigen',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: delivery.offline || delivery.busy
                    ? null
                    : delivery.optimize,
                icon: const Icon(Icons.alt_route),
                label: const Text('Tour optimieren'),
              ),
            ],
            if (delivery.busy) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (delivery.notice case final notice?) ...[
              const SizedBox(height: 12),
              Semantics(liveRegion: true, child: Text(notice)),
            ],
          ],
        ),
        const SizedBox(height: 16),
        _Section(
          title: 'Schicht & Verbindung',
          children: [
            Text(
              delivery.onShift
                  ? (delivery.presenceConfirmed && !delivery.offline
                        ? 'Schicht aktiv · Online'
                        : 'Schicht aktiv · Verbindung unbestätigt')
                  : 'Schicht beendet',
            ),
            if (delivery.onShift && delivery.mode == TrackingMode.gps) ...[
              const SizedBox(height: 4),
              ValueListenableBuilder<Fix?>(
                valueListenable: delivery.location,
                builder: (context, fix, child) => Text(
                  fix == null
                      ? 'Warte auf einen genauen GPS-Fix …'
                      : 'GPS-Genauigkeit ±${fix.accuracy.round()} m',
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: delivery.trackingBusy ? null : delivery.toggleShift,
              icon: Icon(delivery.onShift ? Icons.pause : Icons.play_arrow),
              label: Text(
                delivery.onShift ? 'Schicht beenden' : 'Schicht starten',
              ),
            ),
            if (delivery.mode == TrackingMode.simulation) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: delivery.onShift && stop != null
                    ? delivery.simulateStep
                    : null,
                icon: const Icon(Icons.near_me_outlined),
                label: const Text('95 m Fahrt simulieren'),
              ),
            ],
            if (delivery.trackingNotice case final notice?) ...[
              const SizedBox(height: 8),
              Text(notice),
              if (!kIsWeb &&
                  (defaultTargetPlatform == TargetPlatform.android ||
                      defaultTargetPlatform == TargetPlatform.iOS))
                TextButton(
                  onPressed: () => Geolocator.openAppSettings(),
                  child: const Text('App-Einstellungen öffnen'),
                ),
            ],
            const SizedBox(height: 12),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: delivery.offline,
              onChanged: delivery.setOffline,
              title: const Text('Funkloch simulieren'),
              subtitle: const Text('Pausiert Anfragen an das Liefer-Backend'),
            ),
            Text(
              pending.isEmpty
                  ? 'Keine offenen Zustellmeldungen'
                  : '${pending.length} Meldung(en) warten auf Synchronisierung',
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: delivery.offline || delivery.busy
                  ? null
                  : delivery.synchronize,
              icon: const Icon(Icons.sync),
              label: const Text('Jetzt synchronisieren'),
            ),
            if (delivery.api.local && stop == null)
              TextButton(
                onPressed:
                    delivery.onShift || delivery.busy || delivery.trackingBusy
                    ? null
                    : delivery.resetSimulation,
                child: const Text('Demo-Tour neu starten'),
              ),
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );
}

class _StopRow extends StatelessWidget {
  const _StopRow({
    required this.stop,
    required this.number,
    required this.active,
    required this.done,
    required this.queued,
  });

  final Stop stop;
  final int number;
  final bool active;
  final bool done;
  final bool queued;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final kind = stop.kind == StopKind.pickup ? 'Abholung' : 'Zustellung';
    final state = queued
        ? ' · wartet auf Sync'
        : done
        ? ' · erledigt'
        : active
        ? ' · aktiv'
        : '';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: active
            ? colors.primaryContainer
            : colors.surfaceContainerHigh,
        foregroundColor: active ? colors.onPrimaryContainer : colors.onSurface,
        child: done ? const Icon(Icons.check, size: 18) : Text('$number'),
      ),
      title: Text(stop.name),
      subtitle: Text('$kind$state'),
    );
  }
}
