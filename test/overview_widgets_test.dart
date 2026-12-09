import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lifeos_app/core/auth/session_lease.dart';
import 'package:lifeos_app/core/auth/token_store.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/core/ui/motion.dart';
import 'package:lifeos_app/features/dashboard/data/dashboard_repository.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/dashboard/presentation/generic_metric_detail_screen.dart';
import 'package:lifeos_app/features/dashboard/presentation/overview_widgets.dart';
import 'package:lifeos_app/features/dashboard/presentation/today_energy_card.dart';
import 'package:lifeos_app/features/settings/application/ai_consent.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Overview _overview({
  double? hrv,
  double burnTarget = 500,
  double waterTarget = 2000,
  String? adviceText,
  String adviceTone = 'info',
}) => Overview.fromJson({
  'date': '2026-12-02',
  'is_today': true,
  'energy': {
    'target_kcal': 2050,
    'intake': 1460,
    'burned': 2800,
    'bmr': 1500,
    'exercise_burn_kcal': 300,
    'steps_burn_kcal': 1000,
    'activity_burn_kcal': 1300,
    'exercise_minutes': 35,
    'steps': 6842,
    'profile_ready': true,
    'burn_target_kcal': burnTarget,
    'water_target_ml': waterTarget,
  },
  'sleep': {'hours': 7.4},
  'water_ml': 1400,
  'money': {'spent_today': 34, 'spent_month': 1286},
  'has_recent_hrv_24h': hrv != null,
  if (adviceText != null)
    'advice': {'text': adviceText, 'tone': adviceTone, 'slot': 'evening'},
  'metrics': [
    {'key': 'steps', 'label': '步数', 'value': 6842, 'unit': '步'},
    if (hrv != null)
      {'key': 'hrv', 'label': '心率变异性', 'value': hrv, 'unit': 'ms'},
  ],
});

Widget _material(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  );
}

const _accountLease = SessionLease(
  epoch: 1,
  scope: 'http://server|user-a',
  serverUrl: 'http://server',
  signedIn: true,
  userId: 'user-a',
  tokenHash: '0123456789abcdef',
);

class _AccountLeaseController extends SessionLeaseController {
  @override
  SessionLease build() => _accountLease;
}

Widget _host(Widget child) => ProviderScope(
  overrides: [
    sessionLeaseProvider.overrideWith(_AccountLeaseController.new),
    budgetInsightProvider.overrideWith((ref, day) async => null),
  ],
  child: _material(child),
);

class _AiConsentOff extends AiConsentController {
  @override
  bool build() => false;
}

