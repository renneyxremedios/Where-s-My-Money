import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'account_api.dart';
import 'privacy_page.dart';
import 'design.dart';

final _accountEmail = RegExp(
  r"^[^@.\s\x00-\x1f\x7f]+(?:\.[^@.\s\x00-\x1f\x7f]+)*@(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$",
  caseSensitive: false,
);

bool _validAccountEmail(String value) =>
    value.length <= 254 &&
    value.split('@').first.length <= 64 &&
    _accountEmail.hasMatch(value);

enum _AccountStep { signIn, signUp, verify, forgot, resetCode, reset }

class AccountPage extends StatefulWidget {
  const AccountPage({
    super.key,
    required this.api,
    this.onSignedIn,
    this.onGuest,
    this.onAppearanceChanged,
  });

  final AccountApi? api;
  final ValueChanged<AccountUser>? onSignedIn;
  final VoidCallback? onGuest;
  final ValueChanged<bool>? onAppearanceChanged;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final confirmation = TextEditingController();
  final code = TextEditingController();
  final codeCooldowns = <String, ({int minutes, Timer timer, bool reset})>{};
  var step = _AccountStep.signIn;
  bool busy = false;
  bool showPassword = false, showConfirmation = false;
  String? feedback;
  String? errorText;
  static const invalidCode =
      'That code is invalid or expired. Try again or request a new code.';
  bool get hasPassword => switch (step) {
    _AccountStep.signIn || _AccountStep.signUp || _AccountStep.reset => true,
    _ => false,
  };
  bool get hasCode =>
      step == _AccountStep.verify || step == _AccountStep.resetCode;
  bool get needsConfirmation =>
      step == _AccountStep.signUp || step == _AccountStep.reset;

  void changeStep(_AccountStep next, {String? message, String? error}) =>
      setState(() {
        step = next;
        feedback = message;
        errorText = error;
        password.clear();
        confirmation.clear();
        showPassword = showConfirmation = false;
        if (next != _AccountStep.reset) code.clear();
      });

  int resendSeconds(String address) {
    final cooldown = codeCooldowns[address.toLowerCase()];
    if (cooldown == null || !cooldown.timer.isActive) return 0;
    return cooldown.minutes * 60 - cooldown.timer.tick;
  }

  Future<void> requestResetCode(String address) async {
    if (resendSeconds(address) > 0 &&
        codeCooldowns[address.toLowerCase()]?.reset == false) {
      setState(
        () => errorText = 'Wait a minute before requesting a reset code.',
      );
      return;
    }
    if (resendSeconds(address) == 0) {
      await widget.api!.auth('email-otp/request-password-reset', {
        'email': address,
      });
      if (!mounted) return;
      startCooldown(address, reset: true);
    }
    changeStep(_AccountStep.resetCode);
  }

