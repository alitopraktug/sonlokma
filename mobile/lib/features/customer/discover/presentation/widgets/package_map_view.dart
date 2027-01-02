import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_marker_cluster/flutter_map_marker_cluster.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/config/env.dart';
import '../../../../../core/network/request_metrics.dart';
import '../../../../../core/router/app_router.dart';
import '../../../../../core/utils/debouncer.dart';
import '../../../../../core/utils/formatters.dart';
import '../../domain/geo_point.dart';
import '../../domain/nearby_package.dart';
import '../providers/discover_filter_provider.dart';
import '../providers/location_provider.dart';
import '../providers/nearby_provider.dart';
import 'osm_tiles.dart';

/// Performans stratejisi (sunum konusu):
/// 1. Clustering → binlerce marker yerine ekranda onlarca küme çizilir (FPS).
/// 2. Debounce 400 ms → kamera her karede değil, kullanıcı durunca sorgulanır (istek sayısı).
/// 3. 150 m eşiği → küçük kaydırmalar hiç istek atmaz (QueryCenterNotifier).
/// 4. Marker listesi yalnızca veri değişince yeniden kurulur (_markersFor cache).
class PackageMapView extends ConsumerStatefulWidget {
  const PackageMapView({super.key});

  @override
  ConsumerState<PackageMapView> createState() => _PackageMapViewState();
}

class _PackageMapViewState extends ConsumerState<PackageMapView> {
  final _debouncer = Debouncer(const Duration(milliseconds: 400));
  final _controller = MapController();
  bool _ready = false;

  List<NearbyPackage>? _lastItems;
  List<Marker> _markers = const [];
  NearbyPackage? _selected;

  @override
  void dispose() {
    _debouncer.dispose();
    _controller.dispose();
    super.dispose();
  }

  List<Marker> _markersFor(List<NearbyPackage> items) {
    if (identical(items, _lastItems)) return _markers;
    _lastItems = items;
    // Seçili paket yeni listede güncellendiyse (fiyat/stok) kart da güncel örneği göstersin.
    final sel = _selected;
    if (sel != null) _selected = items.where((p) => p.id == sel.id).firstOrNull;
    return _markers = [
      for (final p in items)
        Marker(
          point: toLatLng(p.location),
          width: 40,
          height: 40,
          alignment: Alignment.topCenter,
          child: GestureDetector(
            key: ValueKey('pin-${p.id}'),
            onTap: () => setState(() => _selected = p),
            child: MapPin(color: categoryColor(p.category)),
          ),
        ),
    ];
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    if (hasGesture && _selected != null) setState(() => _selected = null);
    void update() {
      if (!mounted) return;
      ref
          .read(queryCenterProvider.notifier)
          .moveTo(GeoPoint(camera.center.latitude, camera.center.longitude));
    }

    Env.benchNoDebounce ? update() : _debouncer.run(update);
  }

  /// Kamerayı taşır; sorgu merkezi onPositionChanged → debounce yoluyla kendiliğinden güncellenir.
  void _moveCamera(GeoPoint p) {
    if (_ready) _controller.move(toLatLng(p), 14);
  }

  @override
  Widget build(BuildContext context) {
    final location = ref.watch(userLocationProvider);
    final nearby = ref.watch(nearbyProvider);

    // initialCenter yalnızca ilk açılışta okunur. İzin sonradan verilirse
    // (ayarlardan dönüş) kamerayı kullanıcının konumuna taşı.
    ref.listen(userLocationProvider, (prev, next) {
      final before = prev?.valueOrNull;
      final now = next.valueOrNull;
      if (before != null && before.isFallback && now != null && !now.isFallback) {
        _moveCamera(now.point);
      }
    });

    // Mahalle seçilince haritayı mahallenin merkezine götür.
    ref.listen(discoverFilterProvider.select((f) => f.neighborhood), (prev, next) {
      if (next != null && next != prev) _moveCamera(next.center);
    });

    return location.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const SizedBox.shrink(), // provider hata fırlatmaz, varsayılan merkeze düşer
      data: (loc) {
        final items = nearby.valueOrNull?.items ?? const <NearbyPackage>[];
        final markers = _markersFor(items);
        return Stack(
          children: [
            FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: toLatLng(loc.point),
                initialZoom: 14,
                onMapReady: () => _ready = true,
                onPositionChanged: _onPositionChanged,
                onTap: (_, __) => setState(() => _selected = null),
                interactionOptions:
                    const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              ),
              children: [
                osmTileLayer(),
                if (!loc.isFallback)
                  MarkerLayer(markers: [
                    Marker(point: toLatLng(loc.point), width: 18, height: 18, child: const _MyDot()),
                  ]),
                if (Env.benchNoCluster)
                  MarkerLayer(markers: markers)
                else
                  MarkerClusterLayerWidget(
                    options: MarkerClusterLayerOptions(
                      markers: markers,
                      maxClusterRadius: 60,
                      size: const Size(40, 40),
                      builder: (context, cluster) => _ClusterBadge(cluster.length),
                    ),
                  ),
                osmAttribution,
              ],
            ),
            Positioned(
              left: 12,
              bottom: 24,
              child: FloatingActionButton.small(
                heroTag: 'center',
                tooltip: loc.isFallback ? 'Merkeze dön' : 'Konumuma dön',
                onPressed: () => _moveCamera(loc.isFallback ? defaultCenter : loc.point),
                child: const Icon(Icons.my_location),
              ),
            ),
            if (Env.benchOverlay)
              Positioned(
                top: 8,
                right: 8,
                child: ValueListenableBuilder(
                  valueListenable: requestMetrics.counts,
                  builder: (_, m, __) => Chip(
                    label: Text('nearby: ${m['/packages/nearby'] ?? 0} · marker: ${items.length}'),
                    onDeleted: requestMetrics.reset,
                    deleteIcon: const Icon(Icons.restart_alt, size: 18),
                  ),
                ),
              ),
            if (nearby.isLoading)
              const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator()),
            if (_selected != null)
              Positioned(left: 16, right: 16, bottom: 80, child: _PackageCard(_selected!)),
            if (nearby.hasError && !nearby.isLoading)
              Positioned(
                bottom: 16,
                left: 16,
                right: 16,
                child: Material(
                  elevation: 2,
                  borderRadius: BorderRadius.circular(8),
                  child: ListTile(
                    leading: const Icon(Icons.cloud_off),
                    title: const Text('Paketler yüklenemedi'),
                    trailing: TextButton(
                      onPressed: () => ref.invalidate(nearbyProvider),
                      child: const Text('Tekrar dene'),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Google Maps'teki bilgi penceresinin yerine: iğneye dokununca açılan kart.
class _PackageCard extends StatelessWidget {
  const _PackageCard(this.p);
  final NearbyPackage p;

  @override
  Widget build(BuildContext context) => Material(
        key: const Key('map_package_card'),
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          title: Text('${p.businessName} · ${Fmt.kurus(p.price)}'),
          subtitle: Text('${p.title} · ${Fmt.timeRange(p.pickupStart, p.pickupEnd)}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push(Routes.packageDetail(p.id)),
        ),
      );
}

class _ClusterBadge extends StatelessWidget {
  const _ClusterBadge(this.count);
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primary,
        shape: BoxShape.circle,
        border: Border.all(color: scheme.onPrimary, width: 2),
      ),
      child: Center(
        child: Text('$count',
            style: TextStyle(color: scheme.onPrimary, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _MyDot extends StatelessWidget {
  const _MyDot();

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.blue.shade600,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)],
        ),
      );
}
