import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/features/dashboard/application/overview_controller.dart';

void main() {
  test('重复选中同一天不会触发页面重载', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final day = DateTime(2026, 12, 4);
    final notifier = container.read(selectedDayProvider.notifier);
    notifier.select(day);
    expect(container.read(selectedDayProvider), day);

    var changes = 0;
    final subscription = container.listen(
      selectedDayProvider,
      (_, _) => changes++,
    );
    addTearDown(subscription.close);

    notifier.select(DateTime(2026, 12, 4, 18, 30));
    expect(changes, 0);
    expect(container.read(selectedDayProvider), day);

    notifier.select(DateTime(2026, 12, 3));
    expect(changes, 1);
    expect(container.read(selectedDayProvider), DateTime(2026, 12, 3));
  });
}
