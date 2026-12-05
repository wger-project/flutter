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

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:wger/features/trophies/models/trophy.dart';
import 'package:wger/features/trophies/models/user_trophy_progression.dart';
import 'package:wger/features/trophies/providers/trophy_notifier.dart';
import 'package:wger/features/trophies/widgets/trophies_overview.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../../test_data/trophies.dart';
import '../../../helpers/pump_app.dart';

void main() {
  final i18n = AppLocalizationsEn();

  Future<void> pumpOverview(
    WidgetTester tester,
    List<UserTrophyProgression> progression, {
    Size size = const Size(400, 800),
  }) async {
    await mockNetworkImagesFor(() async {
      await pumpApp(
        tester,
        const Scaffold(body: TrophiesOverview()),
        overrides: [
          trophyStateProvider.overrideWithValue(
            TrophyState(trophyProgression: progression),
          ),
        ],
        locale: const Locale('en'),
        size: size,
        settle: false,
      );
      await tester.pumpAndSettle();
    });
  }

  Finder cardOf(String name) => find.ancestor(of: find.text(name), matching: find.byType(Card));

  UserTrophyProgression progression({
    required bool isProgressive,
    required bool isEarned,
    num progress = 40,
  }) {
    final trophy = getTestTrophies()[1];
    return UserTrophyProgression(
      trophy: Trophy(
        id: trophy.id,
        uuid: trophy.uuid,
        name: trophy.name,
        description: trophy.description,
        image: trophy.image,
        type: trophy.type,
        isHidden: false,
        isProgressive: isProgressive,
      ),
      isEarned: isEarned,
      earnedAt: null,
      progress: progress,
      currentValue: 12,
      targetValue: 30,
      progressDisplay: '12 / 30',
    );
  }

  testWidgets('TrophiesOverview shows trophies', (WidgetTester tester) async {
    await pumpOverview(tester, getUserTrophyProgression());

    expect(find.text('New Year, New Me'), findsOneWidget);
    expect(find.text('Work out on January 1st'), findsOneWidget);

    expect(find.text('Unstoppable'), findsOneWidget);
    expect(find.text('Maintain a 30-day workout streak'), findsOneWidget);
  });

  testWidgets('without any progression it says there are no trophies', (tester) async {
    await pumpOverview(tester, []);

    expect(find.text(i18n.noTrophies), findsOneWidget);
    expect(find.byType(GridView), findsNothing);
  });

  testWidgets('an earned trophy is ticked and full, an open one is faded', (tester) async {
    await pumpOverview(tester, getUserTrophyProgression());

    final earned = cardOf('New Year, New Me');
    final open = cardOf('Unstoppable');
    expect(find.descendant(of: earned, matching: find.byIcon(Icons.check)), findsOneWidget);
    expect(find.descendant(of: open, matching: find.byIcon(Icons.check)), findsNothing);

    double opacityOf(Finder card) => tester
        .widget<Opacity>(find.ancestor(of: card, matching: find.byType(Opacity)).first)
        .opacity;
    expect(opacityOf(earned), 1.0);
    expect(opacityOf(open), 0.5);
  });

  testWidgets('an open progressive trophy shows how far along it is', (tester) async {
    await pumpOverview(tester, getUserTrophyProgression());

    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 0.4);
    expect(find.byTooltip('Progress: 12 / 30'), findsOneWidget);
    // The earned one has no bar
    expect(
      find.descendant(
        of: cardOf('New Year, New Me'),
        matching: find.byType(LinearProgressIndicator),
      ),
      findsNothing,
    );
  });

  testWidgets('the bar stops at full', (tester) async {
    await pumpOverview(tester, [progression(isProgressive: true, isEarned: false, progress: 150)]);

    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, 1.0);
  });

  testWidgets('no bar for a trophy that is not progressive or already earned', (tester) async {
    await pumpOverview(tester, [progression(isProgressive: false, isEarned: false)]);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await pumpOverview(tester, [progression(isProgressive: true, isEarned: true)]);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  group('the number of columns follows the width', () {
    for (final (width, columns) in [
      (400.0, 2),
      (600.0, 2),
      (700.0, 3),
      (840.0, 4),
      (1000.0, 4),
      (1200.0, 5),
    ]) {
      testWidgets('$width wide: $columns columns', (tester) async {
        await pumpOverview(tester, getUserTrophyProgression(), size: Size(width, 900));

        final grid = tester.widget<GridView>(find.byType(GridView));
        final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
        expect(delegate.crossAxisCount, columns);
      });
    }
  });
}
