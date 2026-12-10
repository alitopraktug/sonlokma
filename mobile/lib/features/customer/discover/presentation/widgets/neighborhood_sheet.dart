import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/network/api_error.dart';
import '../../data/discover_repository_impl.dart';
import '../../domain/neighborhood.dart';
import '../providers/discover_filter_provider.dart';

/// Mahalle arama. Yazdıkça (300 ms bekleyip) `GET /neighborhoods?q=` çağrılır;
/// seçilen mahalle filtreye yazılır ve keşif `neighborhoodId` ile yapılır.
class NeighborhoodSheet extends ConsumerStatefulWidget {
  const NeighborhoodSheet({super.key, this.debounce = const Duration(milliseconds: 300)});

  final Duration debounce;

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const NeighborhoodSheet(),
      );

  @override
  ConsumerState<NeighborhoodSheet> createState() => _NeighborhoodSheetState();
}

class _NeighborhoodSheetState extends ConsumerState<NeighborhoodSheet> {
  Timer? _timer;
  int _request = 0;
  bool _loading = false;
  String? _error;
  List<Neighborhood> _results = const [];

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onChanged(String q) {
    _timer?.cancel();
    _timer = Timer(widget.debounce, () => _search(q));
  }

  Future<void> _search(String q) async {
    final id = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await ref.read(discoverRepositoryProvider).neighborhoods(q.trim());
      if (!mounted || id != _request) return; // daha yeni bir arama başladı
      setState(() => _results = r);
    } on ApiError catch (e) {
      if (mounted && id == _request) setState(() => _error = e.userMessage);
    } finally {
      if (mounted && id == _request) setState(() => _loading = false);
    }
  }

  void _select(Neighborhood? n) {
    ref.read(discoverFilterProvider.notifier).setNeighborhood(n);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final selected = ref.watch(discoverFilterProvider.select((f) => f.neighborhood));
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Mahalle seç', style: t.textTheme.titleLarge),
              const SizedBox(height: 12),
              TextField(
                key: const Key('neighborhood_search'),
                autofocus: true,
                onChanged: _onChanged,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Mahalle adı yaz (ör. Caferağa)',
                ),
              ),
              ListTile(
                key: const Key('neighborhood_use_location'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.my_location),
                title: const Text('Konumumu kullan'),
                selected: selected == null,
                onTap: () => _select(null),
              ),
              const Divider(height: 1),
              if (_loading) const LinearProgressIndicator(),
              Expanded(
                child: _error != null
                    ? Center(child: Text(_error!, key: const Key('neighborhood_error')))
                    : !_loading && _results.isEmpty
                        ? const Center(child: Text('Mahalle bulunamadı.'))
                        : ListView.builder(
                            itemCount: _results.length,
                            itemBuilder: (_, i) {
                              final n = _results[i];
                              return ListTile(
                                key: ValueKey('neighborhood_${n.id}'),
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.place_outlined),
                                title: Text(n.name),
                                subtitle: Text('${n.district}, ${n.city}'),
                                selected: n == selected,
                                onTap: () => _select(n),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
