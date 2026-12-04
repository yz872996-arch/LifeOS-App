import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/app_frame.dart';
import '../../../core/api/api_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/format.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';
import '../../dashboard/application/overview_controller.dart';
import '../../dashboard/domain/overview.dart';

class LedgerScreen extends ConsumerWidget {
  const LedgerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(overviewProvider);
    final refreshing = ref.watch(overviewRefreshingProvider);

    return LifeRefreshIndicator(
      refreshing: refreshing,
      top: AppFrame.topBarHeight + AppSpacing.xxs,
      onRefresh: () => ref.read(overviewProvider.notifier).refresh(),
      child: overviewAsync.when(
        loading: () => const _LedgerScroll(
          child: Padding(
            padding: EdgeInsets.only(top: 96),
            child: Center(child: LifeLoader(size: 20, strokeWidth: 2)),
          ),
        ),
        error: (error, _) => _LedgerScroll(
          child: _LedgerError(
            message: error is ApiFailure ? error.message : '记账加载失败',
            onRetry: () => ref.read(overviewProvider.notifier).refresh(),
          ),
        ),
        data: (overview) => _LedgerScroll(
          child: _LedgerBody(
            overview: overview,
            onPrevious: () => ref
                .read(selectedDayProvider.notifier)
                .select(overview.previousDate),
            onNext: overview.isToday
                ? null
                : () => ref
                      .read(selectedDayProvider.notifier)
                      .select(overview.nextDate),
            onToday: overview.isToday
                ? null
                : () => ref.read(selectedDayProvider.notifier).select(null),
          ),
        ),
      ),
    );
  }
}

class _LedgerScroll extends StatelessWidget {
  const _LedgerScroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LifeScrollSmoother(
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page,
          AppFrame.topInset(context),
          AppSpacing.page,
          AppFrame.bottomInset(context),
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSpacing.maxContentWidth,
              ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerError extends StatelessWidget {
  const _LedgerError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: 72),
      child: Column(
        children: [
          Icon(Icons.cloud_off_rounded, size: 34, color: t.textMuted),
          const SizedBox(height: AppSpacing.md),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: t.textMuted),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.tonal(onPressed: onRetry, child: const Text('重试')),
        ],
      ),
    );
  }
}

class _LedgerBody extends StatelessWidget {
  const _LedgerBody({
    required this.overview,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final Overview overview;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final expenses = overview.expenses;
    // 与服务端 today_spent 保持一致：未付款的记账不计入「当日支出」。
    final paidExpenses = expenses.where((item) => item.paid).toList();
    final dayTotal = paidExpenses.fold<double>(
      0,
      (sum, item) => sum + item.amount,
    );
    final categories = <String, double>{};
    for (final expense in paidExpenses) {
      final key = expense.category.trim().isEmpty
          ? '未分类'
          : expense.category.trim();
      categories[key] = (categories[key] ?? 0) + expense.amount;
    }
    final ranked = categories.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScrollReveal(
          order: 0,
          child: _LedgerHero(
            overview: overview,
            dayTotal: dayTotal,
            onPrevious: onPrevious,
            onNext: onNext,
            onToday: onToday,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (ranked.isNotEmpty) ...[
          ScrollReveal(
            order: 1,
            child: _CategoryStrip(entries: ranked, total: dayTotal),
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        ScrollReveal(
          order: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.accentSoft.withValues(alpha: 0.76),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.receipt_long_rounded,
                      size: 15,
                      color: t.accent,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '支出明细',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  Text(
                    expenses.isEmpty ? '暂无' : '${expenses.length} 笔',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              ContentSurface(
                role: ContentSurfaceRole.group,
                padding: EdgeInsets.zero,
                child: expenses.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.lg,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 20,
                              color: t.textMuted,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                '这一天还没有支出记录',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: t.textMuted),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Column(
                        children: [
                          for (var i = 0; i < expenses.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _LedgerRow(expense: expenses[i]),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LedgerHero extends StatelessWidget {
  const _LedgerHero({
    required this.overview,
    required this.dayTotal,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final Overview overview;
  final double dayTotal;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onToday;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final paid = overview.expenses.where((item) => item.paid).length;
    final unpaidTotal = overview.expenses
        .where((item) => !item.paid)
        .fold<double>(0, (sum, item) => sum + item.amount);
    return ContentSurface(
      role: ContentSurfaceRole.hero,
      padding: const EdgeInsets.fromLTRB(18, 15, 18, 15),
      borderRadius: BorderRadius.circular(AppRadius.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.account_balance_wallet_rounded,
                  size: 18,
                  color: t.amber,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fmtDayHeader(overview.date),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      overview.isToday ? '今天' : '历史记录',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: t.textMuted),
                    ),
                  ],
                ),
              ),
              _CircleButton(
                tooltip: '前一天',
                icon: Icons.chevron_left_rounded,
                onPressed: onPrevious,
              ),
              const SizedBox(width: 4),
              _CircleButton(
                tooltip: '后一天',
                icon: Icons.chevron_right_rounded,
                onPressed: onNext,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '¥${fmtMoney(dayTotal)}',
            style: const TextStyle(
              fontSize: 38,
              height: 1.02,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '当日支出 · 本月累计 ¥${fmtMoney(overview.money.spentMonth)}',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          if (unpaidTotal > 0) ...[
            const SizedBox(height: 3),
            Text(
              '待付款 ¥${fmtMoney(unpaidTotal)} 未计入',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.amber),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              _LedgerStat(label: '笔数', value: '${overview.expenses.length}'),
              _LedgerStat(label: '已付款', value: '$paid'),
              _LedgerStat(
                label: '待付款',
                value: '${overview.expenses.length - paid}',
              ),
              if (onToday != null)
                TextButton(onPressed: onToday, child: const Text('回到今天')),
            ],
          ),
        ],
      ),
    );
  }
}

class _LedgerStat extends StatelessWidget {
  const _LedgerStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _CategoryStrip extends StatelessWidget {
  const _CategoryStrip({required this.entries, required this.total});

  final List<MapEntry<String, double>> entries;
  final double total;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ContentSurface(
      role: ContentSurfaceRole.data,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '分类',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: t.textMuted, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final entry in entries.take(5)) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      Text(
                        '¥${fmtMoney(entry.value)}',
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: LinearProgressIndicator(
                      value: total <= 0 ? 0 : entry.value / total,
                      minHeight: 5,
                      backgroundColor: t.surfaceAlt,
                      color: t.accent,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.expense});

  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 11,
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: expense.paid
                  ? t.accent.withValues(alpha: 0.1)
                  : t.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              expense.paid ? Icons.check_rounded : Icons.schedule_rounded,
              size: 17,
              color: expense.paid ? t.accent : t.amber,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.item,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (expense.category.isNotEmpty)
                  Text(
                    expense.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: t.textMuted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            '¥${fmtMoney(expense.amount)}',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: expense.paid ? t.text : t.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: SpringPressable(
        onTap: onPressed,
        semanticLabel: tooltip,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        pressedScale: 0.88,
        hoverScale: 1.06,
        hoverColor: t.surface.withValues(alpha: 0.8),
        child: SizedBox.square(
          dimension: 36,
          child: Icon(
            icon,
            size: 20,
            color: onPressed == null ? t.border : t.text,
          ),
        ),
      ),
    );
  }
}
