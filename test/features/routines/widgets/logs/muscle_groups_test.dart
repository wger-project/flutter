import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wger/features/routines/widgets/logs/muscle_groups.dart';

import '../../../../../test_data/exercises.dart';
import '../../../../../test_data/routines.dart';
import '../../../../helpers/pump_app.dart';

void main() {
  testWidgets('a secondary muscle counts half as much as a main one', (tester) async {
    // Arrange: one set of crunches, with one main and one secondary muscle
    final logs = [makeLog(exercise: testCrunches)];

    // Act: draw the card
    await pumpApp(tester, MuscleGroupsCard(logs));

    // Assert: 1 / 1.5 and 0.5 / 1.5
    final chart = tester.widget<PieChart>(find.byType(PieChart));
    final percentages = chart.data.sections.map((s) => s.value.round()).toList();
    expect(percentages, [67, 33]);
  });
}
