import 'device_probe.dart';
import 'fit_models.dart';

/// 确定性评估：所有结论都来自本机探测 + 下面这份能力表。
///
/// AI 只负责把这份结果讲清楚，不参与打分，避免模型编造设备能力。
FitAssessment evaluateFit(DeviceProbe probe, FitAnswers answers) {
  final findings = <FitFinding>[];
  final steps = <String>[];
  final paths = <FitPath>[];

  var score = 100;
  var effortMin = 0;
  var effortMax = 1;
  var confidence = probe.nativeAvailable ? 'high' : 'medium';

  void add(FindingLevel level, String title, String detail, {int penalty = 0}) {
    findings.add(FitFinding(level, title, detail));
    score -= penalty;
  }

  void step(String text) {
    if (!steps.contains(text)) steps.add(text);
  }

  // ---- 平台层事实 ----
  if (probe.isAndroid) {
    if (probe.playServices == false) {
      add(
        FindingLevel.info,
        '没有 Google Play 服务',
        '不影响荣耀、华为、小米自家的健康通道；只有 Health Connect 依赖它。',
      );
    }
    if (probe.healthConnect == true) {
      add(
        FindingLevel.good,
        'Health Connect 可用',
        '可以作为统一入口，读取其它写入健康库的 App 数据。',
      );
    } else if (probe.healthConnect == false) {
      add(
        FindingLevel.info,
        '未检测到 Health Connect',
        '国行系统常见。它不能作为主入口，但厂商通道仍然可用。',
      );
    }
    if (probe.bluetooth == false) {
      add(FindingLevel.warn, '蓝牙不可用', '蓝牙关闭或没有权限时，标准蓝牙设备无法连接。', penalty: 10);
    }
  } else if (probe.isIOS) {
    add(
      FindingLevel.good,
      'Marrow 云同步可用',
      '苹果健康由 Marrow 按计划推送到 LifeOS，App 不再申请 HealthKit 权限。',
    );
  } else if (probe.isWindows) {
    add(
      FindingLevel.info,
      'Windows 是展示端',
      '电脑本身不产生健康数据。这里评估的是手机或手表的方案，采集仍由手机完成。',
    );
    if (confidence == 'high') confidence = 'medium';
  }

  final needsPairedDevice = const {
    FitVendor.honor,
    FitVendor.huawei,
    FitVendor.xiaomi,
    FitVendor.apple,
  }.contains(answers.vendor);
  if (needsPairedDevice && answers.pairedToPhone == false) {
    add(
      FindingLevel.warn,
      '设备还没绑定到这台手机',
      '先在厂商健康 App 里完成绑定，否则手机上拿不到数据。',
      penalty: 8,
    );
    step('在厂商健康 App 里完成设备绑定');
  }

  // ---- 按接入对象评估 ----
  switch (answers.vendor) {
    case FitVendor.honor:
      {
        paths.addAll([
          const FitPath(
            name: '荣耀 Health Kit',
            status: PathStatus.available,
            detail: '历史查询加实时订阅，荣耀手机上的首选通道',
          ),
          FitPath(
            name: 'Health Connect',
            status: probe.healthConnect == true
                ? PathStatus.conditional
                : PathStatus.blocked,
            detail: probe.healthConnect == true
                ? '可作为统一入口，但数据取决于谁写入健康库'
                : '本机没有检测到 Health Connect',
          ),
        ]);
        effortMin = 4;
        effortMax = 8;
        if (probe.honorHealth == false) {
          add(
            FindingLevel.warn,
            '未检测到荣耀运动健康',
            '先安装并在其中绑定设备，Health Kit 才有数据可读。',
            penalty: 12,
          );
          step('安装「荣耀运动健康」，完成手表/手环绑定');
        } else if (probe.honorHealth == null && probe.isAndroid) {
          add(FindingLevel.info, '荣耀运动健康状态未知', '在手机上重新检测一次，或直接打开 App 确认已绑定设备。');
        }
        if (answers.latency == FitLatency.realtime) {
          add(
            FindingLevel.good,
            '支持秒级订阅',
            '荣耀 Health Kit 对心率和步数提供实时订阅，这是它比其它安卓通道强的地方。',
          );
        }
        final honorGap = answers.metrics
            .where((m) => !_honorMetrics.contains(m))
            .toList();
        if (honorGap.isNotEmpty) {
          add(
            FindingLevel.warn,
            '部分指标依赖设备型号',
            '${honorGap.map((m) => m.label).join('、')} 需要对应荣耀设备支持，手机本身不产生这些数据。',
            penalty: 6,
          );
        }
        step('注册荣耀开发者账号，创建应用并申请 Health Kit 权限');
        step('绑定包名与签名，配置隐私政策里的健康数据说明');
        step('实现历史查询与实时订阅，真机验证后台存活');
        if (probe.isAndroid && !_isHonorPhone(probe)) {
          add(
            FindingLevel.info,
            '当前不是荣耀手机',
            '荣耀 Health Kit 主要面向荣耀设备，换机后需要重新验证。',
          );
        }
        break;
      }
    case FitVendor.huawei:
      {
        if (probe.isIOS) {
          paths.addAll(const [
            FitPath(
              name: 'Marrow 云同步',
              status: PathStatus.available,
              detail: '华为运动健康写入苹果健康后，由 Marrow 同步到 LifeOS',
            ),
            FitPath(
              name: '手动录入',
              status: PathStatus.available,
              detail: 'Marrow 没覆盖到的指标用这里补',
            ),
          ]);
          effortMin = 1;
          effortMax = 3;
          add(
            FindingLevel.info,
            '走苹果健康 + Marrow 中转',
            '在华为运动健康里开启“同步到苹果健康”，Marrow 会按计划把日汇总推到 LifeOS；不是所有数据项都能中转。',
          );
          if (answers.latency == FitLatency.realtime) {
            add(
              FindingLevel.warn,
              '后台不能保证秒级',
              'iOS 后台投递由系统调度，App 在前台时可以实时刷新。',
              penalty: 15,
            );
          }
          break;
        }
        paths.add(
          FitPath(
            name: '华为 Health Kit',
            status: answers.entity == EntityStatus.yes
                ? PathStatus.conditional
                : PathStatus.blocked,
            detail: answers.entity == EntityStatus.yes
                ? '需要企业资质、应用审核和 HMS 环境'
                : '高阶数据只对企业开发者开放',
          ),
        );
        paths.add(
          FitPath(
            name: probe.healthConnect == true ? 'Health Connect' : '手动录入 / 导出',
            status: probe.healthConnect == true
                ? PathStatus.conditional
                : PathStatus.available,
            detail: probe.healthConnect == true
                ? '前提是华为运动健康主动写入健康库'
                : '不依赖任何审批，但需要人工维护',
          ),
        );
        effortMin = 6;
        effortMax = 12;
        if (answers.entity != EntityStatus.yes) {
          add(
            FindingLevel.blocker,
            '华为高阶数据需要企业资质',
            '睡眠、血氧、血压等数据目前只对企业开发者开放，个人账号拿不到。',
            penalty: answers.entity == EntityStatus.no ? 45 : 20,
          );
          step('用企业主体注册华为开发者账号，申请 Health Kit 高阶权限');
          step('资质下来之前，用华为运动健康导出或手动录入兜底');
        }
        if (answers.latency == FitLatency.realtime) {
          add(
            FindingLevel.warn,
            '华为通道达不到秒级',
            '数据先到运动健康云，再同步给第三方，通常是分钟级到小时级。',
            penalty: 15,
          );
        }
        if (probe.huaweiHealth == false) {
          add(
            FindingLevel.warn,
            '未检测到华为运动健康',
            '非华为手机需要安装它，部分能力还依赖 HMS Core。',
            penalty: 10,
          );
          step('安装「华为运动健康」并完成设备绑定');
        }
        if (probe.isAndroid && !_isHuaweiPhone(probe)) {
          add(
            FindingLevel.info,
            '跨生态使用',
            '在荣耀手机上用华为运动健康属于跨品牌组合，蓝牙和账号体系都要真机验证。',
            penalty: 5,
          );
        }
        break;
      }
    case FitVendor.xiaomi:
      {
        if (probe.isIOS) {
          paths.addAll(const [
            FitPath(
              name: 'Marrow 云同步',
              status: PathStatus.available,
              detail: '小米运动健康写入苹果健康后，由 Marrow 同步到 LifeOS',
            ),
            FitPath(
              name: '手动录入',
              status: PathStatus.available,
              detail: 'Marrow 没覆盖到的指标用这里补',
            ),
          ]);
          effortMin = 1;
          effortMax = 3;
          add(
            FindingLevel.info,
            '走苹果健康 + Marrow 中转',
            '在小米运动健康里开启健康数据同步，Marrow 会按计划把日汇总推到 LifeOS；支持范围以 App 为准。',
          );
          break;
        }
        paths.add(
          FitPath(
            name: '小米运动健康数据服务',
            status: PathStatus.conditional,
            detail: '需要申请，跨品牌手机上的可用性没有公开保证',
          ),
        );
        paths.add(
          const FitPath(
            name: '手动录入',
            status: PathStatus.available,
            detail: '先保证数据不断档',
          ),
        );
        effortMin = 5;
        effortMax = 10;
        if (probe.isAndroid && !_isXiaomiPhone(probe)) {
          add(
            FindingLevel.warn,
            '跨品牌读取没有公开保证',
            '小米的数据服务主要面向小米和 HyperOS 设备，荣耀手机上能否读取必须实测。',
            penalty: 15,
          );
          step('在一台小米手机上对照验证，确认接口在跨品牌场景是否返回数据');
        }
        if (probe.xiaomiHealth == false) {
          add(
            FindingLevel.warn,
            '未检测到小米运动健康',
            '先安装并绑定设备，否则手机上没有可读的数据源。',
            penalty: 10,
          );
          step('安装「小米运动健康」，完成手环绑定');
        }
        if (answers.entity != EntityStatus.yes) {
          add(
            FindingLevel.warn,
            '需要提交数据服务申请',
            '个人开发者能否通过取决于具体接口，先按“可能拿不到”做计划。',
            penalty: 8,
          );
        }
        if (answers.latency == FitLatency.realtime) {
          add(
            FindingLevel.warn,
            '实时性有限',
            '手环数据先到手机 App，再同步给我们，通常做不到秒级。',
            penalty: 8,
          );
        }
        break;
      }
    case FitVendor.apple:
      {
        if (!probe.isIOS) {
          paths.add(
            const FitPath(
              name: 'Marrow 云同步',
              status: PathStatus.available,
              detail: 'iPhone 上的 Marrow 读苹果健康后推送到 LifeOS，其它平台直接展示',
            ),
          );
          paths.add(
            const FitPath(
              name: '手动录入',
              status: PathStatus.available,
              detail: '补充 Marrow 没有的指标',
            ),
          );
          effortMin = 0;
          effortMax = 2;
          add(
            FindingLevel.good,
            'Apple Watch 数据由云端中转',
            'iPhone 上的 Marrow 负责读取苹果健康并推送，Windows 和 Android 端只负责展示，无需本机读取。',
          );
          step('在 iPhone 的 Marrow 里开启 Automations 推送到 LifeOS');
          break;
        }
        paths.add(
          const FitPath(
            name: 'Marrow 云同步',
            status: PathStatus.available,
            detail: '由 Marrow 读取苹果健康并推送，覆盖步数、心率、睡眠和运动',
          ),
        );
        effortMin = 0;
        effortMax = 2;
        if (answers.latency == FitLatency.realtime) {
          add(
            FindingLevel.warn,
            '云同步不是秒级',
            'Marrow 按计划推送日汇总，通常落后几分钟到几小时；实时心率仍需手动补录。',
            penalty: 12,
          );
        }
        step('在 Marrow 里确认 Automations 指向 LifeOS');
        step('在 LifeOS 数据来源页确认今天已有同步数据');
        break;
      }
    case FitVendor.ble:
      {
        paths.add(
          const FitPath(
            name: '标准 BLE 直连',
            status: PathStatus.available,
            detail: '心率带、血氧仪、血压计、体重秤等标准 GATT 设备',
          ),
        );
        paths.add(
          const FitPath(
            name: '手动录入',
            status: PathStatus.available,
            detail: '设备不支持时的兜底',
          ),
        );
        effortMin = 4;
        effortMax = 8;
        if (probe.bluetooth == false) {
          add(
            FindingLevel.blocker,
            '蓝牙不可用',
            '没有蓝牙权限或硬件不可用时，无法直连设备。平台层已经计入这一限制。',
          );
        }
        final needsBandProtocol = answers.metrics.any(
          (m) => const {
            FitMetric.steps,
            FitMetric.sleep,
            FitMetric.workout,
          }.contains(m),
        );
        if (needsBandProtocol) {
          add(
            FindingLevel.warn,
            '手环类数据协议不统一',
            '标准 GATT 只保证通用服务；步数、睡眠、运动记录各家私有协议不同。',
            penalty: 12,
          );
        }
        add(
          FindingLevel.info,
          '只支持标准 GATT 设备',
          '小米、华为手环的私有协议不在支持范围，固件升级后也可能失效。',
        );
        if (answers.latency == FitLatency.realtime) {
          add(FindingLevel.good, '连接期间可以实时', '前台服务保持连接时能做到秒级，断开后只能靠缓存补传。');
        }
        step('确认设备公开了标准 GATT 服务，而不是厂商私有协议');
        step('实现前台服务保持连接，并处理断连重连');
        break;
      }
    case FitVendor.phoneOnly:
      {
        paths.add(
          FitPath(
            name: probe.healthConnect == true ? 'Health Connect' : '手机传感器',
            status: PathStatus.available,
            detail: probe.healthConnect == true
                ? '系统健康库汇总手机与第三方数据'
                : '直接读取系统计步能力',
          ),
        );
        paths.add(
          const FitPath(
            name: '手动录入',
            status: PathStatus.available,
            detail: '补充手机拿不到的指标',
          ),
        );
        effortMin = 1;
        effortMax = 3;
        add(
          FindingLevel.info,
          '手机自身只产生有限指标',
          '步数、距离估算、活动消耗和运动分钟可以；心率和血氧必须外接设备，'
              '睡眠只能粗略估算或读取健康库里已有的记录。',
        );
        final sensorGap = answers.metrics
            .where((m) => !_phoneMetrics.contains(m))
            .toList();
        if (sensorGap.isNotEmpty) {
          add(
            FindingLevel.warn,
            '这些指标手机读不到',
            '${sensorGap.map((m) => m.label).join('、')} 必须靠手表、手环或手动录入。',
            penalty: 25,
          );
        }
        if (probe.isAndroid && probe.healthConnect == false) {
          add(
            FindingLevel.info,
            '不依赖 Health Connect',
            'LifeOS 直接读取系统计步传感器；没有 Google 服务也能采集基础活动数据。',
          );
        }
        break;
      }
    case FitVendor.unknown:
      {
        confidence = 'low';
        paths.add(
          const FitPath(
            name: '待确认',
            status: PathStatus.conditional,
            detail: '确定品牌和型号后才能给出具体通道',
          ),
        );
        paths.add(
          const FitPath(
            name: '手动录入',
            status: PathStatus.available,
            detail: '任何情况下都能用',
          ),
        );
        effortMin = 0;
        effortMax = 1;
        add(
          FindingLevel.warn,
          '型号还没确定',
          '先确定品牌和型号，评估才能落到具体 SDK 和权限上。',
          penalty: 25,
        );
        step('在“关于手机”里确认型号，或拍下设备背面型号');
        break;
      }
  }

  if (answers.metrics.isEmpty) {
    add(FindingLevel.warn, '还没选要采集的指标', '指标决定权限申请范围，也决定哪条通道可行。', penalty: 5);
    step('先勾选最少需要的一组指标');
  }

  score = score.clamp(5, 100);
  final verdict = score >= 80
      ? FitVerdict.ready
      : score >= 55
      ? FitVerdict.conditional
      : FitVerdict.blocked;

  final primary = answers.vendor == FitVendor.unknown
      ? '待确认'
      : _firstByStatus(paths, PathStatus.available) ??
            _firstByStatus(paths, PathStatus.conditional) ??
            '手动录入';
  var fallback =
      _firstByStatus(paths, PathStatus.available, skip: primary) ?? '暂无其它通道';

  final issues = findings
      .where(
        (f) => f.level == FindingLevel.warn || f.level == FindingLevel.blocker,
      )
      .length;
  final headline = answers.vendor == FitVendor.unknown
      ? '先确认型号，再决定走哪条通道'
      : switch (verdict) {
          FitVerdict.ready => '${answers.vendor.label}可以直接接，先做最小验证',
          FitVerdict.conditional =>
            issues == 0 ? '能接，先做最小验证' : '能接，但有 $issues 个风险要先处理',
          FitVerdict.blocked => '当前条件下不建议直接投入，先换通道或补资质',
        };

  if (steps.isEmpty) {
    steps.add('按推荐通道做一次真机连通性验证');
  }

  return FitAssessment(
    score: score,
    verdict: verdict,
    headline: headline,
    primaryPath: primary,
    fallbackPath: fallback,
    paths: paths,
    findings: findings,
    nextSteps: steps,
    effortDaysMin: effortMin,
    effortDaysMax: effortMax,
    confidence: confidence,
  );
}

final Set<FitMetric> _honorMetrics = {
  FitMetric.steps,
  FitMetric.heartRate,
  FitMetric.sleep,
  FitMetric.spo2,
  FitMetric.stress,
  FitMetric.calories,
  FitMetric.workout,
  FitMetric.weight,
};

final Set<FitMetric> _phoneMetrics = {
  FitMetric.steps,
  FitMetric.calories,
  FitMetric.workout,
};

String? _firstByStatus(List<FitPath> paths, PathStatus status, {String? skip}) {
  for (final path in paths) {
    if (path.status != status) continue;
    if (skip != null && path.name == skip) continue;
    return path.name;
  }
  return null;
}

bool _isHonorPhone(DeviceProbe probe) {
  final m = probe.manufacturer.toLowerCase();
  return m.contains('honor') || m.contains('hihonor');
}

bool _isHuaweiPhone(DeviceProbe probe) {
  return probe.manufacturer.toLowerCase().contains('huawei');
}

bool _isXiaomiPhone(DeviceProbe probe) {
  final m = probe.manufacturer.toLowerCase();
  return m.contains('xiaomi') || m.contains('redmi') || m.contains('poco');
}
