import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../presentation/widgets/business_section.dart';
import 'read_body.dart';
import 'read_models.dart';
import 'read_repository.dart';

class DailySummaryScreen extends ConsumerStatefulWidget {
  const DailySummaryScreen({super.key});

  @override
  ConsumerState<DailySummaryScreen> createState() => _DailySummaryState();
}

class _DailySummaryState extends ConsumerState<DailySummaryScreen> {
  DateTime date = lastClosedDay(DateTime.now());

  Future<void> chooseDay() async {
    final latest = lastClosedDay(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2026),
      lastDate: latest,
      initialDate: date,
      helpText: 'Kapanmış bir gün seç',
    );
    if (picked != null && mounted) setState(() => date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final provider = businessDayProvider(calendarKey(date));
    final result = ref.watch(provider);
    void refresh() => ref.invalidate(provider);
    return BusinessSection(
      title: 'Gün sonu özeti',
      children: [
        BusinessAction(
          label: 'Tarih seç · ${calendarKey(date)}',
          secondary: true,
          onPressed: chooseDay,
        ),
        const Text('İstanbul saatine göre kapanmış gün'),
        const SizedBox(height: AppSizes.space2),
        ReadBody<DaySnapshot>(
          result: result,
          retry: refresh,
          render: (day) {
            final palette = AppPalette.of(Theme.of(context).brightness);
            final metrics = {
              'Satılan paket': day.sold,
              'Teslim edilen paket': day.delivered,
              'Kullanılan askı hakkı': day.claimed,
              'Ertesi güne devreden askı': day.carriedForward,
            };
            return Column(
              children: [
                if (day.empty)
                  const BusinessNotice(
                    title: 'İşlem yok',
                    message: 'Bu gün için kayıt bulunmuyor.',
                  ),
                for (final entry in metrics.entries)
                  Card(
                    color: palette.receipt,
                    child: ListTile(
                      title: Text(entry.key),
                      trailing: Text(
                        entry.value.toString(),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                const Text(
                  'Satışlar, seçilen gün oluşturulup ödenen satın almalardır. '
                  'Geç ödemeler geçmiş günlerin toplamını değiştirebilir.',
                ),
                const SizedBox(height: AppSizes.space2),
                const Text(
                  'Askı hakkı kullanımı satış sayılmaz. Askıdan alınan paket '
                  'teslim edildiği gün teslim toplamına girer. '
                  'Bağışlar satış ve teslim toplamlarına girmez.',
                ),
              ],
            );
          },
        ),
        if (!result.hasError)
          BusinessAction(
            label: 'Yenile',
            secondary: true,
            onPressed: result.isLoading ? null : refresh,
          ),
      ],
    );
  }
}
