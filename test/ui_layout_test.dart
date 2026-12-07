import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:lifeos_app/app/app_frame.dart';
import 'package:lifeos_app/core/platform/windows_renderer_settings.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/core/ui/detail_scaffold.dart';
import 'package:lifeos_app/core/ui/user_avatar.dart';
import 'package:lifeos_app/core/ui/adaptive_date_picker.dart';
import 'package:lifeos_app/core/ui/format.dart';
import 'package:lifeos_app/features/auth/application/session.dart';
import 'package:lifeos_app/features/auth/domain/user_profile.dart';
import 'package:lifeos_app/features/dashboard/application/overview_controller.dart';
import 'package:lifeos_app/features/dashboard/data/dashboard_repository.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/dashboard/presentation/home_screen.dart';
import 'package:lifeos_app/features/dashboard/presentation/metric_detail_screen.dart';
import 'package:lifeos_app/features/dashboard/presentation/overview_widgets.dart';
import 'package:lifeos_app/features/discover/presentation/discover_screen.dart';
import 'package:lifeos_app/features/ledger/presentation/ledger_screen.dart';
import 'package:lifeos_app/features/settings/presentation/settings_screen.dart';
import 'package:lifeos_app/features/updates/application/update_controller.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _user = UserProfile(
  id: 'user-owner',
  username: 'owner',
  displayName: '林屿',
  avatar: '🌿',
  role: 'owner',
  familyId: 'family-1',
  familyName: '林屿的家',
);

const _family = FamilyInfo(
  id: 'family-1',
  name: '林屿的家',
  ownerUserId: 'user-owner',
);

final _today = DateTime(2026, 12, 1);

final _overview = Overview(
  date: _today,
  isToday: true,
  previousDate: DateTime(2026, 11, 30),
  nextDate: DateTime(2026, 12, 2),
  energy: const Energy(
    bmr: 1580,
    tdee: 2260,
    targetKcal: 2050,
    intake: 1460,
    burned: 320,
    remainingKcal: 590,
    spent: 1780,
    profileReady: true,
    burnTargetKcal: 500,
    waterTargetMl: 2000,
  ),
  sleep: const SleepSummary(hours: 7.4, wakeTime: '07:12'),
  meals: const [
    MealGroup(
      key: 'breakfast',
      label: '早餐',
      kcal: 380,
      items: [MealItem(content: '燕麦、鸡蛋与牛奶', kcal: 380)],
    ),
    MealGroup(
      key: 'lunch',
      label: '午餐',
      kcal: 620,
      items: [MealItem(content: '番茄牛肉饭', kcal: 620)],
    ),
  ],
  waterMl: 1400,
  workouts: const [
    Workout(name: '快走', minutes: 42, kcal: 218),
    Workout(name: '拉伸', minutes: 12, kcal: 34),
  ],
  expenses: const [
    Expense(item: '午餐', amount: 28, category: '餐饮', paid: true),
    Expense(item: '地铁', amount: 6, category: '交通', paid: true),
  ],
  money: const MoneySummary(spentToday: 34, spentMonth: 1286),
  metrics: const [
    Metric(key: 'steps', label: '步数', value: 6842, unit: '步'),
    Metric(key: 'resting_hr', label: '静息心率', value: 61, unit: 'bpm'),
    Metric(key: 'sleep_hours', label: '睡眠', value: 7.4, unit: 'h'),
  ],
  advice: const Advice(text: '午饭记好了，下午记得起身活动一下', tone: 'info', slot: 'noon'),
);

class _FakeSessionController extends SessionController {
  @override
  Future<SessionState> build() async =>
      const SessionState.signedIn(_user, family: _family);
}

class _FakeOverviewController extends OverviewController {
  @override
  Future<Overview> build() async => _overview;

  @override
  Future<String?> refresh({
    bool force = false,
    bool background = false,
  }) async => null;
}

class _FailingRefreshController extends OverviewController {
  @override
  Future<Overview> build() async => _overview;

  @override
  Future<String?> refresh({
    bool force = false,
    bool background = false,
  }) async => '登录已失效，请重新登录';
}

class _FakeUpdateController extends UpdateController {
  @override
  Future<UpdateState> build() async => const UpdateState(
    currentVersion: '9.9.9',
    currentBuild: 42,
    platform: 'windows',
  );
}

