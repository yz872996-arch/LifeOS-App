import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/first_run.dart';

final welcomeDoneProvider = NotifierProvider<WelcomeDoneController, bool>(
  WelcomeDoneController.new,
);

class WelcomeDoneController extends Notifier<bool> {
  WelcomeDoneController({this.initial});

  /// 测试时直接指定初始值。
  final bool? initial;

  @override
  bool build() => initial ?? ref.watch(welcomeDoneInitialProvider);

  Future<void> complete() async {
    if (state) return;
    state = true;
    await ref.read(firstRunStoreProvider).markWelcomeDone();
  }
}
