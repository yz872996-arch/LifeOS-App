import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/session_lease.dart';
import '../../../core/auth/token_store.dart';
import '../data/fit_repository.dart';
import '../data/probe_service.dart';
import '../domain/device_probe.dart';
import '../domain/fit_engine.dart';
import '../domain/fit_models.dart';

final probeServiceProvider = Provider<ProbeService>(
  (ref) => const ProbeService(),
);

final sourcesProvider = AsyncNotifierProvider<SourcesController, SourcesState>(
  SourcesController.new,
);

class SourcesState {
  const SourcesState({
    required this.probe,
    required this.answers,
    required this.assessment,
    this.ai,
    this.aiLoading = false,
    this.aiNotice,
  });

  final DeviceProbe probe;
  final FitAnswers answers;
  final FitAssessment assessment;
  final AiNarrative? ai;
  final bool aiLoading;
  final String? aiNotice;

  SourcesState copyWith({
    DeviceProbe? probe,
    FitAnswers? answers,
    FitAssessment? assessment,
    AiNarrative? ai,
    bool? aiLoading,
    String? aiNotice,
    bool clearAi = false,
    bool clearNotice = false,
  }) {
    return SourcesState(
      probe: probe ?? this.probe,
      answers: answers ?? this.answers,
      assessment: assessment ?? this.assessment,
      ai: clearAi ? null : (ai ?? this.ai),
      aiLoading: aiLoading ?? this.aiLoading,
      aiNotice: clearNotice ? null : (aiNotice ?? this.aiNotice),
    );
  }
}

class SourcesController extends AsyncNotifier<SourcesState> {
  SessionLease _lease = const SessionLease.anonymous();
  int _generation = 0;

  @override
  Future<SourcesState> build() async {
    final lease = ref.watch(sessionLeaseProvider);
    final generation = ++_generation;
    _lease = lease;
    final probe = await ref.read(probeServiceProvider).probe();
    if (!ref.mounted ||
        generation != _generation ||
        !lease.sameSession(ref.read(sessionLeaseProvider))) {
      throw StateError('account scope changed while probing');
    }
    final answers = FitAnswers(vendor: _guessVendor(probe));
    return SourcesState(
      probe: probe,
      answers: answers,
      assessment: evaluateFit(probe, answers),
    );
  }

  Future<void> reProbe() async {
    final lease = _lease;
    final generation = _generation;
    final current = state.value;
    final probe = await ref.read(probeServiceProvider).probe();
    if (!ref.mounted ||
        generation != _generation ||
        !lease.sameSession(ref.read(sessionLeaseProvider))) {
      return;
    }
    final answers = current?.answers ?? FitAnswers(vendor: _guessVendor(probe));
    state = AsyncData(
      SourcesState(
        probe: probe,
        answers: answers,
        assessment: evaluateFit(probe, answers),
      ),
    );
  }

  void updateAnswers(FitAnswers answers) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      SourcesState(
        probe: current.probe,
        answers: answers,
        assessment: evaluateFit(current.probe, answers),
      ),
    );
  }

  Future<void> explainWithAi() async {
    final lease = _lease;
    final generation = _generation;
    final current = state.value;
    if (current == null || current.aiLoading) return;
    state = AsyncData(
      current.copyWith(aiLoading: true, clearAi: true, clearNotice: true),
    );
    final result = await ref
        .read(fitRepositoryProvider)
        .explain(
          probe: current.probe,
          answers: current.answers,
          assessment: current.assessment,
        );
    if (!ref.mounted ||
        generation != _generation ||
        !lease.sameSession(ref.read(sessionLeaseProvider))) {
      return;
    }
    final latest = state.value;
    if (latest == null) return;
    state = AsyncData(
      latest.copyWith(
        aiLoading: false,
        ai: result.narrative,
        aiNotice: result.notice,
        clearNotice: result.notice == null,
      ),
    );
  }

  FitVendor _guessVendor(DeviceProbe probe) {
    if (probe.isIOS) return FitVendor.apple;
    final m = probe.manufacturer.toLowerCase();
    if (m.contains('honor') || m.contains('hihonor')) return FitVendor.honor;
    if (m.contains('huawei')) return FitVendor.huawei;
    if (m.contains('xiaomi') || m.contains('redmi')) return FitVendor.xiaomi;
    return FitVendor.unknown;
  }
}