Widget _app(Widget home, WindowsRendererStore rendererStore) {
  return ProviderScope(
    overrides: [
      sessionProvider.overrideWith(_FakeSessionController.new),
      updateProvider.overrideWith(_FakeUpdateController.new),
      overviewProvider.overrideWith(_FakeOverviewController.new),
      overviewTrendProvider.overrideWith(
        (ref) async => List<Overview>.filled(7, _overview),
      ),
      dailyBudgetProvider.overrideWith((ref) async => 100.0),
      userGoalsProvider.overrideWith(
        (ref) async =>
            const UserGoals(burnTargetKcal: 500, waterTargetMl: 2000),
      ),
      budgetInsightProvider.overrideWith((ref, day) async => null),
      windowsRendererStoreProvider.overrideWithValue(rendererStore),
    ],
    child: MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: Material(color: Colors.transparent, child: home),
    ),
  );
}

Widget _shell(
  Widget child, {
  required AppSection section,
  required String title,
  String? subtitle,
}) {
  return AppFrame(
    section: section,
    title: title,
    subtitle: subtitle,
    actions: const [],
    child: child,
  );
}

void main() {
  late Directory tempDirectory;
  late WindowsRendererStore rendererStore;

  setUpAll(() => initializeDateFormatting('zh_CN'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tempDirectory = Directory.systemTemp.createTempSync('lifeos-ui-layout-');
    rendererStore = WindowsRendererStore(
      filePath: '${tempDirectory.path}${Platform.pathSeparator}renderer.ini',
    );
  });

  tearDown(() => tempDirectory.deleteSync(recursive: true));

  Future<void> pumpAt(
    WidgetTester tester,
    Widget home,
    Size size, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await tester.pumpWidget(_app(home, rendererStore));
    await tester.pump(const Duration(milliseconds: 350));
    // 预算/趋势 provider 的首个 Future 在下一帧才落到 AsyncData。
    await tester.pump(const Duration(milliseconds: 16));
  }

  for (final size in const [
    Size(320, 720),
    Size(390, 844),
    Size(1024, 768),
    Size(1280, 900),
    Size(1600, 1000),
  ]) {
    testWidgets('概览页 ${size.width.toInt()}px 无溢出', (tester) async {
      await pumpAt(
        tester,
        _shell(
          const OverviewScreen(),
          section: AppSection.overview,
          title: '概览',
          subtitle: '家庭健康与日常记录',
        ),
        size,
      );
      expect(find.text('概览'), findsWidgets);
      expect(find.text('林屿'), findsOneWidget);
      expect(find.text('用户的主页'), findsOneWidget);
      expect(find.text('记账'), findsWidgets);
      expect(find.text('账本'), findsNothing);
      expect(find.text('查看全部数据'), findsNothing);
      // 日期栏只保留在总览页。
      expect(find.text(fmtDayHeader(_today)), findsNothing);
      // Today 卡：消耗圆环 + 消耗 / 摄入 / 饮水三行进度。
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('活动目标'), findsOneWidget);
      expect(find.text('摄入'), findsOneWidget);
      expect(find.text('饮水'), findsOneWidget);
      // 概览只保留心率 / 压力 / 睡眠三张卡，步数收进 Today 卡。
      expect(
        find.descendant(of: find.byType(MetricGrid), matching: find.text('步数')),
        findsNothing,
      );
      expect(find.text('心率'), findsOneWidget);
      expect(find.text('压力'), findsOneWidget);
      expect(find.text('睡眠'), findsOneWidget);
      expect(find.text('静息心率'), findsNothing);
      // 已从概览移除的卡片：今日状态、记账、饮食摄入、体重。
      expect(find.text('今日状态'), findsNothing);
      expect(find.text('暂无佩戴设备数据'), findsNothing);
      expect(find.text('饮食摄入'), findsNothing);
      expect(find.text('体重'), findsNothing);
      expect(find.text('每日限额'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('设置页 ${size.width.toInt()}px 无溢出', (tester) async {
      await pumpAt(tester, const SettingsScreen(), size);
      expect(find.text('主题与显示'), findsOneWidget);
      expect(find.text('动态背景'), findsOneWidget);
      expect(find.text('个人目标'), findsOneWidget);
      expect(find.text('数据来源'), findsOneWidget);
      expect(find.text('AI 与隐私'), findsOneWidget);
      expect(find.text('同步与更新'), findsOneWidget);
      expect(find.textContaining('LifeOS 9.9.9 (42)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('总览页 ${size.width.toInt()}px 无溢出', (tester) async {
      await pumpAt(
        tester,
        _shell(
          const TotalsScreen(),
          section: AppSection.totals,
          title: '总览',
          subtitle: '全部数据、历史与明细',
        ),
        size,
      );
      expect(find.text('总览'), findsWidgets);
      expect(find.text('概览'), findsOneWidget);
      expect(find.text(fmtDayHeader(_today)), findsOneWidget);
      expect(find.text('Today'), findsNothing);
      expect(find.text('饮食'), findsOneWidget);
      expect(find.text('账本'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('发现页 ${size.width.toInt()}px 无溢出', (tester) async {
      await pumpAt(
        tester,
        _shell(
          const DiscoverScreen(),
          section: AppSection.discover,
          title: '发现',
          subtitle: '家人、状态与共同记录',
        ),
        size,
      );
      expect(find.text('我的好友'), findsOneWidget);
      expect(find.text('搜索账号或昵称'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('概览和总览只由共享外壳提供页头与底栏', (tester) async {
    await pumpAt(tester, const OverviewScreen(), const Size(390, 844));
    expect(find.byType(AppFrame), findsNothing);

    await pumpAt(tester, const TotalsScreen(), const Size(390, 844));
    expect(find.byType(AppFrame), findsNothing);
  });

  testWidgets('手动刷新失败会弹出明确提示', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_FakeSessionController.new),
          overviewProvider.overrideWith(_FailingRefreshController.new),
          windowsRendererStoreProvider.overrideWithValue(rendererStore),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => refreshOverviewWithFeedback(context, ref),
                  child: const Text('刷新'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('刷新'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('登录已失效，请重新登录'), findsOneWidget);
  });

  testWidgets('总览点击日期标题打开完整日历', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_FakeSessionController.new),
          overviewProvider.overrideWith(_FakeOverviewController.new),
          overviewTrendProvider.overrideWith(
            (ref) async => List<Overview>.filled(7, _overview),
          ),
          dailyBudgetProvider.overrideWith((ref) async => 100.0),
          windowsRendererStoreProvider.overrideWithValue(rendererStore),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: TotalsScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.textContaining('目标 500 kcal'), findsNothing);
    expect(find.textContaining('/ 2,050 kcal'), findsNothing);
    expect(find.text('总消耗'), findsOneWidget);

    await tester.tap(find.byKey(dayPickerTriggerKey).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(IosCalendarSheet.sheetKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('长按指标卡打开数据编辑，不会误入详情页', (tester) async {
    await pumpAt(
      tester,
      _shell(
        const OverviewScreen(),
        section: AppSection.overview,
        title: '概览',
        subtitle: '家庭健康与日常记录',
      ),
      const Size(390, 844),
    );

    await tester.longPress(find.text('心率').first);
    await tester.pumpAndSettle();

    // 长按只改这一张卡；整天编辑从弹层底部进入。
    expect(find.text('修改「心率」'), findsOneWidget);
    expect(find.byType(DetailScaffold), findsNothing);

    await tester.tap(find.text('修改一整天的数据'));
    await tester.pumpAndSettle();
    expect(find.text('修正这一天的数据'), findsOneWidget);
  });

  testWidgets('双击 Today 卡打开能量明细', (tester) async {
    await pumpAt(
      tester,
      _shell(
        const OverviewScreen(),
        section: AppSection.overview,
        title: '概览',
        subtitle: '家庭健康与日常记录',
      ),
      const Size(390, 844),
    );

    await tester.tap(find.text('Today'));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();

    expect(find.text('Today 明细'), findsOneWidget);
    expect(find.byType(DetailScaffold), findsNothing);
  });

  testWidgets('点头像弹出设置快捷下拉菜单', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await pumpAt(
      tester,
      _shell(
        const OverviewScreen(),
        section: AppSection.overview,
        title: '概览',
        subtitle: '家庭健康与日常记录',
      ),
      const Size(390, 844),
    );

    await tester.tap(find.byType(UserAvatar).first);
    await tester.pumpAndSettle();

    expect(find.text('账号与家庭'), findsOneWidget);
    expect(find.text('AI 与隐私'), findsOneWidget);
  });

  testWidgets('指标详情推到根 Navigator，避免双层导航栏', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_FakeSessionController.new),
          windowsRendererStoreProvider.overrideWithValue(rendererStore),
          metricSeriesProvider(MetricRequest(MetricKind.intake, _today))
              .overrideWith(
                (ref) async => [
                  for (var i = 6; i >= 0; i--)
                    MetricPoint(
                      day: _today.subtract(Duration(days: i)),
                      value: 1200 + i * 42,
                    ),
                ],
              ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Column(
              children: [
                const Text('外层页头'),
                Expanded(
                  child: Navigator(
                    onGenerateRoute: (_) => MaterialPageRoute<void>(
                      builder: (context) => Center(
                        child: TextButton(
                          onPressed: () => openMetricDetail(
                            context,
                            MetricKind.intake,
                            day: _today,
                          ),
                          child: const Text('打开详情'),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开详情'));
    await tester.pumpAndSettle();

    expect(find.text('外层页头'), findsNothing);
    expect(find.byType(DetailScaffold), findsOneWidget);
  });

  testWidgets('设置页在大字体下仍可滚动且不溢出', (tester) async {
    await pumpAt(
      tester,
      const SettingsScreen(),
      const Size(320, 720),
      textScale: 1.4,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('短屏大字体下整天编辑弹层可滚动不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_FakeSessionController.new),
          overviewProvider.overrideWith(_FakeOverviewController.new),
          windowsRendererStoreProvider.overrideWithValue(rendererStore),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final ready = ref.watch(overviewProvider).value != null;
                return TextButton(
                  onPressed: ready
                      ? () => openDayEditorForSelectedDay(context, ref)
                      : null,
                  child: const Text('打开编辑'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('打开编辑'));
    await tester.pumpAndSettle();

    expect(find.text('修正这一天的数据'), findsOneWidget);
    final sheetScrollable = find
        .descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('保存'),
      120,
      scrollable: sheetScrollable,
    );
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(320, 720), Size(390, 844), Size(1280, 900)]) {
    testWidgets('记账页 ${size.width.toInt()}px 无溢出', (tester) async {
      await pumpAt(
        tester,
        _shell(
          const LedgerScreen(),
          section: AppSection.ledger,
          title: '记账',
          subtitle: '每日支出、分类与月度汇总',
        ),
        size,
      );
      expect(find.text('支出明细'), findsOneWidget);
      expect(find.text('当日支出 · 本月累计 ¥1,286'), findsOneWidget);
      expect(find.text('账本'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final size in const [Size(320, 720), Size(390, 844)]) {
    testWidgets('指标详情页 ${size.width.toInt()}px 无溢出', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sessionProvider.overrideWith(_FakeSessionController.new),
            windowsRendererStoreProvider.overrideWithValue(rendererStore),
            metricSeriesProvider(MetricRequest(MetricKind.intake, _today))
                .overrideWith(
                  (ref) async => [
                    for (var i = 6; i >= 0; i--)
                      MetricPoint(
                        day: _today.subtract(Duration(days: i)),
                        value: 1200 + i * 42,
                      ),
                  ],
                ),
            metricInsightProvider(MetricRequest(MetricKind.intake, _today))
                .overrideWith((ref) async => null),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Material(
              color: Colors.transparent,
              child: MetricDetailScreen(kind: MetricKind.intake, day: _today),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('近 7 天'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('本地分析'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('本地分析'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('顶栏缩成圆形，快速连切时从当前几何继续', (tester) async {
    var section = AppSection.overview;
    late StateSetter updateSection;
    await pumpAt(
      tester,
      StatefulBuilder(
        builder: (context, setState) {
          updateSection = setState;
          return AppFrame(
            section: section,
            title: switch (section) {
              AppSection.overview => '概览',
              AppSection.totals => '总览',
              AppSection.ledger => '记账',
              AppSection.discover => '发现',
              AppSection.settings => '设置',
            },
            actions: const [],
            child: const SizedBox.expand(),
          );
        },
      ),
      const Size(390, 844),
    );

    double shellWidth() =>
        tester.getSize(find.byKey(const ValueKey('app-top-bar-shell'))).width;

    final fullWidth = shellWidth();
    updateSection(() => section = AppSection.totals);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(shellWidth(), lessThan(fullWidth));
    expect(shellWidth(), greaterThanOrEqualTo(44));

    updateSection(() => section = AppSection.settings);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(shellWidth(), greaterThanOrEqualTo(44));
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump(const Duration(milliseconds: 320));
    expect(find.text('设置'), findsWidgets);
    expect(shellWidth(), closeTo(fullWidth, 0.5));
    expect(tester.takeException(), isNull);
  });
}
