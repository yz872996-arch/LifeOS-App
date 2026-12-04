import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:lifeos_app/app/app.dart';
import 'package:lifeos_app/core/auth/token_store.dart';
import 'package:lifeos_app/features/onboarding/application/welcome_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app({bool? welcomed}) {
  final store = TokenStore(
    FlutterSecureKeyValueStore(const FlutterSecureStorage()),
  );
  return ProviderScope(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      if (welcomed != null)
        welcomeDoneProvider.overrideWith(
          () => WelcomeDoneController(initial: welcomed),
        ),
    ],
    child: const LifeOsApp(),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('lifeos/device_probe'),
          (call) async => {
            'platform': 'android',
            'manufacturer': 'HONOR',
            'model': 'AMP-AN00',
            'os_version': 'Android 16',
            'sdk_int': 36,
            'play_services': false,
            'health_connect': false,
            'honor_health': true,
            'huawei_health': false,
            'xiaomi_health': false,
            'bluetooth': true,
            'native': true,
          },
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('lifeos/device_probe'),
          null,
        );
  });

  testWidgets('首次启动先自动检测设备', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('先看看这台设备能做什么'), findsOneWidget);
    expect(find.text('登录或注册'), findsOneWidget);
    expect(find.text('连接你的 LifeOS'), findsNothing);
  });

  testWidgets('看完检测结果再进入登录页', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('登录或注册'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    expect(find.text('欢迎回来'), findsOneWidget);
    expect(find.text('登录账号'), findsOneWidget);
    expect(find.text('注册'), findsOneWidget);
  });

  testWidgets('已看过检测的老用户直接进入登录页', (tester) async {
    await tester.pumpWidget(_app(welcomed: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    expect(find.text('欢迎回来'), findsOneWidget);
    expect(find.text('先看看这台设备能做什么'), findsNothing);
  });

  testWidgets('窄屏和放大字体下登录页不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    await tester.pumpWidget(_app(welcomed: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    expect(find.text('欢迎回来'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('修改服务器地址后弹窗退场不会触发框架断言', (tester) async {
    await tester.pumpWidget(_app(welcomed: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));

    await tester.tap(find.byTooltip('修改服务器地址'));
    await tester.pumpAndSettle();
    expect(find.text('服务器地址'), findsOneWidget);

    await tester.enterText(
      find.byType(EditableText).last,
      'http://10.0.2.2:8130',
    );
    await tester.tap(find.text('保存'));
    // The dialog is still running its exit transition when showDialog returns.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(find.text('确认服务器'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });
}
