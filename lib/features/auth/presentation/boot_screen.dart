import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/ui/brand_mark.dart';
import '../../../core/ui/liquid_glass.dart';
import '../../../core/ui/motion.dart';

class BootScreen extends StatelessWidget {
  const BootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: LiquidGlass(
          padding: const EdgeInsets.fromLTRB(14, 12, 18, 12),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(size: 32, showName: false),
              const SizedBox(width: 14),
              LifeLoader(
                size: 18,
                strokeWidth: 2,
                color: context.tokens.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
