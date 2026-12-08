import 'intelligence_models.dart';

/// Tone the AI explanation layer should use. A downgraded plan is cautious,
/// not punitive; consistent users get an encouraging voice.
enum ExplanationTone {
  encouraging('鼓励'),
  neutral('中性'),
  cautious('谨慎');

  const ExplanationTone(this.label);

  final String label;
}

typedef EvidenceItem = EngineEvidence;
typedef MissingDataItem = DataGapItem;

/// Stable contract between the decision engine and the AI explanation layer.
///
/// The payload answers four questions in order: what was decided, why, what
/// data would improve it, and what to do if the user cannot follow the plan.
class ExplanationPayload {
  const ExplanationPayload({
    required this.decisionSummary,
    required this.evidence,
    required this.missing,
    required this.tone,
    this.counterfactual,
    this.adherenceHint,
  });

  /// One-line conclusion, e.g. "运动表现 · 恢复良好：今日高强度 45 分钟".
  final String decisionSummary;
  final List<EvidenceItem> evidence;

  /// Missing fields already ordered by value to the current track.
  final List<MissingDataItem> missing;

  /// "If this field were supplied, X would improve to Y."
  final String? counterfactual;

  /// "If you cannot follow the plan, at least keep this baseline."
  final String? adherenceHint;
  final ExplanationTone tone;

  Map<String, dynamic> toJson() => {
    'decision_summary': decisionSummary,
    'evidence': [for (final item in evidence) item.toJson()],
    'missing': [for (final item in missing) item.toJson()],
    'counterfactual': counterfactual,
    'adherence_hint': adherenceHint,
    'tone': tone.name,
  };
}
