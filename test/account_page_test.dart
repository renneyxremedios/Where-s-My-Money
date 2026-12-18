import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wheres_my_money/account_api.dart';
import 'package:wheres_my_money/account_page.dart';
import 'package:wheres_my_money/design.dart' show Panel;

Finder field(String label) => find.widgetWithText(TextFormField, label);

Future<void> openAccountPage(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handle,
) async {
  final api = AccountApi(
    client: MockClient(handle),
    origin: Uri.parse('https://app.example.test'),
  );
  addTearDown(api.close);
  await tester.pumpWidget(
    MaterialApp(
      home: AccountPage(api: api, onGuest: () {}),
    ),
  );
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Sign-up rates new passwords and rejects malformed email', (
    tester,
  ) async {
    var requests = 0;
    await openAccountPage(tester, (_) async {
      requests++;
      return http.Response('{}', 200);
    });
    await tap(tester, find.text('Create account'));
    await tester.enterText(field('Name'), 'Preview user');
    await tester.enterText(field('Email'), 'a@@example.test');
    final password = field('Password');
    final confirm = field('Confirm password');
    final meter = find.byType(LinearProgressIndicator);
    expect(meter, findsNothing);
    for (final (value, tier, level, color) in [
      ('short', 'Weak', 1, const Color(0xffd7565c)),
      ('cobalt-wave', 'Moderate', 2, const Color(0xffbb8800)),
      ('orchard river violet comet', 'Strong', 3, const Color(0xff348449)),
    ]) {
      await tester.enterText(password, value);
      await tester.pump();
      expect(find.text('Password strength: $tier'), findsOneWidget);
      expect(meter, findsNWidgets(3));
      expect(
        tester.getTopLeft(meter.first).dy - tester.getBottomLeft(password).dy,
        8,
      );
      expect(
        tester
            .widgetList<LinearProgressIndicator>(meter)
            .map((bar) => bar.value),
        [for (var segment = 0; segment < 3; segment++) segment < level ? 1 : 0],
      );
      expect(tester.widget<LinearProgressIndicator>(meter.first).color, color);
    }
    await tester.enterText(confirm, 'orchard river violet comet');
    await tap(tester, find.widgetWithText(FilledButton, 'Create account'));
    expect(find.text('Enter a valid email.'), findsOneWidget);
    expect(requests, 0);
  });

  testWidgets('Verification emails have a resend countdown', (tester) async {
    var sends = 0;
    await openAccountPage(tester, (request) async {
      if (request.url.path.endsWith('send-verification-otp')) sends++;
      return http.Response('{"user": null}', 200);
    });
    await tap(tester, find.text('Create account'));
    await tester.enterText(field('Name'), 'Alex');
    await tester.enterText(field('Email'), 'alex@example.test');
    for (final label in ['Password', 'Confirm password']) {
      await tester.enterText(field(label), 'orchard river violet comet');
    }
    await tap(tester, find.widgetWithText(FilledButton, 'Create account'));
    expect(find.text('Resend code in 1:00'), findsOneWidget);
    expect(sends, 0);
    await tester.pump(const Duration(minutes: 1));
    await tap(tester, find.text('Resend code'));
    expect(sends, 1);
    expect(find.text('Resend code in 1:00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('The account card is centered in a phone-sized viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await openAccountPage(tester, (_) async => http.Response('{}', 200));
    expect(tester.getCenter(find.byType(Panel)), const Offset(180, 400));
    await tap(tester, find.text('Forgot password?'));
    expect(tester.getCenter(find.byType(Panel)), const Offset(180, 400));
  });

  testWidgets('Sign-in can reveal a password and signup requires a match', (
    tester,
  ) async {
    await openAccountPage(
      tester,
      (_) async => throw StateError('A mismatched password must stay local.'),
    );
    final password = find.descendant(
      of: field('Password'),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(password).obscureText, isTrue);
    await tap(tester, find.byTooltip('Show password'));
    expect(tester.widget<EditableText>(password).obscureText, isFalse);
    await tap(tester, find.text('Create account'));
    expect(tester.widget<EditableText>(password).obscureText, isTrue);
    await tester.enterText(field('Name'), 'Test User');
    await tester.enterText(field('Email'), 'person@example.test');
    await tester.enterText(field('Password'), 'password-a');
    await tester.enterText(field('Confirm password'), 'password-b');
    await tap(tester, find.widgetWithText(FilledButton, 'Create account'));
    expect(find.text('Passwords must match.'), findsOneWidget);
  });

  testWidgets(
    'Password reset verifies the email code before showing new passwords',
    (tester) async {
      final requests = <(String, dynamic)>[];
      await openAccountPage(tester, (request) async {
        requests.add((request.url.pathSegments.last, jsonDecode(request.body)));
        if (requests.length == 2) {
          return http.Response('{"code":"INVALID_OTP"}', 400);
        }
        if (requests.length == 4) {
          return http.Response('{"code":"PASSWORD_REUSED"}', 400);
        }
        return http.Response('{}', 200);
      });
      const email = 'person@example.test';
      await tap(tester, find.text('Forgot password?'));
      await tester.enterText(field('Email'), email);
      await tap(tester, find.text('Send reset code'));
      expect(find.text('Sent a reset code to $email.'), findsOneWidget);
      expect(field('New password'), findsNothing);

      await tester.enterText(field('Email code'), '000000');
      await tap(tester, find.text('Verify code'));
      expect(
        find.textContaining('That code is invalid or expired'),
        findsOneWidget,
      );
      expect(field('New password'), findsNothing);

      await tester.enterText(field('Email code'), '123456');
      await tap(tester, find.text('Verify code'));
      expect(field('Email code'), findsNothing);
      await tester.enterText(field('New password'), 'same-password');
      await tester.enterText(field('Confirm password'), 'same-password');
      await tap(tester, find.text('Update password'));
      expect(
        find.textContaining('Choose a different password'),
        findsOneWidget,
      );
      await tester.enterText(field('New password'), 'new-password');
      await tester.enterText(field('Confirm password'), 'new-password');
      await tap(tester, find.text('Update password'));
      expect(find.textContaining('Password updated'), findsOneWidget);
      expect(requests.map((entry) => entry.$1), [
        'request-password-reset',
        'check-verification-otp',
        'check-verification-otp',
        'reset-password',
        'reset-password',
      ]);
      expect(requests[2].$2, {
        'email': email,
        'type': 'forget-password',
        'otp': '123456',
      });
      expect(requests.last.$2, {
        'email': email,
        'password': 'new-password',
        'otp': '123456',
      });
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reset code resends wait one, two, three, then four minutes', (
    tester,
  ) async {
    // Keep elapsed test time under explicit control while checking countdowns.
    final dispatcher = tester.binding.platformDispatcher;
    dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    final sentTo = <String>[];
    await openAccountPage(tester, (request) async {
      expect(request.url.pathSegments.last, 'request-password-reset');
      sentTo.add(jsonDecode(request.body)['email'] as String);
      return http.Response('{}', 200);
    });
    const address = 'person@example.test';
    await tap(tester, find.text('Forgot password?'));
    await tester.enterText(field('Email'), address);
    await tap(tester, find.text('Send reset code'));

    // Going back to the email field cannot send another code inside the wait.
    await tap(tester, find.text('Change email'));
    await tap(tester, find.text('Send reset code'));
    expect(sentTo, [address]);

    for (final minutes in [1, 2, 3, 4, 4]) {
      final waiting = find.widgetWithText(
        TextButton,
        'Resend code in $minutes:00',
      );
      expect(tester.widget<TextButton>(waiting).onPressed, isNull);
      await tester.pump(Duration(seconds: minutes * 60 - 1));
      expect(find.text('Resend code in 0:01'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      final resend = find.widgetWithText(TextButton, 'Resend code');
      expect(tester.widget<TextButton>(resend).onPressed, isNotNull);
      await tap(tester, resend);
    }
    expect(sentTo, List.filled(6, address));

    await tap(tester, find.text('Change email'));
    await tester.enterText(field('Email'), 'another@example.test');
    await tap(tester, find.text('Send reset code'));
    expect(find.text('Resend code in 1:00'), findsOneWidget);
    expect(sentTo.last, 'another@example.test');
    await tester.pumpWidget(const SizedBox());
  });
}
