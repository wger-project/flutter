/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2026 - 2026 wger Team
 *
 * wger Workout Manager is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/form_screen.dart';
import 'package:wger/core/widgets/dashboard/widgets/nutrition.dart';
import 'package:wger/core/widgets/error.dart';
import 'package:wger/features/nutrition/models/nutritional_plan.dart';
import 'package:wger/features/nutrition/providers/nutrition_notifier.dart';
import 'package:wger/features/nutrition/screens/log_meals_screen.dart';
import 'package:wger/features/nutrition/screens/nutritional_plan_screen.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../../test_data/nutritional_plans.dart';
import '../../../../helpers/pump_app.dart';

/// Feeds fixed plans into the card without the repository streams.
class _StubNutritionNotifier extends NutritionNotifier {
  _StubNutritionNotifier(this._plans);

  final List<NutritionalPlan> _plans;

  @override
  Stream<NutritionState> build() => Stream.value(NutritionState(plans: _plans));
}

class _FailingNutritionNotifier extends NutritionNotifier {
  @override
  Stream<NutritionState> build() => Stream.error(StateError('database is gone'));
}

void main() {
  final i18n = AppLocalizationsEn();
  final plan = getNutritionalPlan();

  /// The arguments the last pushed route was opened with.
  Object? pushedArguments;

  Future<void> pumpCard(WidgetTester tester, NutritionNotifier Function() notifier) async {
    pushedArguments = null;
    Widget capture(BuildContext context, String label) {
      pushedArguments = ModalRoute.of(context)!.settings.arguments;
      return Text(label);
    }

    await pumpApp(
      tester,
      const Scaffold(body: SingleChildScrollView(child: DashboardNutritionWidget())),
      overrides: [nutritionProvider.overrideWith(notifier)],
      routes: {
        NutritionalPlanScreen.routeName: (context) => capture(context, 'plan screen'),
        LogMealsScreen.routeName: (context) => capture(context, 'log meals screen'),
        FormScreen.routeName: (context) => capture(context, 'form screen'),
      },
      locale: const Locale('en'),
      size: const Size(800, 1200),
    );
  }

  testWidgets('shows the current plan', (tester) async {
    await pumpCard(tester, () => _StubNutritionNotifier([plan]));

    expect(find.text('Less fat, more protein'), findsOneWidget);
    expect(find.text(i18n.noNutritionalPlans), findsNothing);
  });

  testWidgets('the detail page opens for the shown plan', (tester) async {
    await pumpCard(tester, () => _StubNutritionNotifier([plan]));

    await tester.tap(find.text(i18n.goToDetailPage));
    await tester.pumpAndSettle();

    expect(find.text('plan screen'), findsOneWidget);
    expect(pushedArguments, plan.id);
  });

  testWidgets('logging a meal opens the meal log of the shown plan', (tester) async {
    await pumpCard(tester, () => _StubNutritionNotifier([plan]));

    await tester.tap(find.byTooltip(i18n.logMeal));
    await tester.pumpAndSettle();

    expect(find.text('log meals screen'), findsOneWidget);
    expect(pushedArguments, plan);
  });

  testWidgets('logging an ingredient opens the diary form', (tester) async {
    await pumpCard(tester, () => _StubNutritionNotifier([plan]));

    await tester.tap(find.byTooltip(i18n.logIngredient));
    await tester.pumpAndSettle();

    expect(find.text('form screen'), findsOneWidget);
    final args = pushedArguments! as FormScreenArguments;
    expect(args.title, i18n.logIngredient);
    // The diary form scrolls its suggestions itself
    expect(args.hasListView, isTrue);
  });

  testWidgets('without a current plan it offers to create one', (tester) async {
    await pumpCard(tester, () => _StubNutritionNotifier([]));

    expect(find.text(i18n.noNutritionalPlans), findsOneWidget);
    expect(find.text(i18n.goToDetailPage), findsNothing);
  });

  testWidgets('a failing stream keeps the card and says so', (tester) async {
    await pumpCard(tester, _FailingNutritionNotifier.new);

    expect(find.text(i18n.nutritionalPlan), findsOneWidget);
    expect(find.byType(StreamErrorIndicator), findsOneWidget);
  });
}
