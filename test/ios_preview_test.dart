import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/app/app_frame.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/core/ui/ambient_background.dart';
import 'package:lifeos_app/core/ui/lifeos_liquid_background.dart';
import 'package:lifeos_app/features/auth/application/session.dart';
import 'package:lifeos_app/features/auth/domain/user_profile.dart';
import 'package:lifeos_app/features/dashboard/application/overview_controller.dart';
import 'package:lifeos_app/features/dashboard/data/dashboard_repository.dart';
import 'package:lifeos_app/features/dashboard/domain/overview.dart';
import 'package:lifeos_app/features/dashboard/presentation/greeting.dart';
import 'package:lifeos_app/features/dashboard/presentation/ios/ios_overview.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _user = UserProfile(
  id: 'user-owner',
  username: 'owner',
  displayName: '林屿',
  avatar: '林',
  role: 'owner',
  familyId: 'family-1',
  familyName: '林屿的家',
);

final _today = DateTime(2026, 12, 5);
final _now = DateTime.now();

void _noop() {}

/// Golden baselines in test/goldens/ were captured on macOS. Font rasterisation
/// differs enough on Windows/Linux (25%+ pixel diff) that comparing them there
/// only produces noise, so these run on the macOS CI runner.
void goldenTest(String description, Future<void> Function(WidgetTester) body) {
  testWidgets(description, body, skip: !Platform.isMacOS);
}

final _overview = Overview(
  date: _today,
  isToday: true,
  previousDate: DateTime(2026, 12, 4),
  nextDate: DateTime(2026, 12, 6),
  energy: const Energy(
    bmr: 1580,
    tdee: 2260,
    targetKcal: 2050,
    intake: 1460,
    burned: 520,
    remainingKcal: 590,
    spent: 1780,
    profileReady: true,
    burnTargetKcal: 500,
    waterTargetMl: 2000,
    exerciseMinutes: 38,
    activityBurnKcal: 520,
  ),
  sleep: const SleepSummary(hours: 7.2, wakeTime: '07:12'),
  meals: const [],
  waterMl: 1250,
  workouts: const [],
  expenses: const [],
  money: const MoneySummary(spentToday: 0, spentMonth: 0),
  metrics: const [
    Metric(key: 'resting_hr', label: '静息心率', value: 54, unit: 'bpm'),
    Metric(key: 'hrv', label: 'HRV', value: 62.4, unit: 'ms'),
    Metric(key: 'vo2max', label: '最大摄氧量', value: 44.2, unit: 'ml/kg'),
    Metric(key: 'distance_km', label: '步行距离', value: 6.8, unit: 'km'),
    Metric(key: 'weight_kg', label: '体重', value: 71.4, unit: 'kg'),
    Metric(key: 'body_fat', label: '体脂', value: 18.2, unit: '%'),
  ],
  vitals: Vitals(
    // 相对时间必须锚在运行时刻，否则 golden 会随日期漂移。
    hr: VitalSample(value: 72, at: _now.subtract(const Duration(minutes: 6))),
    resting: const VitalSample(value: 54),
    hrv: const HrvSample(value: 62.4, median: 58),
    stress: const StressReading(score: 32, label: '偏低'),
  ),
);

