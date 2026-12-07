import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/auth/token_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/detail_scaffold.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/life_icons.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../dashboard/data/dashboard_repository.dart';
import '../domain/health_report_csv.dart';

class HealthReportScreen extends ConsumerStatefulWidget {
  const HealthReportScreen({super.key});

  @override
  ConsumerState<HealthReportScreen> createState() => _HealthReportScreenState();
}

class _HealthReportScreenState extends ConsumerState<HealthReportScreen> {
  late DateTimeRange _range;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    final today = _dayOnly(DateTime.now());
    _range = DateTimeRange(
      start: today.subtract(const Duration(days: 6)),
      end: today,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(accountScopeProvider);
    final t = context.tokens;
    final days = _range.duration.inDays + 1;
    return DetailScaffold(
      title: '健康报告',
      subtitle: '在本机生成，不会上传到云端',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppSpacing.xs,
          AppSpacing.page,
          AppSpacing.xl,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ContentSurface(
                    role: ContentSurfaceRole.hero,
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            SurfaceIcon(
                              icon:
                                  Theme.of(context).platform ==
                                      TargetPlatform.iOS
                                  ? LifeIcons.report
                                  : Icons.description_outlined,
                              size: 42,
                              iconSize: 20,
                              color: t.accent,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${fmtDayHeader(_range.start)} - '
                                    '${fmtDayHeader(_range.end)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$days 天 · 最多 31 天',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: t.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton.icon(
                          onPressed: _exporting ? null : _pickRange,
                          icon: const Icon(Icons.date_range_rounded, size: 18),
                          label: const Text('选择日期范围'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ContentSurface(
                    role: ContentSurfaceRole.group,
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'CSV 会包含每日步数、摄入、活动消耗、全部消耗、睡眠、'
                          '饮水、心率、静息心率、HRV、压力和体重。',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: t.textMuted, height: 1.55),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        FilledButton.icon(
                          onPressed: _exporting ? null : _export,
                          icon: _exporting
                              ? const SizedBox.square(
                                  dimension: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.ios_share_rounded, size: 18),
                          label: Text(_exporting ? '正在生成本地报告' : '导出 CSV'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickRange() async {
    final today = _dayOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today.subtract(const Duration(days: 30)),
      lastDate: today,
      initialDateRange: _range,
      helpText: '选择健康报告日期',
      saveText: '使用',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _range = DateTimeRange(
        start: _dayOnly(picked.start),
        end: _dayOnly(picked.end),
      );
    });
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final goals = await ref.read(userGoalsProvider.future);
      final overviews = await ref
          .read(dashboardRepositoryProvider)
          .overviewRange(end: _range.end, days: _range.duration.inDays + 1);
      final csv = buildHealthReportCsv(
        overviews,
        sex: goals.sex,
        age: goals.age,
        heightCm: goals.heightCm,
        weightKg: goals.weightKg,
      );
      final directory = await getTemporaryDirectory();
      final stamp = '${_dateForFile(_range.start)}_${_dateForFile(_range.end)}';
      final filename = 'LifeOS-health-$stamp.csv';
      final file = File('${directory.path}/$filename');
      await file.writeAsString(csv, encoding: utf8, flush: true);
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv', name: filename)],
          fileNameOverrides: [filename],
          subject: 'LifeOS 健康报告',
          title: '导出健康报告',
          text: 'LifeOS 健康报告 $stamp',
          sharePositionOrigin: origin,
        ),
      );
      await LifeHaptics.fire(LifeHaptic.success);
    } on ApiFailure catch (failure) {
      messenger?.showSnackBar(SnackBar(content: Text(failure.message)));
    } catch (_) {
      messenger?.showSnackBar(const SnackBar(content: Text('报告生成失败，请稍后重试')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

DateTime _dayOnly(DateTime value) =>
    DateTime(value.year, value.month, value.day);

String _dateForFile(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}'
    '${value.month.toString().padLeft(2, '0')}'
    '${value.day.toString().padLeft(2, '0')}';
