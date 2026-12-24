import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/auth/auth_controller.dart';
import '../../../../core/network/api_error.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../auth/presentation/contact_phone_screen.dart';
import '../../../auth/presentation/login_input.dart';
import '../data/profile_repository_impl.dart';
import '../domain/profile.dart';

/// Play Store, gizlilik politikasının uygulama içinden de açılabilmesini istiyor.
final _privacyPolicyUrl = Uri.parse('https://truncgil.com/privacy');

/// Tarayıcı açılamazsa kullanıcı adresi görüp kendisi açabilsin.
Future<void> _openPrivacyPolicy(BuildContext context) async {
  var opened = false;
  try {
    opened = await launchUrl(_privacyPolicyUrl, mode: LaunchMode.externalApplication);
  } on PlatformException catch (e) {
    debugPrint('Gizlilik politikası açılamadı: ${e.code}');
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      key: const Key('privacy_policy_error'),
      content: Text('Gizlilik politikası açılamadı: $_privacyPolicyUrl'),
    ));
  }
}

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _editPhone(BuildContext context, WidgetRef ref, String current) async {
    final saved = await Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute(builder: (_) => ContactPhoneScreen(initial: current)));
    if (saved == true) ref.invalidate(profileProvider);
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hesabını sil'),
        content: const Text(
          'Hesabın silinecek ve kişisel verilerin anonimleştirilecek (KVKK). '
          'Bu işlem geri alınamaz.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(profileRepositoryProvider).deleteAccount();
      await ref.read(authControllerProvider.notifier).logout();
    } on ApiError catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.userMessage)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(profileProvider);
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(profileProvider),
            child: Text('${e is ApiError ? e.userMessage : 'Profil yüklenemedi.'} Tekrar dene'),
          ),
        ),
        data: (p) => RefreshIndicator(
          onRefresh: () => ref.refresh(profileProvider.future),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            _Header(p),
            const SizedBox(height: 20),
            Text('Sosyal etki', style: t.textTheme.titleMedium),
            const SizedBox(height: 10),
            _ImpactGrid(p.impact),
            const SizedBox(height: 24),
            _ActionsCard(children: [
              if (p.user.contactPhone case final phone? when phone.isNotEmpty)
                ListTile(
                  key: const Key('contact_phone'),
                  leading: const Icon(Icons.phone_outlined),
                  title: const Text('Telefon numaran'),
                  subtitle: Text(LoginInput.pretty(phone)),
                  trailing: const Icon(Icons.edit_outlined, size: 18),
                  onTap: () => _editPhone(context, ref, phone),
                ),
              ListTile(
                key: const Key('privacy_policy'),
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Gizlilik politikası'),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => _openPrivacyPolicy(context),
              ),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Çıkış yap'),
                onTap: () => ref.read(authControllerProvider.notifier).logout(),
              ),
              ListTile(
                leading: Icon(Icons.delete_forever_outlined, color: t.colorScheme.error),
                title: Text('Hesabımı sil', style: TextStyle(color: t.colorScheme.error)),
                subtitle: const Text('Kişisel verilerin anonimleştirilir (KVKK).'),
                onTap: () => _deleteAccount(context, ref),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.p);
  final Profile p;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    final name = p.user.name;
    return Row(children: [
      Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(color: palette.brick, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            style: TextStyle(
                fontFamily: AppFonts.display, fontWeight: FontWeight.w800, fontSize: 28, color: palette.receipt)),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: t.textTheme.headlineSmall),
          Text(p.user.identity, style: t.textTheme.bodyMedium?.copyWith(color: palette.oliveMuted)),
        ]),
      ),
    ]);
  }
}

class _ActionsCard extends StatelessWidget {
  const _ActionsCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(Theme.of(context).brightness);
    // Material: ListTile dokunma efekti kartın üstünde görünsün.
    return Material(
      color: palette.receipt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.kraft.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, color: palette.kraft.withValues(alpha: 0.6)),
          children[i],
        ],
      ]),
    );
  }
}

class _ImpactGrid extends StatelessWidget {
  const _ImpactGrid(this.i);
  final Impact i;


  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Column(children: [
      // Ana sayı: kurtarılan paket. Zeytin panel, büyük rakam.
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        decoration: BoxDecoration(color: palette.olive, borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Count(
                value: i.packagesSaved.toDouble(),
                format: (v) => v.round().toString(),
                style: TextStyle(
                    fontFamily: AppFonts.display, fontWeight: FontWeight.w800, fontSize: 44, color: palette.cream),
              ),
              Text('paket çöpe gitmeden sofraya ulaştı',
                  style: t.textTheme.bodyMedium?.copyWith(color: palette.kraft)),
            ]),
          ),
          Icon(Icons.shopping_bag_outlined, size: 40, color: palette.kraft),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        _ImpactTile(Icons.savings_outlined, 'tasarruf ettin', i.moneySaved.toDouble(), (v) => Fmt.kurus(v.round())),
      ]),
    ]);
  }
}

/// 0'dan hedefe sayan basit animasyon.
class _Count extends StatelessWidget {
  const _Count({required this.value, required this.format, this.style});
  final double value;
  final String Function(double) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: const Duration(milliseconds: 1200),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text(format(v), style: style),
      );
}

class _ImpactTile extends StatelessWidget {
  const _ImpactTile(this.icon, this.label, this.value, this.format);
  final IconData icon;
  final String label;
  final double value;
  final String Function(double) format;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final palette = AppPalette.of(t.brightness);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: BoxDecoration(
          color: palette.receipt,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.kraft.withValues(alpha: 0.6)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: palette.brick),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: _Count(
              value: value,
              format: format,
              style: TextStyle(fontFamily: AppFonts.display, fontWeight: FontWeight.w700, fontSize: 17, color: palette.olive),
            ),
          ),
          Text(label,
              maxLines: 2,
              style: t.textTheme.labelSmall?.copyWith(color: palette.oliveMuted)),
        ]),
      ),
    );
  }
}
