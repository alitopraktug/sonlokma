import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/network/api_error.dart';
import '../../../core/theme/app_tokens.dart';
import '../presentation/widgets/business_section.dart';
import 'application_form.dart';
import 'application_models.dart';
import 'application_repository.dart';

final applicationStatusProvider = FutureProvider.autoDispose<ApplicationStatus>(
  (ref) {
    final owner = ref.watch(authControllerProvider).asData?.value;
    if (owner == null) throw const FormatException('No active user');
    return ref.watch(applicationRepositoryProvider).status(ownerId: owner.id);
  },
);

class BusinessApplicationGate extends ConsumerWidget {
  const BusinessApplicationGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void refresh() => ref.invalidate(applicationStatusProvider);
    final state = ref.watch(applicationStatusProvider);
    final current = state.asData?.value;
    if (!state.isLoading && current == ApplicationStatus.approved) return child;
    return Scaffold(
      appBar: AppBar(
        title: const Text('SonLokma'),
        actions: [
          TextButton(
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
            child: const Text('Çıkış'),
          ),
        ],
      ),
      body: state.when(
        skipLoadingOnRefresh: false,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => BusinessSection(
          title: 'Başvuru durumu alınamadı',
          children: [
            Text(
              error is ApiError
                  ? error.userMessage
                  : 'İşletme hesabınız henüz doğrulanamadı.',
            ),
            BusinessAction(label: 'Tekrar dene', onPressed: refresh),
          ],
        ),
        data: (status) => _ApplicationStage(
          key: ValueKey(status),
          status: status,
          refresh: refresh,
        ),
      ),
    );
  }
}

class _ApplicationStage extends StatefulWidget {
  const _ApplicationStage({
    super.key,
    required this.status,
    required this.refresh,
  });
  final ApplicationStatus status;
  final void Function() refresh;

  @override
  State<_ApplicationStage> createState() => _ApplicationStageState();
}

class _ApplicationStageState extends State<_ApplicationStage> {
  bool reapply = false;
  Submission? submission;

  @override
  Widget build(BuildContext context) {
    final rejected = widget.status == ApplicationStatus.rejected;
    if (submission == null &&
        (widget.status == ApplicationStatus.fresh || reapply)) {
      return ApplicationForm(
        onSubmitted: (result) {
          if (result == Submission.existing) {
            widget.refresh();
          } else {
            setState(() => submission = result);
          }
        },
      );
    }
    final declined = rejected && submission == null;
    return BusinessSection(
      title: declined ? 'Başvurun reddedildi' : 'Başvurun inceleniyor',
      children: [
        Text(
          declined
              ? 'Bilgilerini kontrol ederek yeni bir başvuru oluşturabilirsin.'
              : 'Başvurun onaylandıktan sonra paket yayınlayabilirsin.',
        ),
        const SizedBox(height: AppSizes.space2),
        if (declined)
          BusinessAction(
            label: 'Yeniden başvur',
            onPressed: () => setState(() => reapply = true),
          ),
        BusinessAction(
          label: 'Durumu yenile',
          secondary: declined,
          onPressed: widget.refresh,
        ),
      ],
    );
  }
}
