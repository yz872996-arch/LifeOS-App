import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/core/theme/app_theme.dart';
import 'package:lifeos_app/core/ui/detail_scaffold.dart';
import 'package:lifeos_app/features/dashboard/presentation/metric_detail_screen.dart';
import 'package:material_ui/material_ui.dart';

final _today = DateTime(2026, 12, 3);

Widget _app(MetricDetailScreen screen) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: Material(color: Colors.transparent, child: screen),
  );
}

List<MetricPoint> _week() => [
  for (var i = 6; i >= 0; i--)
    MetricPoint(
      day: _today.subtract(Duration(days: i)),
      value: 1200 + i * 40,
    ),
];

void main() {
  testWidgets('趋势未返回时先显示当前值、骨架和明确文案', (tester) async {
    final request = MetricRequest(MetricKind.steps, _today);
    final pending = Completer<List<MetricPoint>>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          metricSeriesProvider(request).overrideWith((ref) => pending.future),
        ],
        child: _app(
          MetricDetailScreen(
            kind: MetricKind.steps,
            day: _today,
            initialValue: 4321,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('正在读取近 7 天数据…'), findsOneWidget);
    expect(find.text('AI 正在准备解析…'), findsOneWidget);
    expect(find.text(MetricKind.steps.format(4321)), findsOneWidget);
  });

  testWidgets('趋势返回后 AI 仍在分析时先展示本地结论', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final request = MetricRequest(MetricKind.steps, _today);
    final aiPending = Completer<MetricAnalysis?>();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          metricSeriesProvider(request).overrideWith((ref) async => _week()),
          metricInsightProvider(request)
              .overrideWith((ref) => aiPending.future),
        ],
        child: _app(MetricDetailScreen(kind: MetricKind.steps, day: _today)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.text('近 7 天'), findsOneWidget);
    expect(find.text('AI 正在分析 · 本地结论已可查看'), findsOneWidget);
  });

  testWidgets('AI 失败时显示本地分析，并允许立即重新分析', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final request = MetricRequest(MetricKind.steps, _today);
    var calls = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          metricSeriesProvider(request).overrideWith((ref) async => _week()),
          metricInsightProvider(request).overrideWith((ref) async {
            calls++;
            return null;
          }),
        ],
        child: _app(MetricDetailScreen(kind: MetricKind.steps, day: _today)),
      ),
    );
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(find.text('本地分析'), findsOneWidget);
    expect(find.text('重新分析'), findsOneWidget);

    await tester.tap(find.text('重新分析'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(calls, 2);
  });

  testWidgets('部分日期缺失时用 — 代替假 0，并说明缺失天数', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final request = MetricRequest(MetricKind.steps, _today);
    final points = [
      for (var i = 6; i >= 0; i--)
        MetricPoint(
          day: _today.subtract(Duration(days: i)),
          value: i.isEven ? null : 500.0 + i,
        ),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          metricSeriesProvider(request).overrideWith((ref) async => points),
          metricInsightProvider(request).overrideWith((ref) async => null),
        ],
        child: _app(MetricDetailScreen(kind: MetricKind.steps, day: _today)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('近 7 天'), findsOneWidget);
    expect(find.textContaining('4 天没有数据'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('详情页自带不透明底色，转场不会透出上一页', (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final request = MetricRequest(MetricKind.steps, _today);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          metricSeriesProvider(request).overrideWith((ref) async => const []),
          metricInsightProvider(request).overrideWith((ref) async => null),
        ],
        child: _app(MetricDetailScreen(kind: MetricKind.steps, day: _today)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(DetailBackdrop), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('iOS 详情同时保留卡片飞行和右滑返回', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final request = MetricRequest(MetricKind.steps, _today);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          metricSeriesProvider(request).overrideWith((ref) async => _week()),
          metricInsightProvider(request).overrideWith((ref) async => null),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => openMetricDetail(
                    context,
                    MetricKind.steps,
                    day: _today,
                    initialValue: 4321,
                    fromRect: const Rect.fromLTWH(20, 240, 350, 180),
                  ),
                  child: const Text('打开详情'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开详情'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final flight = find.byKey(const ValueKey('metric-flight-card'));
    expect(flight, findsOneWidget);
    expect(
      find.descendant(of: flight, matching: find.byType(Material)),
      findsWidgets,
    );
    final flightLabel = find.descendant(of: flight, matching: find.text('步数'));
    final effectiveStyle = DefaultTextStyle.of(tester.element(flightLabel))
        .style;
    expect(effectiveStyle.color, isNot(const Color(0xD0FF0000)));
    expect(effectiveStyle.fontSize, isNot(48));
    final label = tester.widget<Text>(flightLabel);
    expect(label.style?.color, AppTheme.light().textTheme.bodyMedium?.color);

    await tester.pump(const Duration(milliseconds: 520));
    final detail = find.byType(MetricDetailScreen);
    expect(detail, findsOneWidget);
    final route = ModalRoute.of(tester.element(detail))!;
    expect(route is PageRoute<void>, isTrue);
    expect((route as PageRoute<void>).popGestureEnabled, isTrue);
    expect(tester.takeException(), isNull);
  });
}
