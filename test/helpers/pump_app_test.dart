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

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

import 'pump_app.dart';

final _greeting = Provider<String>((ref) => 'real');

/// Shows what a test can only see through the shell: the provider value, the
/// active locale, a translated string and the logical size.
class _Probe extends ConsumerWidget {
  const _Probe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = MediaQuery.sizeOf(context);
    return Column(
      children: [
        Text('provider: ${ref.watch(_greeting)}'),
        Text('locale: ${Localizations.localeOf(context).languageCode}'),
        Text('l10n: ${AppLocalizations.of(context).save}'),
        Text('size: ${size.width.round()}x${size.height.round()}'),
        Text('arguments: ${ModalRoute.of(context)?.settings.arguments}'),
      ],
    );
  }
}

void main() {
  testWidgets('localizes and applies the overrides', (tester) async {
    await pumpApp(
      tester,
      const _Probe(),
      overrides: [_greeting.overrideWithValue('fake')],
      locale: const Locale('de'),
    );

    expect(find.text('provider: fake'), findsOneWidget);
    expect(find.text('locale: de'), findsOneWidget);
    expect(find.text('l10n: Speichern'), findsOneWidget);
  });

  testWidgets('uses a passed container', (tester) async {
    final container = ProviderContainer.test(overrides: [_greeting.overrideWithValue('shared')]);

    await pumpApp(tester, const _Probe(), container: container);

    expect(find.text('provider: shared'), findsOneWidget);
  });

  testWidgets('sets the logical size and resets it when the test ends', (tester) async {
    final physicalSize = tester.view.physicalSize;
    final devicePixelRatio = tester.view.devicePixelRatio;
    // Tear-downs run last registered first: this one runs after the reset
    // the helper registers, in this test and not in whichever comes next
    addTearDown(() {
      expect(tester.view.physicalSize, physicalSize);
      expect(tester.view.devicePixelRatio, devicePixelRatio);
    });

    await pumpApp(tester, const _Probe(), size: const Size(390, 844), devicePixelRatio: 3);

    expect(find.text('size: 390x844'), findsOneWidget);
    expect(tester.view.physicalSize, const Size(1170, 2532));
  });

  testWidgets('hands the scaffold messenger key to the app', (tester) async {
    final key = GlobalKey<ScaffoldMessengerState>();

    await pumpApp(tester, const _Probe(), scaffoldMessengerKey: key);

    expect(key.currentState, isNotNull);
  });

  testWidgets('refuses a pixel ratio without a size', (tester) async {
    await expectLater(pumpApp(tester, const _Probe(), devicePixelRatio: 3), throwsAssertionError);
  });

  testWidgets('pumpRoute opens the screen as a pushed route with its arguments', (tester) async {
    await pumpRoute(tester, (_) => const Scaffold(body: _Probe()), arguments: 'id-1');

    expect(find.text('arguments: id-1'), findsOneWidget);
    expect(find.byKey(routeLauncherKey), findsNothing);
    expect(tester.state<NavigatorState>(find.byType(Navigator)).canPop(), isTrue);
  });
}