  void startCooldown(String address, {bool reset = false}) {
    final key = address.toLowerCase();
    codeCooldowns[key]?.timer.cancel();
    final previous = codeCooldowns[key]?.reset == true
        ? codeCooldowns[key]!.minutes
        : 0;
    final minutes = reset ? (previous < 4 ? previous + 1 : 4) : 1;
    final timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (timer.tick >= minutes * 60) timer.cancel();
      if (hasCode && email.text.trim().toLowerCase() == key) {
        setState(() {});
      }
    });
    codeCooldowns[key] = (minutes: minutes, timer: timer, reset: reset);
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    final api = widget.api!;
    setState(() {
      busy = true;
      feedback = null;
      errorText = null;
    });
    final address = email.text.trim();
    final credentials = {'email': address, 'password': password.text};
    try {
      switch (step) {
        case _AccountStep.signIn:
          await api.auth('sign-in/email', credentials);
        case _AccountStep.signUp:
          await api.auth('sign-up/email', {
            ...credentials,
            'name': name.text.trim(),
          });
        case _AccountStep.verify:
          await api.auth('email-otp/verify-email', {
            'email': address,
            'otp': code.text.trim(),
          });
        case _AccountStep.forgot:
          await requestResetCode(address);
          return;
        case _AccountStep.resetCode:
          await api.auth('email-otp/check-verification-otp', {
            'email': address,
            'type': 'forget-password',
            'otp': code.text.trim(),
          });
          if (mounted) changeStep(_AccountStep.reset);
          return;
        case _AccountStep.reset:
          await api.auth('email-otp/reset-password', {
            ...credentials,
            'otp': code.text.trim(),
          });
          if (mounted) {
            changeStep(
              _AccountStep.signIn,
              message: 'Password updated. Sign in with your new password.',
            );
          }
          return;
      }
      final user = await api.session();
      if (!mounted) return;
      if (user != null) {
        if (widget.onSignedIn case final onSignedIn?) {
          onSignedIn(user);
        } else {
          Navigator.pop(context, user);
        }
      } else if (step == _AccountStep.signUp) {
        startCooldown(address);
        changeStep(
          _AccountStep.verify,
          message: 'Enter the verification code sent to your email.',
        );
      } else if (step == _AccountStep.verify) {
        changeStep(
          _AccountStep.signIn,
          message: 'Email verified. Sign in to continue.',
        );
      } else {
        setState(
          () =>
              errorText = 'The session could not be opened. Please try again.',
        );
      }
    } on AccountException catch (error) {
      if (!mounted) return;
      if (step == _AccountStep.signIn && error.code == 'EMAIL_NOT_VERIFIED') {
        changeStep(
          _AccountStep.verify,
          message: 'Verify your email to sign in.',
        );
      } else if (step == _AccountStep.reset && error.code == 'INVALID_OTP') {
        changeStep(_AccountStep.resetCode, error: invalidCode);
      } else {
        setState(
          () => errorText = switch (error.code) {
            'INVALID_EMAIL_OR_PASSWORD' => 'Check your email and password.',
            'PASSWORD_REUSED' =>
              'Choose a different password from your current one.',
            'INVALID_OTP' ||
            'OTP_EXPIRED' ||
            'TOO_MANY_ATTEMPTS' => invalidCode,
            'USER_ALREADY_EXISTS' || 'USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL' =>
              'Try signing in or resetting your password.',
            _ when error.status == 429 =>
              'Too many attempts. Try again shortly.',
            _ => error.message,
          },
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => errorText = 'Could not reach the account service. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resendCode() async {
    final address = email.text.trim();
    final resettingPassword = step == _AccountStep.resetCode;
    if (busy || resendSeconds(address) > 0) return;
    setState(() {
      busy = true;
      feedback = null;
      errorText = null;
    });
    try {
      if (resettingPassword) {
        await requestResetCode(address);
        return;
      }
      await widget.api!.auth('email-otp/send-verification-otp', {
        'email': address,
        'type': 'email-verification',
      });
      if (mounted) {
        startCooldown(address);
        setState(() => feedback = 'A new verification code was requested.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => errorText = 'Could not request a new code. Try again shortly.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    for (final cooldown in codeCooldowns.values) {
      cooldown.timer.cancel();
    }
    name.dispose();
    email.dispose();
    password.dispose();
    confirmation.dispose();
    code.dispose();
    super.dispose();
  }

  Widget passwordStrength() => ValueListenableBuilder<TextEditingValue>(
    valueListenable: password,
    builder: (context, value, _) {
      final text = value.text;
      if (text.isEmpty) return const SizedBox.shrink();
      final length = text.runes.length;
      final predictable =
          text.length <= 256 &&
          RegExp(
            r'^(.+)\1{2,}$|^(password|qwerty|letmein|123456|admin)[0-9!@#$%^&*]*$',
            caseSensitive: false,
          ).hasMatch(text);
      final colors = Theme.of(context).colorScheme;
      final dark = colors.brightness == Brightness.dark;
      final (label, color, level) = switch ((length, predictable)) {
        (_, true) || (< 8, _) => (
          'Weak',
          dark ? const Color(0xffff8a85) : const Color(0xffd7565c),
          1,
        ),
        (< 15, _) => (
          'Moderate',
          dark ? const Color(0xffffd65b) : const Color(0xffbb8800),
          2,
        ),
        _ => (
          'Strong',
          dark ? const Color(0xff81d995) : const Color(0xff348449),
          3,
        ),
      };
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            ExcludeSemantics(
              child: Row(
                spacing: 5,
                children: [
                  for (var segment = 0; segment < 3; segment++)
                    Expanded(
                      child: LinearProgressIndicator(
                        value: segment < level ? 1 : 0,
                        color: color,
                        backgroundColor: colors.outlineVariant,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
            Semantics(
              liveRegion: true,
              child: Text(
                'Password strength: $label',
                style: lettering(13, color: colors.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget passwordField({bool confirm = false}) {
    final signingIn = step == _AccountStep.signIn;
    final visible = confirm ? showConfirmation : showPassword;
    final label = confirm
        ? 'Confirm password'
        : step == _AccountStep.reset
        ? 'New password'
        : 'Password';
    final done = confirm || !needsConfirmation;
    return TextFormField(
      controller: confirm ? confirmation : password,
      enabled: !busy,
      obscureText: !visible,
      autofillHints: [
        signingIn ? AutofillHints.password : AutofillHints.newPassword,
      ],
      textInputAction: done ? TextInputAction.done : TextInputAction.next,
      onFieldSubmitted: done ? (_) => submit() : null,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: IconButton(
          tooltip:
              '${visible ? 'Hide' : 'Show'} ${confirm ? 'confirmed password' : 'password'}',
          icon: Icon(
            visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          ),
          onPressed: busy
              ? null
              : () => setState(() {
                  if (confirm) {
                    showConfirmation = !visible;
                  } else {
                    showPassword = !visible;
                  }
                }),
        ),
      ),
      validator: (value) {
        if (confirm) {
          return value == password.text ? null : 'Passwords must match.';
        }
        if (value!.isEmpty) return 'Enter your password.';
        return !signingIn && value.length < 8
            ? 'Use at least 8 characters.'
            : null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (step) {
      _AccountStep.signIn => 'Sign in',
      _AccountStep.signUp => 'Create account',
      _AccountStep.verify => 'Verify email',
      _AccountStep.forgot => 'Reset password',
      _AccountStep.resetCode => 'Enter reset code',
      _AccountStep.reset => 'Set new password',
    };
    final action = switch (step) {
      _AccountStep.forgot => 'Send reset code',
      _AccountStep.resetCode => 'Verify code',
      _AccountStep.reset => 'Update password',
      _ => title,
    };
    final signingIn = step == _AccountStep.signIn;
    final onGuest = widget.onGuest;
    final enteringResetCode = step == _AccountStep.resetCode;
    final settingPassword = step == _AccountStep.reset;
    final seconds = hasCode ? resendSeconds(email.text.trim()) : 0;
    final countdown =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    final colors = Theme.of(context).colorScheme;
    final changeAppearance = widget.onAppearanceChanged;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              if (onGuest == null)
                TrackerPageHeader(
                  title: title,
                  leading: const BackButton(),
                  onAppearanceChanged: changeAppearance,
                ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 24,
                          ),
                          child: Panel(
                            child: AutofillGroup(
                              child: Form(
                                key: form,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 12,
                                  children: [
                                    if (onGuest != null) ...[
                                      const Center(child: BrandIcon(size: 64)),
                                      Text(
                                        brandName,
                                        style: lettering(
                                          26,
                                          weight: FontWeight.bold,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                    SpringPress(
                                      enabled: !busy,
                                      child: TextButton(
                                        onPressed: busy
                                            ? null
                                            : () => openPrivacyPolicy(context),
                                        child: const Text('Privacy policy'),
                                      ),
                                    ),
                                    if (widget.api != null) ...[
                                      if (onGuest != null &&
                                          (step == _AccountStep.forgot ||
                                              enteringResetCode ||
                                              settingPassword))
                                        Text(
                                          title,
                                          style: lettering(
                                            20,
                                            weight: FontWeight.bold,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                      if (step == _AccountStep.signUp)
                                        TextFormField(
                                          controller: name,
                                          enabled: !busy,
                                          autofillHints: const [
                                            AutofillHints.name,
                                          ],
                                          textInputAction: TextInputAction.next,
                                          decoration: const InputDecoration(
                                            labelText: 'Name',
                                          ),
                                          validator: (value) =>
                                              value!.trim().isEmpty
                                              ? 'Enter your name.'
                                              : null,
                                        ),
                                      if (!enteringResetCode &&
                                          !settingPassword)
                                        TextFormField(
                                          controller: email,
                                          enabled: !busy && !hasCode,
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          autofillHints: const [
                                            AutofillHints.email,
                                          ],
                                          textInputAction: TextInputAction.next,
                                          decoration: const InputDecoration(
                                            labelText: 'Email',
                                          ),
                                          validator: (value) =>
                                              _validAccountEmail(
                                                value?.trim() ?? '',
                                              )
                                              ? null
                                              : 'Enter a valid email.',
                                        ),
                                      if (enteringResetCode)
                                        Text(
                                          'Sent a reset code to ${email.text.trim()}.',
                                          textAlign: TextAlign.center,
                                        ),
                                      if (hasCode)
                                        TextFormField(
                                          controller: code,
                                          enabled: !busy,
                                          keyboardType: TextInputType.number,
                                          autofillHints: const [
                                            AutofillHints.oneTimeCode,
                                          ],
                                          decoration: const InputDecoration(
                                            labelText: 'Email code',
                                          ),
                                          validator: (value) =>
                                              value!.trim().isEmpty
                                              ? 'Enter the email code.'
                                              : null,
                                          textInputAction: TextInputAction.done,
                                          onFieldSubmitted: (_) => submit(),
                                        ),
                                      if (hasPassword)
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            passwordField(),
                                            if (needsConfirmation)
                                              passwordStrength(),
                                          ],
                                        ),
                                      if (needsConfirmation)
                                        passwordField(confirm: true),
                                      if (feedback case final message?)
                                        Semantics(
                                          liveRegion: true,
                                          child: Text(message),
                                        ),
                                      if (errorText case final message?)
                                        Semantics(
                                          liveRegion: true,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: colors.errorContainer,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.all(10),
                                              child: Text(
                                                message,
                                                style: TextStyle(
                                                  color:
                                                      colors.onErrorContainer,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      SpringPress(
                                        enabled: !busy,
                                        child: FilledButton(
                                          onPressed: busy ? null : submit,
                                          child: Text(
                                            busy ? 'Please wait…' : action,
                                          ),
                                        ),
                                      ),
                                      if (signingIn) ...[
                                        SpringPress(
                                          enabled: !busy,
                                          child: TextButton(
                                            onPressed: busy
                                                ? null
                                                : () => changeStep(
                                                    _AccountStep.signUp,
                                                  ),
                                            child: const Text('Create account'),
                                          ),
                                        ),
                                        SpringPress(
                                          enabled: !busy,
                                          child: TextButton(
                                            onPressed: busy
                                                ? null
                                                : () => changeStep(
                                                    _AccountStep.forgot,
                                                  ),
                                            child: const Text(
                                              'Forgot password?',
                                            ),
                                          ),
                                        ),
                                      ] else ...[
                                        if (step == _AccountStep.verify ||
                                            enteringResetCode)
                                          SpringPress(
                                            enabled: !busy,
                                            child: TextButton(
                                              onPressed: busy || seconds > 0
                                                  ? null
                                                  : resendCode,
                                              child: Text(
                                                seconds > 0
                                                    ? 'Resend code in $countdown'
                                                    : 'Resend code',
                                              ),
                                            ),
                                          ),
                                        if (enteringResetCode)
                                          SpringPress(
                                            enabled: !busy,
                                            child: TextButton(
                                              onPressed: busy
                                                  ? null
                                                  : () => changeStep(
                                                      _AccountStep.forgot,
                                                    ),
                                              child: const Text('Change email'),
                                            ),
                                          ),
                                        SpringPress(
                                          enabled: !busy,
                                          child: TextButton(
                                            onPressed: busy
                                                ? null
                                                : () => changeStep(
                                                    _AccountStep.signIn,
                                                  ),
                                            child: const Text(
                                              'Back to sign in',
                                            ),
                                          ),
                                        ),
                                      ],
                                    ] else
                                      const Text(
                                        'Account sign-in is unavailable in this build.',
                                        textAlign: TextAlign.center,
                                      ),
                                    if (onGuest != null) ...[
                                      const Divider(),
                                      SpringPress(
                                        enabled: !busy,
                                        child: OutlinedButton(
                                          onPressed: busy ? null : onGuest,
                                          child: const Text(
                                            'Continue as guest',
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (onGuest != null && changeAppearance != null)
                      PositionedDirectional(
                        top: 10,
                        end: 14,
                        child: AppearanceButton(onChanged: changeAppearance),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
