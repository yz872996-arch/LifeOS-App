import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_failure.dart';
import '../../auth/data/auth_repository.dart';
import '../domain/device_probe.dart';
import '../domain/fit_models.dart';

final fitRepositoryProvider = Provider<FitRepository>((ref) {
  return FitRepository(ref);
});

class AiNarrative {
  const AiNarrative({
    required this.summary,
    required this.why,
    required this.risks,
    required this.steps,
    this.model,
  });

  final String summary;
  final String why;
  final List<String> risks;
  final List<String> steps;
  final String? model;

  factory AiNarrative.fromJson(Map<String, dynamic> json) {
    return AiNarrative(
      summary: (json['summary'] ?? '').toString(),
      why: (json['why'] ?? '').toString(),
      risks: (json['risks'] is List ? json['risks'] as List : const [])
          .map((item) => item.toString())
          .where((item) => item.trim().isNotEmpty)
          .toList(growable: false),
      steps: (json['steps'] is List ? json['steps'] as List : const [])
          .map((item) => item.toString())
          .where((item) => item.trim().isNotEmpty)
          .toList(growable: false),
      model: json['model']?.toString(),
    );
  }
}

class FitAiResult {
  const FitAiResult({required this.narrative, this.notice});

  final AiNarrative? narrative;
  final String? notice;
}

class FitRepository {
  FitRepository(this._ref);

  final Ref _ref;

  /// 服务端只负责解释，评分仍以本地规则为准。
  Future<FitAiResult> explain({
    required DeviceProbe probe,
    required FitAnswers answers,
    required FitAssessment assessment,
  }) async {
    try {
      final json = await _ref
          .read(apiClientProvider)
          .postJson(
            '/api/v1/device-assessment',
            data: {
              'device': probe.toJson(),
              'answers': answers.toJson(),
              'result': assessment.toJson(),
            },
          );
      if (json['ok'] != true) {
        return FitAiResult(
          narrative: null,
          notice: (json['notice'] ?? 'AI 解读暂时不可用').toString(),
        );
      }
      return FitAiResult(narrative: AiNarrative.fromJson(json));
    } on ApiFailure catch (failure) {
      if (failure.kind == ApiFailureKind.notFound) {
        return const FitAiResult(
          narrative: null,
          notice: '服务器还是旧版本，暂时只能看本地评估结果',
        );
      }
      return FitAiResult(narrative: null, notice: failure.message);
    } catch (_) {
      return const FitAiResult(narrative: null, notice: 'AI 解读请求失败，本地评估结果不受影响');
    }
  }
}
