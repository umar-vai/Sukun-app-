import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sukun_life/core/auth/auth_providers.dart';
import 'package:sukun_life/core/auth/public_signin_gateway.dart';
import 'package:sukun_life/core/config/app_environment.dart';
import 'package:sukun_life/core/widgets/brand_logo.dart';
import 'package:sukun_life/core/widgets/sukun_design.dart';
import 'package:sukun_life/app/theme/sukun_colors.dart';
import 'package:sukun_life/app/theme/sukun_tones.dart';
import 'package:sukun_life/features/auth/domain/auth_inputs.dart';
import 'package:sukun_life/features/auth/presentation/google_oauth_button.dart';
import 'package:sukun_life/core/errors/friendly_failures.dart';
import 'package:sukun_life/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  bool _googleStarting = false;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _openPrivacyPolicy() async {
    try {
      final opened = await launchUrl(
        Uri.https('app.sukunlife.com', '/privacy-policy.html'),
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
    } catch (_) {
      // A failed browser handoff must not block sign-in.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('লিংক খোলা যাচ্ছে না। আবার চেষ্টা করুন।')),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _submitting) return;
    setState(() => _submitting = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .signIn(
            identifier: _identifierController.text,
            password: _passwordController.text,
          );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(FriendlyFailures.signIn(context))));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _signInGoogle() async {
    if (_googleStarting || !AppEnvironment.googleOAuthEnabled) return;
    setState(() => _googleStarting = true);
    try {
      await ref.read(publicSignInGatewayProvider).signInWithGoogle();
      // Wait for a verified Supabase session in onAuthStateChange.
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Google লগইন শুরু করা যায়নি। আবার চেষ্টা করুন।'),
        ),
      );
    } finally {
      if (mounted) setState(() => _googleStarting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton.outlined(
                      style: IconButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        foregroundColor: Theme.of(context)
                            .colorScheme
                            .secondary,
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: copy?.goBack ?? 'ফিরে যান',
                    ),
                  ),
                  const SizedBox(height: 4),
                  // One calm Mist hero: the official logo sits untouched on
                  // a white tile so it is never recolored or cropped.
                  Container(
                    key: const Key('login-brand-hero'),
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                    decoration: BoxDecoration(
                      color: context.tones.tint,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: SukunColors.nightNavy.withValues(
                                  alpha: 0.08,
                                ),
                                blurRadius: 30,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: const SukunLifeLogo(height: 68),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          copy?.signInWelcome ?? 'স্বাগতম',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: context.tones.ink,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  SukunSurface(
                    padding: const EdgeInsets.all(22),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            copy?.signInDetails ?? 'অ্যাকাউন্টে প্রবেশ',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            copy?.signInIdentifierHelp ?? 'রোগী নম্বর, ফোন নম্বর বা অ্যাডমিনের ইমেইল দিন।',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: context.tones.muted),
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            controller: _identifierController,
                            autofillHints: const [AutofillHints.username],
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText:
                                  copy?.signInIdentifier ??
                                  'রোগী নম্বর, ফোন বা ইমেইল',
                              prefixIcon: const Icon(
                                Icons.person_outline_rounded,
                              ),
                            ),
                            validator: (value) =>
                                validateSignInIdentifier(value) == null
                                ? null
                                : (copy?.signInIdentifierError ??
                                      'রোগী নম্বর, ফোন নম্বর বা ইমেইল ঠিকভাবে লিখুন।'),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscure,
                            autofillHints: const [AutofillHints.password],
                            onFieldSubmitted: (_) => _submit(),
                            decoration: InputDecoration(
                              labelText: copy?.password ?? 'পাসওয়ার্ড',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                              ),
                              suffixIcon: IconButton(
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                tooltip: _obscure
                                    ? (copy?.showPassword ?? 'পাসওয়ার্ড দেখুন')
                                    : (copy?.hidePassword ?? 'পাসওয়ার্ড লুকান'),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: (value) =>
                                validateAccountPassword(value) == null
                                ? null
                                : (copy?.passwordError ??
                                      'পাসওয়ার্ডে ৮ থেকে ৭২টি অক্ষর থাকতে হবে।'),
                          ),
                          const SizedBox(height: 20),
                          FilledButton.icon(
                            onPressed:
                                !AppEnvironment.isSupabaseConfigured ||
                                    _submitting
                                ? null
                                : _submit,
                            icon: _submitting
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.arrow_forward_rounded),
                            label: Text(
                              _submitting
                                  ? (copy?.signingIn ?? 'প্রবেশ করা হচ্ছে…')
                                  : (copy?.continueSecurely ?? 'প্রবেশ করুন'),
                            ),
                          ),
                          if (!AppEnvironment.isSupabaseConfigured) ...[
                            const SizedBox(height: 12),
                            Text(
                              copy?.signInNotConfigured ??
                                  'লগইন এখন উপলব্ধ নয়।',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (AppEnvironment.emailOtpEnabled) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/login/otp?channel=email'),
                      icon: const Icon(Icons.mail_outline_rounded),
                      label: const Text('ইমেইলে কোড দিয়ে লগইন'),
                    ),
                  ],
                  if (AppEnvironment.phoneOtpEnabled) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/login/otp?channel=phone'),
                      icon: const Icon(Icons.sms_outlined),
                      label: const Text('ফোনে কোড দিয়ে লগইন'),
                    ),
                  ],
                  if (AppEnvironment.googleOAuthEnabled) ...[
                    const SizedBox(height: 8),
                    GoogleOAuthButton(
                      key: const Key('login-google-oauth'),
                      onPressed: _googleStarting ? null : _signInGoogle,
                      starting: _googleStarting,
                      label: _googleStarting
                          ? 'Google লগইন শুরু হচ্ছে…'
                          : 'Google দিয়ে লগইন',
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => context.push('/register'),
                    child: const Text('নতুন অ্যাকাউন্ট তৈরি করুন'),
                  ),
                  TextButton(
                    key: const Key('login-privacy-policy'),
                    onPressed: _openPrivacyPolicy,
                    child: const Text('গোপনীয়তা নীতি'),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 17,
                        color: context.tones.strong,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          copy?.patientDataPrivate ??
                              'আপনার ব্যক্তিগত তথ্য সুরক্ষিত রাখা হয়।',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
