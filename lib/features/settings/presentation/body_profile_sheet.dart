import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_failure.dart';
import '../../../core/theme/app_theme.dart';
import '../../dashboard/application/overview_controller.dart';
import '../../dashboard/data/dashboard_repository.dart';

Future<void> showBodyProfileSheet(
  BuildContext context,
  WidgetRef ref, {
  UserGoals? initial,
}) async {
  var goals = initial;
  if (goals == null) {
    try {
      goals = await ref.read(userGoalsProvider.future);
    } catch (_) {
      goals = const UserGoals(burnTargetKcal: 500, waterTargetMl: 2000);
    }
  }
  final initialGoals =
      goals ?? const UserGoals(burnTargetKcal: 500, waterTargetMl: 2000);
  if (!context.mounted) return;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.38),
    builder: (_) => BodyProfileSheet(initial: initialGoals),
  );
  if (saved != true) return;
  ref.invalidate(userGoalsProvider);
  ref.invalidate(overviewProvider);
}

class BodyProfileSheet extends ConsumerStatefulWidget {
  const BodyProfileSheet({super.key, required this.initial});

  final UserGoals initial;

  @override
  ConsumerState<BodyProfileSheet> createState() => _BodyProfileSheetState();
}

class _BodyProfileSheetState extends ConsumerState<BodyProfileSheet> {
  late String _sex = switch (widget.initial.sex) {
    'male' || 'female' => widget.initial.sex,
    _ => 'male',
  };
  late String _activity = _allowedActivity(widget.initial.activity);
  late final TextEditingController _age = _controller(widget.initial.age);
  late final TextEditingController _height = _controller(
    widget.initial.heightCm,
  );
  late final TextEditingController _weight = _controller(
    widget.initial.weightKg,
  );
  String? _error;
  bool _saving = false;

  static String _allowedActivity(String value) {
    const allowed = {'sedentary', 'light', 'moderate', 'active', 'very_active'};
    return allowed.contains(value) ? value : 'sedentary';
  }

  static TextEditingController _controller(double value) =>
      TextEditingController(
        text: value <= 0
            ? ''
            : value == value.roundToDouble()
            ? value.round().toString()
            : value.toStringAsFixed(1),
      );

  @override
  void dispose() {
    _age.dispose();
    _height.dispose();
    _weight.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final age = double.tryParse(_age.text.trim());
    final height = double.tryParse(_height.text.trim());
    final weight = double.tryParse(_weight.text.trim());
    if (age == null || age < 10 || age > 120) {
      setState(() => _error = '年龄请填写 10 - 120');
      return;
    }
    if (height == null || height < 80 || height > 250) {
      setState(() => _error = '身高请填写 80 - 250 cm');
      return;
    }
    if (weight == null || weight < 25 || weight > 300) {
      setState(() => _error = '体重请填写 25 - 300 kg');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref
          .read(dashboardRepositoryProvider)
          .setUserGoals(
            sex: _sex,
            age: age,
            heightCm: height,
            weightKg: weight,
            activity: _activity,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      messenger?.showSnackBar(const SnackBar(content: Text('身体资料已保存')));
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: Container(
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.xxl),
          ),
          border: Border.all(color: t.border),
        ),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.border,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  '身体资料',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '用于计算基础代谢和今日总消耗',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  '性别',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: t.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'male', label: Text('男')),
                    ButtonSegment(value: 'female', label: Text('女')),
                  ],
                  selected: {_sex},
                  showSelectedIcon: false,
                  onSelectionChanged: (value) =>
                      setState(() => _sex = value.first),
                ),
                const SizedBox(height: AppSpacing.sm),
                _NumberField(
                  controller: _age,
                  label: '年龄',
                  suffix: '岁',
                  decimal: false,
                ),
                const SizedBox(height: AppSpacing.sm),
                _NumberField(
                  controller: _height,
                  label: '身高',
                  suffix: 'cm',
                  decimal: true,
                ),
                const SizedBox(height: AppSpacing.sm),
                _NumberField(
                  controller: _weight,
                  label: '体重',
                  suffix: 'kg',
                  decimal: true,
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: _activity,
                  decoration: const InputDecoration(
                    labelText: '日常活动水平',
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'sedentary', child: Text('久坐')),
                    DropdownMenuItem(value: 'light', child: Text('轻度活动')),
                    DropdownMenuItem(value: 'moderate', child: Text('中等活动')),
                    DropdownMenuItem(value: 'active', child: Text('高活动')),
                    DropdownMenuItem(value: 'very_active', child: Text('极高活动')),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _activity = value);
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _error!,
                    style: TextStyle(color: t.danger, fontSize: 12),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('保存身体资料'),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '基础代谢按 Mifflin-St Jeor 公式计算。',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: t.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.controller,
    required this.label,
    required this.suffix,
    required this.decimal,
  });

  final TextEditingController controller;
  final String label;
  final String suffix;
  final bool decimal;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        TextInputFormatter.withFunction((oldValue, newValue) {
          if (newValue.text.isEmpty ||
              RegExp(decimal ? r'^\d*(?:[.,]\d*)?$' : r'^\d*$')
                  .hasMatch(newValue.text)) {
            return newValue;
          }
          return oldValue;
        }),
      ],
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        isDense: true,
      ),
    );
  }
}
