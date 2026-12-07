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

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/features/exercises/models/exercise_submission_images.dart';
import 'package:wger/features/exercises/widgets/add_exercise/image_details_form.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../helpers/pump_app.dart';

void main() {
  final i18n = AppLocalizationsEn();

  late ExerciseSubmissionImage image;
  late List<ExerciseSubmissionImage> added;
  late int cancelled;

  Future<void> pumpForm(WidgetTester tester) async {
    image = ExerciseSubmissionImage(imageFile: File('squat.jpg'), author: 'alice');
    added = [];
    cancelled = 0;
    await pumpApp(
      tester,
      Scaffold(
        body: ImageDetailsForm(
          submissionImage: image,
          onAdd: added.add,
          onCancel: () => cancelled++,
        ),
      ),
      locale: const Locale('en'),
      size: const Size(800, 1600),
    );
  }

  /// Author, title, source, author link and derivative source, in this order.
  Finder field(int index) => find.byType(TextFormField).at(index);

  Future<void> tapAdd(WidgetTester tester) async {
    await tester.tap(find.text(i18n.add));
    await tester.pumpAndSettle();
  }

  testWidgets('the author is prefilled and required', (tester) async {
    await pumpForm(tester);
    expect(find.descendant(of: field(0), matching: find.text('alice')), findsOneWidget);

    await tester.enterText(field(0), '');
    await tapAdd(tester);

    expect(find.text(i18n.enterValue), findsOneWidget);
    expect(added, isEmpty);
  });

  testWidgets('the links have to be URLs', (tester) async {
    await pumpForm(tester);

    await tester.enterText(field(2), 'example.com/squat');
    await tester.enterText(field(3), 'https://alice.example');
    await tester.enterText(field(4), 'not a link');
    await tapAdd(tester);

    expect(find.text(i18n.invalidUrl), findsNWidgets(2));
    expect(added, isEmpty);
  });

  testWidgets('adding hands back the image with its license details', (tester) async {
    await pumpForm(tester);

    await tester.enterText(field(0), 'Alice A.');
    await tester.enterText(field(1), 'Deep squat');
    await tester.enterText(field(2), 'https://example.com/squat');
    await tester.enterText(field(3), 'https://alice.example');
    await tester.enterText(field(4), 'https://example.com/original');
    await tester.tap(find.text(ImageType.line.label));
    await tester.pumpAndSettle();
    await tapAdd(tester);

    expect(added, [same(image)]);
    expect(image.toJson(), {
      'license_title': 'Deep squat',
      'license_author': 'Alice A.',
      'license_author_url': 'https://alice.example',
      'license_object_url': 'https://example.com/squat',
      'license_derivative_source_url': 'https://example.com/original',
      'style': '${ImageType.line.id}',
    });
  });

  testWidgets('cancelling adds nothing', (tester) async {
    await pumpForm(tester);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(cancelled, 1);
    expect(added, isEmpty);
  });
}