class _FakeSessionController extends SessionController {
  @override
  Future<SessionState> build() async => const SessionState.signedIn(_user);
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

Future<void> _loadCjkFont() async {
  const fonts = [
    '/System/Library/Fonts/Hiragino Sans GB.ttc',
    '/System/Library/Fonts/Apple Color Emoji.ttc',
  ];
  final loader = FontLoader('PreviewCJK');
  for (final path in fonts) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = await file.readAsBytes();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Future<void> _loadMaterialIcons() async {
  const path =
      '/Users/phywo/dev/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  final file = File(path);
  if (!file.existsSync()) return;
  final bytes = await file.readAsBytes();
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

/// iOS 页面已改用 Cupertino/SF 风格图标，预览截图需要手动加载该图标字体，
/// 否则所有图标都会渲染成方框。
Future<void> _loadCupertinoIcons() async {
  final configFile = File('.dart_tool/package_config.json');
  if (!configFile.existsSync()) return;
  final config = jsonDecode(await configFile.readAsString()) as Map;
  final packages = (config['packages'] as List).cast<Map>();
  final root = packages
      .firstWhere(
        (package) => package['name'] == 'cupertino_icons',
        orElse: () => const {},
      )['rootUri'] as String?;
  if (root == null) return;
  final uri = Uri.parse(root);
  final dir = uri.scheme == 'file' ? uri.toFilePath() : root;
  final file = File('$dir/assets/CupertinoIcons.ttf');
  if (!file.existsSync()) return;
  final bytes = await file.readAsBytes();
  for (final family in const [
    'packages/cupertino_icons/CupertinoIcons',
    'CupertinoIcons',
  ]) {
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
}

Future<ByteData> _snapshot(GlobalKey key) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return data!;
}

Future<ByteData> _asyncSnapshot(WidgetTester tester, GlobalKey key) async {
  final data = await tester.runAsync(() => _snapshot(key));
  return data!;
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('zh_CN');
    await _loadCjkFont();
    await _loadMaterialIcons();
    await _loadCupertinoIcons();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpPreview(
    WidgetTester tester, {
    required Size logicalSize,
    required Brightness brightness,
    required FakeViewPadding padding,
  }) async {
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      debugPrint('---- FLUTTER ERROR ----\n${details.toString()}');
      previousOnError?.call(details);
    };
    addTearDown(() => FlutterError.onError = previousOnError);
    // 393×852 是逻辑尺寸，物理像素要乘 2 才能得到 @2x 截图。
    tester.view.physicalSize = logicalSize * 2;
    tester.view.devicePixelRatio = 2;
    tester.view.padding = padding;
    addTearDown(tester.view.reset);

    final base = brightness == Brightness.dark
        ? AppTheme.dark()
        : AppTheme.light();
    final theme = base.copyWith(
      platform: TargetPlatform.iOS,
      textTheme: base.textTheme.apply(fontFamily: 'PreviewCJK'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_FakeSessionController.new),
          overviewProvider.overrideWith(_FakeOverviewController.new),
          overviewInsightProvider.overrideWith((ref, arg) async => null),
          greetingNowProvider.overrideWithValue(
            () => DateTime(2026, 12, 5, 23, 30),
          ),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          // 直接渲染生产用的 FragmentProgram 背景，golden 即真实着色器输出。
          home: LifeOSLiquidBackground(
            brightness: brightness,
            // golden 固定相位，避免 30s 呼吸动画带来 1/255 的抖动差异。
            motionIntensity: 0,
            child: LiquidGlassHost(
              child: AppFrame(
                section: AppSection.overview,
                title: '概览',
                subtitle: '家庭健康与日常记录',
                actions: const [
                  FrameAction(
                    tooltip: '编辑数据',
                    icon: Icons.edit_note_rounded,
                    onPressed: _noop,
                  ),
                  FrameAction(
                    tooltip: '刷新',
                    icon: Icons.refresh_rounded,
                    onPressed: _noop,
                  ),
                ],
                child: IosOverviewScreen(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 16));

    expect(tester.takeException(), isNull);
  }

  goldenTest('iOS 概览页预览', (tester) async {
    await pumpPreview(
      tester,
      logicalSize: const Size(393, 852),
      brightness: Brightness.light,
      padding: const FakeViewPadding(top: 118, bottom: 68),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/ios_overview.png'),
    );
  });

  goldenTest('iOS 概览页 320pt 预览', (tester) async {
    await pumpPreview(
      tester,
      logicalSize: const Size(320, 568),
      brightness: Brightness.light,
      padding: const FakeViewPadding(top: 40),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/ios_overview_320.png'),
    );
  });

  goldenTest('iOS 概览页深色预览', (tester) async {
    await pumpPreview(
      tester,
      logicalSize: const Size(393, 852),
      brightness: Brightness.dark,
      padding: const FakeViewPadding(top: 118, bottom: 68),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/ios_overview_dark.png'),
    );
  });

  goldenTest('iOS Today 长按明细卡片预览', (tester) async {
    await pumpPreview(
      tester,
      logicalSize: const Size(393, 852),
      brightness: Brightness.light,
      padding: const FakeViewPadding(top: 118, bottom: 68),
    );
    await tester.longPress(find.text('Today'));
    await tester.pumpAndSettle();

    expect(find.text('今日需要'), findsOneWidget);
    expect(find.text('活动目标'), findsWidgets);
    expect(find.text('基础代谢'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/ios_energy_sheet.png'),
    );
  });

  testWidgets('液态背景跟随触控与滚动，不打断页面手势', (tester) async {
    tester.view.physicalSize = const Size(786, 1704);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: LifeOSLiquidBackground(
          brightness: Brightness.light,
          child: ListView.builder(
            itemCount: 40,
            itemBuilder: (context, index) =>
                SizedBox(height: 80, child: Text('row $index')),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // 滚动由内部 NotificationListener 接管，列表本身照常移动。
    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    // 按下-移动-抬手走完整的 1.2s 归位动画，不应抛异常。
    final gesture = await tester.startGesture(const Offset(160, 300));
    await tester.pump(const Duration(milliseconds: 60));
    await gesture.moveBy(const Offset(24, 18));
    await tester.pump(const Duration(milliseconds: 60));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 1300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('呼吸相位持续驱动着色器画面', (tester) async {
    tester.view.physicalSize = const Size(300, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: key,
          child: const LifeOSLiquidBackground(
            brightness: Brightness.light,
            child: SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    final first = await _asyncSnapshot(tester, key);

    // 走到 1/4 个循环（7.5s），域扭曲漂移应产生可见的通道变化。
    await tester.pump(const Duration(milliseconds: 7500));
    final second = await _asyncSnapshot(tester, key);

    var changed = 0;
    for (var i = 0; i < first.lengthInBytes; i += 4) {
      final diff =
          (first.getUint8(i) - second.getUint8(i)).abs() +
          (first.getUint8(i + 1) - second.getUint8(i + 1)).abs() +
          (first.getUint8(i + 2) - second.getUint8(i + 2)).abs();
      if (diff > 0) changed++;
    }
    expect(changed, greaterThan(200));
  });
}
