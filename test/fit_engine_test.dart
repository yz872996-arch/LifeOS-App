import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/sources/domain/device_probe.dart';
import 'package:lifeos_app/features/sources/domain/fit_engine.dart';
import 'package:lifeos_app/features/sources/domain/fit_models.dart';

DeviceProbe honorPhone({
  bool? honorHealth = true,
  bool? healthConnect = false,
  bool? playServices = false,
  bool bluetooth = true,
}) {
  return DeviceProbe(
    platform: 'android',
    manufacturer: 'HONOR',
    model: 'AMP-AN00',
    osVersion: 'Android 16',
    sdkInt: 36,
    playServices: playServices,
    healthConnect: healthConnect,
    honorHealth: honorHealth,
    huaweiHealth: false,
    xiaomiHealth: false,
    bluetooth: bluetooth,
    nativeAvailable: true,
  );
}

void main() {
  test('荣耀设备走 Health Kit，可直接接入', () {
    final result = evaluateFit(
      honorPhone(),
      const FitAnswers(
        vendor: FitVendor.honor,
        metrics: {FitMetric.steps, FitMetric.heartRate},
        latency: FitLatency.realtime,
      ),
    );

    expect(result.verdict, FitVerdict.ready);
    expect(result.primaryPath, '荣耀 Health Kit');
    expect(result.score, greaterThanOrEqualTo(80));
    expect(
      result.findings.any((f) => f.level == FindingLevel.blocker),
      isFalse,
    );
  });

  test('华为高阶数据没有企业资质时判为暂不可行', () {
    final result = evaluateFit(
      honorPhone(),
      const FitAnswers(
        vendor: FitVendor.huawei,
        entity: EntityStatus.no,
        metrics: {FitMetric.sleep, FitMetric.spo2},
        latency: FitLatency.realtime,
      ),
    );

    expect(result.verdict, FitVerdict.blocked);
    expect(
      result.findings.any(
        (f) => f.level == FindingLevel.blocker && f.title.contains('企业资质'),
      ),
      isTrue,
    );
  });

  test('非小米手机接小米设备需要真机实测', () {
    final result = evaluateFit(
      honorPhone(),
      const FitAnswers(
        vendor: FitVendor.xiaomi,
        entity: EntityStatus.unknown,
        metrics: {FitMetric.steps, FitMetric.sleep},
        latency: FitLatency.nearRealtime,
      ),
    );

    expect(result.verdict, FitVerdict.conditional);
    expect(result.findings.any((f) => f.title.contains('跨品牌')), isTrue);
  });

  test('Apple Watch 数据在 Windows 上走 Marrow 云同步', () {
    final result = evaluateFit(
      const DeviceProbe(
        platform: 'windows',
        manufacturer: 'Microsoft',
        model: 'PC',
        osVersion: 'Windows 11',
        nativeAvailable: false,
      ),
      const FitAnswers(vendor: FitVendor.apple),
    );

    expect(result.verdict, FitVerdict.ready);
    expect(result.primaryPath, 'Marrow 云同步');
  });

  test('iPhone 上走 Marrow 云同步，实时仍要降级', () {
    final result = evaluateFit(
      const DeviceProbe(
        platform: 'ios',
        manufacturer: 'Apple',
        model: 'iPhone',
        osVersion: 'iOS 19',
        nativeAvailable: true,
      ),
      const FitAnswers(vendor: FitVendor.apple, latency: FitLatency.realtime),
    );

    expect(result.verdict, FitVerdict.ready);
    expect(result.primaryPath, 'Marrow 云同步');
    expect(result.findings.any((f) => f.title.contains('秒级')), isTrue);
  });

  test('型号未确定时置信度低且不直接下结论', () {
    final result = evaluateFit(
      honorPhone(),
      const FitAnswers(vendor: FitVendor.unknown),
    );

    expect(result.confidence, 'low');
    expect(result.verdict, FitVerdict.conditional);
    expect(result.primaryPath, '待确认');
    expect(result.fallbackPath, isNot(result.primaryPath));
  });

  test('设备没绑定时提醒先绑定', () {
    final result = evaluateFit(
      honorPhone(),
      const FitAnswers(vendor: FitVendor.honor, pairedToPhone: false),
    );

    expect(result.findings.any((f) => f.title.contains('还没绑定')), isTrue);
  });

  test('只用手机读不到心率和睡眠', () {
    final result = evaluateFit(
      honorPhone(),
      const FitAnswers(
        vendor: FitVendor.phoneOnly,
        metrics: {FitMetric.steps, FitMetric.sleep},
      ),
    );

    expect(result.verdict, FitVerdict.conditional);
    expect(result.findings.any((f) => f.title.contains('手机读不到')), isTrue);
  });

  test('标准蓝牙设备连接期间可实时', () {
    final result = evaluateFit(
      honorPhone(),
      const FitAnswers(
        vendor: FitVendor.ble,
        metrics: {FitMetric.heartRate, FitMetric.spo2},
        latency: FitLatency.realtime,
      ),
    );

    expect(result.verdict, FitVerdict.ready);
    expect(result.primaryPath, '标准 BLE 直连');
  });
}
