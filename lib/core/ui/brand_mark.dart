import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 32, this.showName = true});

  final double size;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(t.accent, Colors.white, 0.14)!, t.accent],
        ),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        boxShadow: [
          BoxShadow(
            color: t.accent.withValues(alpha: 0.18),
            blurRadius: size * 0.42,
            offset: Offset(0, size * 0.16),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 2,
            right: 2,
            top: 1,
            height: size * 0.4,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(size * 0.24),
              ),
            ),
          ),
          Icon(
            Icons.insights_rounded,
            size: size * 0.58,
            color: Theme.of(context).colorScheme.onPrimary,
          ),
        ],
      ),
    );
    if (!showName) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 9),
        Flexible(
          child: Text(
            'LifeOS',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: size * 0.5,
              fontWeight: FontWeight.w700,
              color: t.text,
              letterSpacing: 0,
            ),
          ),
        ),
      ],
    );
  }
}
