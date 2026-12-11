import 'package:material_ui/material_ui.dart';

import 'account_api.dart';
import 'design.dart';
import 'privacy_page.dart';

enum _AccountStep { signIn, signUp, verify, forgot, reset }

class AccountPage extends StatefulWidget {
  const AccountPage({super.key, required this.api});

  final AccountApi api;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final code = TextEditingController();
  var step = _AccountStep.signIn;
  bool busy = false;
  String? feedback;
  bool get hasPassword => switch (step) {
    _AccountStep.signIn || _AccountStep.signUp || _AccountStep.reset => true,
    _ => false,
  };
  bool get hasCode => step == _AccountStep.verify || step == _AccountStep.reset;

  void changeStep(_AccountStep next, {String? message}) => setState(() {
    step = next;
    feedback = message;
    code.clear();
  });

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    final address = email.text.trim();
    final credentials = {'email': address, 'password': password.text};
    try {
      switch (step) {
        case _AccountStep.signIn:
          await widget.api.auth('sign-in/email', credentials);
        case _AccountStep.signUp:
          await widget.api.auth('sign-up/email', {
            ...credentials,
            'name': name.text.trim(),
          });
        case _AccountStep.verify:
          await widget.api.auth('email-otp/verify-email', {
            'email': address,
            'otp': code.text.trim(),
          });
        case _AccountStep.forgot:
          await widget.api.auth('email-otp/request-password-reset', {
            'email': address,
          });
          if (mounted) {
            changeStep(
              _AccountStep.reset,
              message:
                  'If the email has an account, a reset code is on its way.',
            );
          }
          return;
        case _AccountStep.reset:
          await widget.api.auth('email-otp/reset-password', {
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
      final user = await widget.api.session();
      if (!mounted) return;
      if (user != null) {
        Navigator.pop(context, user);
      } else if (step == _AccountStep.signUp) {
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
          () => feedback = 'The session could not be opened. Please try again.',
        );
      }
    } on AccountException catch (error) {
      if (!mounted) return;
      if (step == _AccountStep.signIn && error.code == 'EMAIL_NOT_VERIFIED') {
        changeStep(
          _AccountStep.verify,
          message: 'Verify your email to sign in.',
        );
      } else {
        setState(
          () => feedback = switch (error.code) {
            'INVALID_EMAIL_OR_PASSWORD' => 'Check your email and password.',
            'INVALID_OTP' ||
            'OTP_EXPIRED' => 'The code is incorrect or expired.',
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
          () => feedback = 'Could not reach the account service. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resendCode() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.api.auth('email-otp/send-verification-otp', {
        'email': email.text.trim(),
        'type': 'email-verification',
      });
      if (mounted) {
        setState(() => feedback = 'A new verification code was requested.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => feedback = 'Could not request a new code. Try again shortly.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (step) {
      _AccountStep.signIn => 'Sign in',
      _AccountStep.signUp => 'Create account',
      _AccountStep.verify => 'Verify email',
      _AccountStep.forgot => 'Reset password',
      _AccountStep.reset => 'Set new password',
    };
    final signingIn = step == _AccountStep.signIn;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: Panel(
                  child: AutofillGroup(
                    child: Form(
                      key: form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        spacing: 12,
                        children: [
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => openPrivacyPolicy(context),
                            child: const Text('Privacy policy'),
                          ),
                          if (step == _AccountStep.signUp)
                            TextFormField(
                              controller: name,
                              enabled: !busy,
                              autofillHints: const [AutofillHints.name],
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Name',
                              ),
                              validator: (value) => value!.trim().isEmpty
                                  ? 'Enter your name.'
                                  : null,
                            ),
                          TextFormField(
                            controller: email,
                            enabled: !busy && !hasCode,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                            ),
                            validator: (value) =>
                                RegExp(r'^\S+@\S+\.\S+$')
                                    .hasMatch(value!.trim())
                                ? null
                                : 'Enter a valid email.',
                          ),
                          if (hasCode)
                            TextFormField(
                              controller: code,
                              enabled: !busy,
                              keyboardType: TextInputType.number,
                              autofillHints: const [AutofillHints.oneTimeCode],
                              decoration: const InputDecoration(
                                labelText: 'Email code',
                              ),
                              validator: (value) => value!.trim().isEmpty
                                  ? 'Enter the email code.'
                                  : null,
                            ),
                          if (hasPassword)
                            TextFormField(
                              controller: password,
                              enabled: !busy,
                              obscureText: true,
                              autofillHints: [
                                signingIn
                                    ? AutofillHints.password
                                    : AutofillHints.newPassword,
                              ],
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => submit(),
                              decoration: InputDecoration(
                                labelText: step == _AccountStep.reset
                                    ? 'New password'
                                    : 'Password',
                              ),
                              validator: (value) => value!.isEmpty
                                  ? 'Enter your password.'
                                  : !signingIn && value.length < 8
                                  ? 'Use at least 8 characters.'
                                  : null,
                            ),
                          if (feedback case final message?)
                            Semantics(liveRegion: true, child: Text(message)),
                          FilledButton(
                            onPressed: busy ? null : submit,
                            child: Text(busy ? 'Please wait…' : title),
                          ),
                          if (signingIn) ...[
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => changeStep(_AccountStep.signUp),
                              child: const Text('Create account'),
                            ),
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () {
                                      password.clear();
                                      changeStep(_AccountStep.forgot);
                                    },
                              child: const Text('Forgot password?'),
                            ),
                          ] else ...[
                            if (step == _AccountStep.verify)
                              TextButton(
                                onPressed: busy ? null : resendCode,
                                child: const Text('Resend code'),
                              ),
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => changeStep(_AccountStep.signIn),
                              child: const Text('Back to sign in'),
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
        ),
      ),
    );
  }
}
