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
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:wger/features/nutrition/models/ingredient.dart';
import 'package:wger/features/nutrition/models/ingredient_image.dart';
import 'package:wger/features/nutrition/widgets/ingredient_dialogs.dart';

import '../../../../test_data/nutritional_plans.dart';
import '../../../helpers/pump_app.dart';

/// Captures `launchUrl(...)` calls so no real browser opens.
class _FakeUrlLauncher extends Fake with MockPlatformInterfaceMixin implements UrlLauncherPlatform {
  final launchedUrls = <String>[];

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchedUrls.add(url);
    return true;
  }
}

Future<void> pumpIngredientDetailsDialog(
  WidgetTester tester, {
  required Ingredient ingredient,
}) async {
  await tester.pumpWidget(
    testApp(
      Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => IngredientDetailsDialog(ingredient),
              );
            },
            child: const Text('Show Dialog'),
          ),
        ),
      ),
      locale: const Locale('en'),
    ),
  );
}

Future<void> pumpIngredientScanDialog(
  WidgetTester tester, {
  required AsyncSnapshot<Ingredient?> snapshot,
  required String barcode,
}) async {
  await tester.pumpWidget(
    testApp(
      Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => IngredientScanResultDialog(
                  snapshot,
                  barcode,
                  (Ingredient ingredient, num? amount) {}, // Mock callback
                ),
              );
            },
            child: const Text('Show Dialog'),
          ),
        ),
      ),
      locale: const Locale('en'),
    ),
  );
}

Ingredient makeDetailIngredient({
  String name = 'Apple',
  String? sourceName = 'Open Food Facts',
  IngredientImage? image,
}) {
  return Ingredient(
    id: 1,
    remoteId: '1',
    sourceName: sourceName,
    sourceUrl: 'http://test.com',
    code: null,
    name: name,
    created: DateTime.utc(2026),
    energy: 100,
    carbohydrates: 10,
    protein: 5,
    fat: 2,
    image: image,
  );
}

Widget detailHost(Widget child) {
  return testApp(Scaffold(body: SingleChildScrollView(child: child)));
}

void main() {
  group('IngredientDetails tests', () {
    testWidgets('shows brand below name in title when ingredient has a brand', (
      WidgetTester tester,
    ) async {
      // ingredient3 (Broccoli cake, brand: 'Weightwatchers')
      await pumpIngredientDetailsDialog(tester, ingredient: ingredient3);
      await tester.tap(find.text('Show Dialog'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Broccoli cake'), findsOneWidget);
      expect(find.text('Weightwatchers'), findsOneWidget);
    });

    testWidgets('does not show brand in title when ingredient has no brand', (
      WidgetTester tester,
    ) async {
      // ingredient1 (Water, brand: null)
      await pumpIngredientDetailsDialog(tester, ingredient: ingredient1);
      await tester.tap(find.text('Show Dialog'));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Water'), findsOneWidget);
      // brand: null must not render as the literal string "null"
      expect(find.text('null'), findsNothing);
    });
  });

  group('IngredientScanResultDialog tests', () {
    const testBarcode = '1234567890123';

    testWidgets(
      'shows Open Food Facts button when product not found',
      (WidgetTester tester) async {
        // Arrange
        const snapshot = AsyncSnapshot<Ingredient?>.withData(
          ConnectionState.done,
          null, // null = product not found
        );

        // Act
        await pumpIngredientScanDialog(
          tester,
          snapshot: snapshot,
          barcode: testBarcode,
        );

        // Open dialog
        await tester.tap(find.text('Show Dialog'));
        await tester.pumpAndSettle();

        // Assert
        expect(find.byType(AlertDialog), findsOneWidget);

        // Verify the Open Food Facts button exists
        expect(
          find.byKey(const Key('ingredient-scan-result-dialog-open-food-facts-button')),
          findsOneWidget,
        );

        // Verify the close button exists
        expect(
          find.byKey(const Key('ingredient-scan-result-dialog-close-button')),
          findsOneWidget,
        );

        // Verify the continue button does not exist
        expect(
          find.byKey(const Key('ingredient-scan-result-dialog-confirm-button')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'tapping Open Food Facts button opens the product form and closes the dialog',
      (WidgetTester tester) async {
        // Arrange
        final original = UrlLauncherPlatform.instance;
        final fakeLauncher = _FakeUrlLauncher();
        UrlLauncherPlatform.instance = fakeLauncher;
        addTearDown(() => UrlLauncherPlatform.instance = original);

        const snapshot = AsyncSnapshot<Ingredient?>.withData(
          ConnectionState.done,
          null,
        );

        await pumpIngredientScanDialog(
          tester,
          snapshot: snapshot,
          barcode: testBarcode,
        );

        // Open dialog
        await tester.tap(find.text('Show Dialog'));
        await tester.pumpAndSettle();

        // Verify dialog is open
        expect(find.byType(AlertDialog), findsOneWidget);

        // Act: Tap the Open Food Facts button
        await tester.tap(
          find.byKey(const Key('ingredient-scan-result-dialog-open-food-facts-button')),
        );
        await tester.pumpAndSettle();

        // Assert: the product form was opened and the dialog closed
        expect(fakeLauncher.launchedUrls, ['https://world.openfoodfacts.org/cgi/product.pl']);
        expect(find.byType(AlertDialog), findsNothing);
      },
    );
  });

  group('IngredientDetails widget tests', () {
    testWidgets('renders the macronutrients header, dietary section and source', (tester) async {
      await tester.pumpWidget(detailHost(IngredientDetails(makeDetailIngredient())));

      // "Macronutrients" appears as the section header and as a column
      // header inside MacronutrientsTable, both occurrences are fine.
      expect(find.text('Macronutrients'), findsAtLeast(1));
      // DietaryInfoSection is rendered (its widget identity is stable).
      expect(find.byType(DietaryInfoSection), findsOneWidget);
      // Source line picks up the ingredient's sourceName.
      expect(find.textContaining('Open Food Facts'), findsOneWidget);
    });

    testWidgets('omits the image header when the ingredient has no image', (tester) async {
      await tester.pumpWidget(detailHost(IngredientDetails(makeDetailIngredient())));

      expect(find.byType(IngredientImageHeader), findsNothing);
    });

    testWidgets('falls back to "unknown" when sourceName is null', (tester) async {
      await tester.pumpWidget(
        detailHost(IngredientDetails(makeDetailIngredient(sourceName: null))),
      );

      expect(find.textContaining('unknown'), findsOneWidget);
    });
  });
}