void main() {
  setUpAll(() => initializeDateFormatting('zh_CN'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('身体指标胶囊可点击并带按压反馈', (tester) async {
    final metric = Metric(key: 'steps', label: '步数', value: 6842, unit: '步');
    await tester.pumpWidget(
      _host(MetricPill(metric: metric, day: DateTime(2026, 12, 2))),
    );
    await tester.pump();

    expect(find.text('步数'), findsOneWidget);
    expect(find.text('6,842步'), findsOneWidget);
    expect(find.byType(SpringPressable), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('今日能量卡显示消耗拆解与摄入对比', (tester) async {
    await tester.pumpWidget(
      _host(
        TodayEnergyCard(
          overview: _overview(adviceText: '旧版长建议不应再显示', adviceTone: 'danger'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('仍有 1,340 千卡缺口'), findsOneWidget);
    expect(find.text('1,460 > 1,300'), findsNothing);
    expect(find.text('基础代谢'), findsOneWidget);
    expect(find.text('锻炼'), findsOneWidget);
    expect(find.text('活动目标'), findsOneWidget);
    expect(find.text('旧版长建议不应再显示'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('无 HRV 时状态卡显示设备占位', (tester) async {
    await tester.pumpWidget(_host(TodayStatusCard(overview: _overview())));
    await tester.pumpAndSettle();

    expect(find.text('今日状态'), findsOneWidget);
    expect(find.text('暂无佩戴设备数据'), findsOneWidget);
    expect(find.text('添加一个状态'), findsOneWidget);
  });

  testWidgets('有数值但没有最近 24 小时标记时仍显示占位', (tester) async {
    final overview = Overview.fromJson({
      'date': '2026-12-02',
      'energy': {'target_kcal': 2050},
      'metrics': [
        {'key': 'hrv', 'label': '心率变异性', 'value': 62, 'unit': 'ms'},
      ],
    });
    await tester.pumpWidget(_host(TodayStatusCard(overview: overview)));
    await tester.pumpAndSettle();

    expect(find.text('暂无佩戴设备数据'), findsOneWidget);
    expect(find.text('62'), findsNothing);
  });

  testWidgets('未知指标点击进入可读的指标详情页', (tester) async {
    final metric = Metric(
      key: 'blood_oxygen',
      label: '血氧',
      value: 98,
      unit: '%',
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [aiConsentProvider.overrideWith(_AiConsentOff.new)],
        child: _material(
          MetricPill(metric: metric, day: DateTime(2026, 12, 2)),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byType(MetricPill));
    await tester.pumpAndSettle();

    expect(find.byType(GenericMetricDetailScreen), findsOneWidget);
    expect(find.text('血氧'), findsWidgets);
    expect(find.text('98%'), findsOneWidget);
  });

  testWidgets('指标卡趋势线铺满卡片宽度', (tester) async {
    final days = [
      for (var i = 0; i < 7; i++)
        Overview.fromJson({
          'date': '2026-11-${26 + i}',
          'energy': {'intake': 1200 + i * 60, 'burned': 240 + i * 30},
          'water_ml': 900 + i * 120,
          'sleep': {'hours': 6.4 + i * 0.15},
          'metrics': [
            {'key': 'steps', 'value': 4000 + i * 700},
            {'key': 'resting_hr', 'value': 64 - i * 0.5},
            {'key': 'hrv', 'value': 50 + i * 2},
            {'key': 'weight_kg', 'value': 62.8 - i * 0.05},
          ],
        }),
    ];
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 900,
          child: MetricGrid(overview: days.last, trends: days),
        ),
      ),
    );
    await tester.pump();

    final sparklines = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is SparklinePainter,
    );
    expect(sparklines, findsNWidgets(8));
    for (final element in sparklines.evaluate()) {
      expect(
        tester.getSize(find.byWidget(element.widget)).width,
        greaterThan(100),
      );
    }
  });

  testWidgets('今天没有日汇总的生命体征回退到最近一笔样本并标注数据日', (tester) async {
    final today = DateTime.now();
    final sampleDay = today.subtract(const Duration(days: 1));
    String two(int value) => value.toString().padLeft(2, '0');
    final day =
        '${sampleDay.year}-${two(sampleDay.month)}-${two(sampleDay.day)}';

    final overview = Overview.fromJson({
      'date': '${today.year}-${two(today.month)}-${two(today.day)}',
      'is_today': true,
      'energy': {'target_kcal': 2050, 'intake': 1460, 'burned': 320},
      'sleep': {'hours': 7.4},
      'water_ml': 1400,
      'metrics': [
        {'key': 'steps', 'label': '步数', 'value': 6842, 'unit': '步'},
      ],
      'vitals': {
        'hr': {'value': 68, 'at': '$day 17:53', 'day': day},
        'resting': {'value': 54, 'at': '$day 20:11', 'day': day},
        'hrv': {
          'value': 80.28,
          'at': '$day 20:11',
          'day': day,
          'median': 55.56,
        },
      },
    });

    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 900,
          child: MetricGrid(overview: overview, showVitals: true),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('68'), findsOneWidget);
    // 概览不再显示静息心率卡，最近样本只用心率卡标注数据日。
    expect(find.text('54'), findsNothing);
    expect(
      find.text('${sampleDay.month}-${two(sampleDay.day)} 的平均'),
      findsOneWidget,
    );
    expect(find.text('今日与近期都没有心率'), findsNothing);
  });

  testWidgets('有 HRV 时状态卡显示数值', (tester) async {
    await tester.pumpWidget(
      _host(TodayStatusCard(overview: _overview(hrv: 62))),
    );
    await tester.pumpAndSettle();

    expect(find.text('62'), findsOneWidget);
    expect(find.text('HRV · 最近 24 小时'), findsOneWidget);
    expect(find.text('暂无佩戴设备数据'), findsNothing);
  });

  testWidgets('状态选择写入账号作用域', (tester) async {
    await tester.pumpWidget(_host(TodayStatusCard(overview: _overview())));
    await tester.pumpAndSettle();

    await tester.tap(find.text('今日状态'));
    await tester.pumpAndSettle();
    expect(find.text('设一个状态'), findsOneWidget);

    await tester.tap(find.text('💪 状态不错'));
    await tester.pumpAndSettle();
    expect(find.text('状态不错'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    final key = 'lifeos.day_status.${Uri.encodeComponent(_accountLease.scope)}';
    expect(prefs.getString(key), contains('状态不错'));
  });

  testWidgets('记账卡片显示限额、花销与剩余', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dailyBudgetProvider.overrideWith((ref) async => 100.0),
          budgetInsightProvider.overrideWith(
            (ref, day) async => 'AI 建议：今晚在家吃，能省下约 30 元。',
          ),
        ],
        child: _material(BudgetPreviewCard(overview: _overview())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('记账'), findsOneWidget);
    expect(find.text('每日限额'), findsOneWidget);
    expect(find.text('¥100'), findsOneWidget);
    expect(find.text('今日花销'), findsOneWidget);
    expect(find.text('¥34'), findsOneWidget);
    expect(find.text('剩余额度'), findsOneWidget);
    expect(find.text('¥66'), findsOneWidget);
    expect(find.textContaining('AI 建议'), findsOneWidget);

    await tester.tap(find.byTooltip('设置每日限额'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('指标网格包含 8 个单项卡片', (tester) async {
    await tester.pumpWidget(
      _host(
        MetricGrid(
          overview: _overview(),
          trends: List<Overview>.filled(7, _overview()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in const [
      '步数',
      '总消耗',
      '饮食摄入',
      '饮水',
      '睡眠',
      '静息心率',
      'HRV',
      '体重',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('6,842'), findsOneWidget);
    expect(find.text('1.4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('更多指标只补充核心卡之外的指标，不重复渲染', (tester) async {
    final overview = Overview.fromJson({
      'date': '2026-12-02',
      'energy': {'target_kcal': 2050, 'intake': 1460, 'burned': 2800},
      'metrics': [
        {'key': 'steps', 'label': '步数', 'value': 6842, 'unit': '步'},
        {'key': 'active_kcal', 'label': '活动能量', 'value': 420, 'unit': 'kcal'},
        {'key': 'flights', 'label': '爬楼层数', 'value': 8, 'unit': '层'},
      ],
    });
    await tester.pumpWidget(
      _host(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MetricGrid(overview: overview),
            const SizedBox(height: 12),
            BodyMetricGrid(overview: overview, excludeKeys: metricGridRawKeys),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('步数'), findsOneWidget);
    expect(find.text('活动能量'), findsOneWidget);
    expect(find.text('爬楼层数'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('预算建议按花销比例变化', () {
    expect(budgetAdviceText(spent: 0, limit: 100), '今天还没有支出，按计划来就好。');
    expect(budgetAdviceText(spent: 34, limit: 100), '今日花销平稳，继续保持。');
    expect(budgetAdviceText(spent: 70, limit: 100), contains('70%'));
    expect(budgetAdviceText(spent: 95, limit: 100), '快到今日限额了，接下来只保留必要支出。');
    expect(budgetAdviceText(spent: 120, limit: 100), '已超过今日限额，接下来尽量只保留必要支出。');
    expect(budgetAdviceText(spent: 10, limit: null), contains('设置每日限额'));
  });
}
