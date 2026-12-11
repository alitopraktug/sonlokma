import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/network/api_error.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../discover/domain/nearby_package.dart' show BusinessCategoryTr;
import '../../discover/presentation/widgets/package_image.dart';
import '../../suspended/presentation/suspended_actions.dart';
import '../data/package_detail_repository_impl.dart';
import '../domain/package_detail.dart';
import 'detail_parts.dart';
import 'package_info_section.dart';

class PackageDetailScreen extends ConsumerWidget {
  const PackageDetailScreen({super.key, required this.packageId});
  final String packageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(packageDetailProvider(packageId));
    final p = async.valueOrNull;
    return Scaffold(
      appBar: p == null ? AppBar(title: const Text('Paket detayı')) : null,
      body: p != null
          ? RefreshIndicator(
              onRefresh: () => ref.refresh(packageDetailProvider(packageId).future),
              child: _Body(p),
            )
          : async.hasError
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(async.error is ApiError
                        ? (async.error! as ApiError).userMessage
                        : 'Paket yüklenemedi.'),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(packageDetailProvider(packageId)),
                      child: const Text('Tekrar dene'),
                    ),
                  ]),
                )
              : const Center(child: CircularProgressIndicator()),
      bottomNavigationBar: p == null ? null : _BuyBar(p),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body(this.p);
  final PackageDetail p;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final saving = p.originalPrice - p.price;
    return CustomScrollView(slivers: [
      SliverAppBar(
        expandedHeight: 300,
        pinned: true,
        stretch: true,
        backgroundColor: palette.cream,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        leading: Navigator.of(context).canPop()
            ? HeroCircleButton(
                icon: Icons.arrow_back, tooltip: 'Geri', onPressed: () => Navigator.of(context).maybePop())
            : null,
        title: Text('Paket detayı', style: TextStyle(color: palette.olive.withValues(alpha: 0))),
        flexibleSpace: FlexibleSpaceBar(
          background: Stack(fit: StackFit.expand, children: [
            PackageImage(url: p.imageUrl, category: p.business.category),
            Positioned(
              right: 16,
              bottom: 36,
              child: DecoratedBox(
                decoration: BoxDecoration(color: palette.brick, borderRadius: BorderRadius.circular(999)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text('%${p.discountPercent} indirim',
                      style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontWeight: FontWeight.w800,
                          color: palette.receipt)),
                ),
              ),
            ),
            // Görsel gerçek paket değilse (temsili fotoğraf ya da illüstrasyon) kullanıcı yanıltılmasın.
            if (p.photoIsRepresentative || p.imageUrl == null)
              Positioned(
                left: 16,
                bottom: 36,
                child: DecoratedBox(
                  key: const Key('photo_representative'),
                  decoration: BoxDecoration(
                      color: palette.receipt.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(999)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: Text('Temsili görsel', style: t.textTheme.labelMedium),
                  ),
                ),
              ),
          ]),
        ),
      ),
      SliverToBoxAdapter(
        // Görselin üstüne binen krem yaprak.
        child: Transform.translate(
          offset: const Offset(0, -20),
          child: Container(
            decoration: BoxDecoration(
              color: palette.cream,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${p.business.name} · ${p.business.category.label}',
                  style: t.textTheme.labelLarge?.copyWith(color: palette.oliveMuted)),
              const SizedBox(height: 4),
              Text(p.title, style: t.textTheme.headlineMedium?.copyWith(height: 1.1)),
              const SizedBox(height: 16),
              FactRow([
                FactTile(
                    icon: Icons.schedule,
                    label: 'Teslim',
                    value: Fmt.timeRange(p.pickupStart, p.pickupEnd)),
                FactTile(
                  icon: Icons.inventory_2_outlined,
                  label: 'Kalan',
                  value: p.availableQuantity > 0 ? '${p.availableQuantity} / ${p.totalQuantity}' : 'Tükendi',
                  alert: p.availableQuantity <= 2,
                ),
                if (saving > 0)
                  FactTile(icon: Icons.savings_outlined, label: 'Kazancın', value: Fmt.kurus(saving)),
              ]),
              const SizedBox(height: 20),
              PackageInfoSection(p, suspendedActions: SuspendedActions(p)),
              const SizedBox(height: 20),
              Text('Nereden alırım?', style: t.textTheme.titleMedium),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.place_outlined, size: 20, color: palette.brick),
                const SizedBox(width: 8),
                Expanded(child: Text(p.business.address, style: t.textTheme.bodyLarge)),
              ]),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(height: 170, child: _Map(p)),
              ),
            ]),
          ),
        ),
      ),
    ]);
  }
}

class _Map extends StatelessWidget {
  const _Map(this.p);
  final PackageDetail p;

  @override
  Widget build(BuildContext context) {
    final loc = LatLng(p.business.location.lat, p.business.location.lng);
    // liteMode: statik görüntü, kaydırma yok, liste içinde ucuz.
    return GoogleMap(
      liteModeEnabled: true,
      initialCameraPosition: CameraPosition(target: loc, zoom: 15),
      markers: {Marker(markerId: const MarkerId('b'), position: loc)},
      zoomControlsEnabled: false,
      mapToolbarEnabled: true, // Android: "yol tarifi" düğmesi
    );
  }
}

class _BuyBar extends StatelessWidget {
  const _BuyBar(this.p);
  final PackageDetail p;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final canBuy = p.canBuy(DateTime.now());
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.receipt,
        border: Border(top: BorderSide(color: palette.kraft.withValues(alpha: 0.7))),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
          child: Row(children: [
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(Fmt.kurus(p.price),
                  style: TextStyle(
                      fontFamily: AppFonts.display,
                      fontWeight: FontWeight.w800,
                      fontSize: 22,
                      color: palette.brick)),
              Text(Fmt.kurus(p.originalPrice),
                  style: t.textTheme.bodySmall?.copyWith(
                      color: palette.oliveMuted, decoration: TextDecoration.lineThrough)),
            ]),
            const SizedBox(width: 16),
            Expanded(
              child: FilledButton(
                key: const Key('buy_button'),
                onPressed: canBuy ? () => context.push(Routes.checkout(p.id)) : null,
                child: Text(canBuy ? 'Ayır ve öde' : 'Şu an satın alınamaz'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
