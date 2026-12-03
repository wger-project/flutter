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
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:wger/core/network/network_provider.dart';
import 'package:wger/features/account/models/account.dart';
import 'package:wger/features/account/models/user_profile.dart';
import 'package:wger/features/account/providers/account_repository.dart';
import 'package:wger/features/account/providers/user_profile_repository.dart';
import 'package:wger/features/account/widgets/forms.dart';
import 'package:wger/l10n/generated/app_localizations_en.dart';

import '../../../helpers/pump_app.dart';
import 'forms_test.mocks.dart';

@GenerateMocks([UserProfileRepository, AccountRepository])
void main() {
  const account = Account(
    username: 'roland',
    email: 'roland@example.com',
    emailVerified: true,
    isTrustworthy: true,
  );
  const unverified = Account(
    username: 'roland',
    email: 'roland@example.com',
    emailVerified: false,
    isTrustworthy: true,
  );

  final i18n = AppLocalizationsEn();

  late MockUserProfileRepository profileRepo;
  late MockAccountRepository accountRepo;

  /// Renders the profile form over a profile of [height] cm.
  Future<void> pump(
    WidgetTester tester, {
    int? height,
    Account account = account,
    bool online = true,
  }) async {
    profileRepo = MockUserProfileRepository();
    when(profileRepo.watchDrift()).thenAnswer(
      (_) => Stream.value(UserProfile(id: 1, weightUnitStr: 'kg', height: height)),
    );
    when(profileRepo.editLocalDrift(any)).thenAnswer((_) async {});
    accountRepo = MockAccountRepository();
    when(accountRepo.fetchAccount()).thenAnswer((_) async => account);
    when(accountRepo.requestEmailChange(any)).thenAnswer((_) async {});
    when(accountRepo.resendVerification(any)).thenAnswer((_) async {});

    // Opened as a route, as in the app: saving pops it and shows a snackbar
    // on the screen below
    await pumpRoute(
      tester,
      (_) => const Scaffold(
        body: SingleChildScrollView(child: UserProfileForm()),
      ),
      overrides: [
        userProfileRepositoryProvider.overrideWithValue(profileRepo),
        accountRepositoryProvider.overrideWithValue(accountRepo),
        networkStatusProvider.overrideWithValue(online),
      ],
    );
  }

  /// The profile the form last wrote. Reads the recorded calls once: a second
  /// verify finds nothing, mockito consumes them.
  UserProfile saved() =>
      verify(profileRepo.editLocalDrift(captureAny)).captured.last as UserProfile;

  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.byType(ElevatedButton));
    await tester.tap(find.byType(ElevatedButton));
    await tester.pumpAndSettle();
  }

  testWidgets('the height is prefilled from the synced profile', (tester) async {
    await pump(tester, height: 182);

    expect(find.widgetWithText(TextFormField, '182'), findsOneWidget);
  });

  testWidgets('an edited height is saved', (tester) async {
    await pump(tester, height: 182);

    await tester.enterText(find.byKey(const Key('heightField')), '178');
    await save(tester);

    expect(saved().height, 178);
  });

  testWidgets('a height is saved for a profile that had none', (tester) async {
    await pump(tester);

    await tester.enterText(find.byKey(const Key('heightField')), '182');
    await save(tester);

    expect(saved().height, 182);
  });

  testWidgets('clearing the field clears the height', (tester) async {
    // The server allows a profile without one, and nothing else does the
    // clearing: an emptied field has to reach the column as NULL
    await pump(tester, height: 182);

    await tester.enterText(find.byKey(const Key('heightField')), '');
    await save(tester);

    expect(saved().height, isNull);
  });

  testWidgets('an untouched height survives a change to the weight unit', (tester) async {
    await pump(tester, height: 182);

    await tester.ensureVisible(find.byType(SwitchListTile));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await save(tester);

    final profile = saved();
    expect(profile.weightUnitStr, 'lb');
    expect(profile.height, 182);
  });

  testWidgets('a height outside what the server takes is refused', (tester) async {
    await pump(tester, height: 182);

    await tester.enterText(find.byKey(const Key('heightField')), '250');
    await save(tester);

    expect(find.text('Please enter a value between 140 and 230'), findsOneWidget);
    verifyNever(profileRepo.editLocalDrift(any));
  });

  group('email', () {
    Finder emailField() => find.widgetWithText(TextFormField, account.email);

    testWidgets('a changed address is sent to the server for verification', (tester) async {
      await pump(tester);

      await tester.enterText(emailField(), ' new@example.com ');
      await save(tester);

      verify(accountRepo.requestEmailChange('new@example.com')).called(1);
      expect(find.text(i18n.verifiedEmailInfo('new@example.com')), findsOneWidget);
    });

    testWidgets('an unchanged address is not sent', (tester) async {
      await pump(tester);

      await save(tester);

      verifyNever(accountRepo.requestEmailChange(any));
      expect(find.text(i18n.successfullySaved), findsOneWidget);
    });

    testWidgets('an address without @ is refused, nothing is saved', (tester) async {
      await pump(tester);

      await tester.enterText(emailField(), 'new.example.com');
      await save(tester);

      expect(find.text(i18n.invalidEmail), findsOneWidget);
      verifyNever(accountRepo.requestEmailChange(any));
      verifyNever(profileRepo.editLocalDrift(any));
    });

    testWidgets('an unverified address can get its mail again', (tester) async {
      await pump(tester, account: unverified);

      expect(find.text(i18n.unVerifiedEmail), findsOneWidget);
      await tester.ensureVisible(find.text(i18n.verify));
      await tester.tap(find.text(i18n.verify));
      await tester.pumpAndSettle();

      verify(accountRepo.resendVerification(account.email)).called(1);
      expect(find.text(i18n.verifiedEmailInfo(account.email)), findsOneWidget);
    });

    testWidgets('a verified address offers no new mail', (tester) async {
      await pump(tester);

      expect(find.text(i18n.verifiedEmail), findsOneWidget);
      expect(find.text(i18n.verify), findsNothing);
    });

    testWidgets('offline, neither the address nor the mail can be changed', (tester) async {
      await pump(tester, account: unverified, online: false);

      expect(tester.widget<TextFormField>(emailField()).enabled, isFalse);
      final resend = find.ancestor(
        of: find.text(i18n.verify),
        matching: find.byType(OutlinedButton),
      );
      expect(tester.widget<OutlinedButton>(resend).onPressed, isNull);
    });
  });
}
