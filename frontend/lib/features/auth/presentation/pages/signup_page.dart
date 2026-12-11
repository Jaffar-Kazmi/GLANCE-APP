import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/validators.dart';
import 'package:glance_app/features/auth/presentation/widgets/ecg_line.dart';
import 'package:glance_app/features/auth/presentation/widgets/password_strength_indicator.dart';
import 'package:glance_app/shared/widgets/app_checkbox.dart';
import 'package:glance_app/shared/widgets/app_text_field.dart';
import 'package:glance_app/shared/widgets/google_button.dart';
import 'package:glance_app/shared/widgets/password_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';

/// Signup screen (UI only). AuthBloc will pass the callbacks later.
class SignupPage extends StatefulWidget {
  const SignupPage({
    super.key,
    this.onSignUp,
    this.onGoogleSignUp,
    this.onSignIn,
  });

  final Future<void> Function(String fullName, String email, String password)?
      onSignUp;
  /// "Continue with Google" (FR-1.1 / FR-1.4). Async so the screen can show
  /// its loading state while the Google sheet + backend call run.
  final Future<void> Function()? onGoogleSignUp;
  final VoidCallback? onSignIn;

  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  // Layout numbers (logical pixels, below the status bar)
  static const double _headerHeight = 150;
  static const double _logoTop = 16;
  static const double _cardTop = 112;
  static const double _logoAspect = 3.094;

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();

  bool _acceptedTerms = false;
  bool _showTermsError = false;
  bool _isLoading = false;

  /// Runs the Google flow with the buttons disabled (no double taps).
  Future<void> _google() async {
    setState(() => _isLoading = true);
    try {
      await widget.onGoogleSignUp!();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final bool formOk = _formKey.currentState?.validate() ?? false;
    if (!_acceptedTerms) setState(() => _showTermsError = true);
    if (!formOk || !_acceptedTerms) return;

    setState(() => _isLoading = true);
    try {
      final handler = widget.onSignUp;
      if (handler != null) {
        await handler(
          _nameController.text.trim(),
          _emailController.text.trim(),
          _passwordController.text,
        );
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        _showMessage('Signup screen is ready. Connect it to AuthBloc next.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final double top = media.padding.top;
    final double logoWidth = math.min(media.size.width - 120, 200.0);
    final double logoHeight = logoWidth / _logoAspect;
    // Fixed height of the content area (does NOT shrink when the keyboard
    // opens), so the page fits one screen and only scrolls with the keyboard.
    final double areaH =
        media.size.height - media.viewPadding.bottom - top - _cardTop;
    final double contentW = math.min(media.size.width - 40, 440.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Stack(
          children: [
            // Dark header, heartbeat line already drawn
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top + _headerHeight,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: AppColors.headerGradient,
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(36),
                  ),
                ),
                child: EcgLine(
                  progress: const AlwaysStoppedAnimation<double>(1),
                  baselineY: top + 100,
                  amplitude: 14,
                ),
              ),
            ),

            // Logo
            Positioned(
              top: top + _logoTop,
              left: 0,
              right: 0,
              child: Center(
                child: Image.asset(
                  'assets/images/glance_logo_white.png',
                  width: logoWidth,
                  height: logoHeight,
                  fit: BoxFit.contain,
                  semanticLabel: 'GLANCE logo',
                ),
              ),
            ),

            // Everything below the logo fits ONE screen (auto-scaled down on
            // small phones). Scrolling only happens while the keyboard is open.
            Positioned.fill(
              top: top + _cardTop,
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: SizedBox(
                    height: areaH,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        width: contentW,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: 1),
                          duration: media.disableAnimations
                              ? Duration.zero
                              : const Duration(milliseconds: 500),
                          curve: Curves.easeOut,
                          builder: (context, value, child) =>
                              Opacity(opacity: value, child: child),
                          child: Column(
                            children: [
                              _buildCard(),
                              const SizedBox(height: 10),
                              _buildSignInRow(),
                              const SizedBox(height: 10),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Back button (only when there is a previous screen)
            if (Navigator.of(context).canPop())
              Positioned(
                top: top + 4,
                left: 4,
                child: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  tooltip: 'Back',
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withAlpha(36),
            blurRadius: 40,
            offset: const Offset(0, 18),
          ),
          BoxShadow(
            color: AppColors.primaryDeep.withAlpha(16),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Create your account',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: AppColors.primaryDeep,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Set up GLANCE to start screening patients.',
            style: TextStyle(fontSize: 14.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          AutofillGroup(
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  AppTextField(
                    label: 'Full name',
                    hint: 'Your full name',
                    icon: Icons.person_outline_rounded,
                    controller: _nameController,
                    validator: Validators.fullName,
                    keyboardType: TextInputType.name,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    enabled: !_isLoading,
                    onFieldSubmitted: (_) => _emailFocus.requestFocus(),
                  ),
                  const SizedBox(height: 13),
                  AppTextField(
                    label: 'Email address',
                    hint: 'name@hospital.com',
                    icon: Icons.mail_outline_rounded,
                    controller: _emailController,
                    focusNode: _emailFocus,
                    validator: Validators.email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    enabled: !_isLoading,
                    onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                  ),
                  const SizedBox(height: 13),
                  PasswordField(
                    controller: _passwordController,
                    focusNode: _passwordFocus,
                    hint: 'Create a password',
                    validator: Validators.newPassword,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.newPassword],
                    enabled: !_isLoading,
                    onFieldSubmitted: (_) => _confirmFocus.requestFocus(),
                  ),
                  PasswordStrengthIndicator(controller: _passwordController),
                  const SizedBox(height: 13),
                  PasswordField(
                    controller: _confirmController,
                    focusNode: _confirmFocus,
                    label: 'Confirm password',
                    hint: 'Re-enter your password',
                    validator: (value) => Validators.confirmPassword(
                      value,
                      _passwordController.text,
                    ),
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                    enabled: !_isLoading,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 13),
          AppCheckbox(
            value: _acceptedTerms,
            hasError: _showTermsError,
            onChanged: (v) => setState(() {
              _acceptedTerms = v;
              if (v) _showTermsError = false;
            }),
            child: const Text.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
                children: [
                  TextSpan(text: 'I agree to the '),
                  TextSpan(
                    text: 'Terms of Use',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  TextSpan(text: ' and '),
                  TextSpan(
                    text: 'Privacy Policy',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_showTermsError)
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 30),
              child: Text(
                'Accept the terms to create your account',
                style: TextStyle(fontSize: 12.5, color: AppColors.error),
              ),
            ),
          const SizedBox(height: 14),
          PrimaryButton(
            label: 'Create account',
            isLoading: _isLoading,
            onPressed: _submit,
          ),
          const SizedBox(height: 14),
          Row(
            children: const [
              Expanded(child: Divider(color: AppColors.border, height: 1)),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Text(
                  'or',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              Expanded(child: Divider(color: AppColors.border, height: 1)),
            ],
          ),
          const SizedBox(height: 14),
          GoogleButton(
            label: 'Sign up with Google',
            onPressed: _isLoading
                ? null
                : (widget.onGoogleSignUp == null
                    ? () => _showMessage('Google sign-up will be connected later.')
                    : _google),
          ),
        ],
      ),
    );
  }

  Widget _buildSignInRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'Already have an account?',
          style: TextStyle(fontSize: 14.5, color: AppColors.textSecondary),
        ),
        TextButton(
          onPressed: _isLoading
              ? null
              : (widget.onSignIn ?? () => Navigator.of(context).maybePop()),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primaryDeep,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          child: const Text('Sign in'),
        ),
      ],
    );
  }
}
