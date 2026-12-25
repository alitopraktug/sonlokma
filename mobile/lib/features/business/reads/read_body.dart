import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_error.dart';
import '../presentation/widgets/business_section.dart';

class ReadBody<T> extends StatelessWidget {
  const ReadBody({
    super.key,
    required this.result,
    required this.render,
    required this.retry,
  });
  final AsyncValue<T> result;
  final Widget Function(T) render;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => result.when(
    skipLoadingOnRefresh: false,
    loading: () => const Center(child: CircularProgressIndicator()),
    error: (error, _) => Column(
      children: [
        BusinessNotice(
          title: 'Bilgiler yüklenemedi',
          message: error is ApiError ? error.userMessage : 'Veriler okunamadı.',
        ),
        BusinessAction(label: 'Tekrar dene', onPressed: retry),
      ],
    ),
    data: render,
  );
}
