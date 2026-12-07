/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2026 wger Team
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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/core/language.dart';
import 'package:wger/core/network/base_provider.dart';
import 'package:wger/features/exercises/providers/add_exercise_notifier.dart';
import 'package:wger/features/exercises/providers/add_exercise_repository.dart';
import 'package:wger/features/exercises/providers/exercises_notifier.dart';
import 'package:wger/features/exercises/widgets/add_exercise/steps/step_4_translations.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../../../test_data/exercises.dart';
import '../../../../../helpers/pump_app.dart';

void main() {
  final i18n = AppLocalizationsEn();
  const description =
      'Stand upright with the feet shoulder wide apart, hold the bar in front of you, '
      'bend the knees slowly and push back up again without locking them at the top.';

  late ProviderContainer container;
  late GlobalKey<FormState> formKey;

  Future<void> pumpStep(WidgetTester tester) async {
    formKey = GlobalKey<FormState>();
    container = ProviderContainer.test(
      overrides: [
        languagesProvider.overrideWith((ref) => Stream<List<Language>>.value(testLanguages)),
        addExerciseRepositoryProvider.overrideWithValue(
          AddExerciseRepository(WgerBaseProvider(serverUrl: 'https://wger.example')),
        ),
      ],
    );
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(child: Step4Translation(formkey: formKey)),
      ),
      container: container,
      locale: const Locale('en'),
      size: const Size(800, 1600),
    );
  }

  Future<void> toggleTranslation(WidgetTester tester) async {
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
  }

  Future<void> pickLanguage(WidgetTester tester, Language language) async {
    await tester.tap(find.byKey(const Key('language-dropdown')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(language.fullName).last);
    await tester.pumpAndSettle();
  }

  /// Name, alternative names and description, in this order.
  Finder field(int index) => find.byType(TextField).at(index);

  Future<void> fillTranslation(WidgetTester tester) async {
    await pickLanguage(tester, testGerman);
    await tester.enterText(field(0), 'Kniebeuge');
    await tester.enterText(field(1), 'Squat tief\nFrontkniebeuge');
    await tester.enterText(field(2), description);
    await tester.pumpAndSettle();
  }

  testWidgets('without translating there is nothing to fill in', (tester) async {
    await pumpStep(tester);

    expect(find.byType(TextField), findsNothing);
    expect(formKey.currentState!.validate(), isTrue);
  });

  testWidgets('a translation needs a language and a valid name', (tester) async {
    await pumpStep(tester);
    await toggleTranslation(tester);
    await tester.enterText(field(0), 'Knie');

    expect(formKey.currentState!.validate(), isFalse);
    await tester.pumpAndSettle();

    expect(find.text(i18n.selectEntry), findsOneWidget);
    expect(find.text(i18n.enterCharacters('5', '40')), findsOneWidget);
  });

  testWidgets('every alternative name has to be a valid name', (tester) async {
    await pumpStep(tester);
    await toggleTranslation(tester);
    await fillTranslation(tester);
    await tester.enterText(field(1), 'Squat tief\nKB');

    expect(formKey.currentState!.validate(), isFalse);
    await tester.pumpAndSettle();

    expect(find.text(i18n.enterCharacters('5', '40')), findsOneWidget);
  });

  testWidgets('saving stores the translation', (tester) async {
    await pumpStep(tester);
    await toggleTranslation(tester);
    await fillTranslation(tester);

    expect(formKey.currentState!.validate(), isTrue);
    formKey.currentState!.save();

    final state = container.read(addExerciseProvider);
    expect(state.languageTranslation, testGerman);
    expect(state.exerciseNameTrans, 'Kniebeuge');
    expect(state.alternateNamesTrans, ['Squat tief', 'Frontkniebeuge']);
    expect(state.descriptionTrans, description);
  });

  testWidgets('switching the translation off again drops it', (tester) async {
    // Otherwise the hidden translation is still submitted, and a half filled
    // one crashes the submission on the missing description
    await pumpStep(tester);
    await toggleTranslation(tester);
    await fillTranslation(tester);
    // The alternative names only reach the state on save
    formKey.currentState!.save();
    expect(container.read(addExerciseProvider).alternateNamesTrans, isNotEmpty);

    await toggleTranslation(tester);

    expect(formKey.currentState!.validate(), isTrue);
    formKey.currentState!.save();
    final state = container.read(addExerciseProvider);
    expect(state.languageTranslation, isNull);
    expect(state.exerciseNameTrans, isNull);
    expect(state.descriptionTrans, isNull);
    expect(state.alternateNamesTrans, isEmpty);
  });

  testWidgets('switching it on again starts empty', (tester) async {
    await pumpStep(tester);
    await toggleTranslation(tester);
    await fillTranslation(tester);
    await toggleTranslation(tester);

    await toggleTranslation(tester);

    expect(find.text('Kniebeuge'), findsNothing);
    expect(find.text(description), findsNothing);
    expect(formKey.currentState!.validate(), isFalse);
  });
}
