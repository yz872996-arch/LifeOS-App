import 'package:cupertino_ui/cupertino_ui.dart';

/// iOS 页面统一使用的 Cupertino/SF 风格图标。
///
/// 业务代码不再直接散落 Material 图标，后续替换成原生 SF Symbol 时只需要
/// 改这一处映射。
abstract final class LifeIcons {
  static const overview = CupertinoIcons.house_fill;
  static const totals = CupertinoIcons.chart_bar_fill;
  static const ledger = CupertinoIcons.list_bullet_below_rectangle;
  static const discover = CupertinoIcons.compass_fill;
  static const settings = CupertinoIcons.slider_horizontal_3;

  static const refresh = CupertinoIcons.arrow_clockwise;
  static const edit = CupertinoIcons.pencil;
  static const close = CupertinoIcons.xmark;
  static const chevronRight = CupertinoIcons.chevron_right;
  static const back = CupertinoIcons.chevron_left;

  static const intake = CupertinoIcons.cart_fill;
  static const activeBurn = CupertinoIcons.flame_fill;
  static const totalBurn = CupertinoIcons.bolt_fill;
  static const steps = CupertinoIcons.speedometer;
  static const exercise = CupertinoIcons.stopwatch_fill;
  static const basal = CupertinoIcons.heart_fill;
  static const target = CupertinoIcons.flag_fill;
  static const calendar = CupertinoIcons.calendar;
  static const wallet = CupertinoIcons.money_dollar_circle;
  static const warning = CupertinoIcons.exclamationmark_triangle_fill;
  static const heartRate = CupertinoIcons.heart_fill;
  static const stress = CupertinoIcons.waveform_path_ecg;
  static const sleep = CupertinoIcons.bed_double_fill;
  static const advice = CupertinoIcons.sparkles;
  static const offline = CupertinoIcons.wifi_slash;
  static const cloudOffline = CupertinoIcons.cloud;
  static const water = CupertinoIcons.drop_fill;
  static const weight = CupertinoIcons.gauge;
  static const distance = CupertinoIcons.location;
  static const flights = CupertinoIcons.arrow_up_right;
  static const stand = CupertinoIcons.person_fill;
  static const spend = CupertinoIcons.money_yen_circle;
  static const more = CupertinoIcons.ellipsis;
  static const report = CupertinoIcons.doc_text;

  static IconData metric(String key) => switch (key) {
    'intake' => intake,
    'active_kcal' => activeBurn,
    'exercise_min' => exercise,
    'steps' => steps,
    'resting_hr' || 'avg_hr' || 'heart_rate' || 'hr' => heartRate,
    'hrv' || 'stress' => stress,
    'weight_kg' => weight,
    'sleep_hours' => sleep,
    'distance_km' => distance,
    'flights' => flights,
    'stand_hours' => stand,
    'water' || 'water_ml' => water,
    'spend' => spend,
    _ => CupertinoIcons.chart_bar,
  };
}
