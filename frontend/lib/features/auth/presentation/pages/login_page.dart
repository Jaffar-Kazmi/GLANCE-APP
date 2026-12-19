import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:glance_app/core/theme/app_colors.dart';
import 'package:glance_app/core/utils/validators.dart';
import 'package:glance_app/app.dart' show buildSignupPage;
import 'package:glance_app/features/auth/presentation/widgets/ecg_line.dart';
import 'package:glance_app/shared/widgets/app_text_field.dart';
import 'package:glance_app/shared/widgets/google_button.dart';
import 'package:glance_app/shared/widgets/password_field.dart';
import 'package:glance_app/shared/widgets/primary_button.dart';
import 'package:glance_app/shared/widgets/secondary_button.dart';

/// Login screen (UI only).
///
/// No API or business logic lives here. Later, AuthBloc will pass the
/// callbacks below. Until then the buttons show a small message.
class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    this.onLogin,
    this.onGoogleLogin,
    this.onForgotPassword,
    this.onCreateAccount,
    this.canUseBiometric,
    this.onBiometricLogin,
    this.initialEmail,
    this.initialRememberMe = false,
  });

  /// "Remember me" pre-fills ONLY the e-mail (FR-1.5). It never skips login.
  final String? initialEmail;
  final bool initialRememberMe;

  final Future<void> Function(String email, String password, bool rememberMe)?
      onLogin;
  /// "Continue with Google" (FR-1.1 / FR-1.4). Async so the screen can show
  /// its loading state while the Google sheet + backend call run.
  final Future<void> Function()? onGoogleLogin;
  final VoidCallback? onForgotPassword;
  final VoidCallback? onCreateAccount;

  /// Asks: is fingerprint unlock turned on AND usable on this phone?
  /// The fingerprint button is shown only when this returns true.
  final Future<bool> Function()? canUseBiometric;

  /// Runs the fingerprint scan and logs in if it matches.
  final Future<void> Function()? onBiometricLogin;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  // Layout numbers (logical pixels, below the status bar)
  static const double _headerHeight = 190;
  static const double _logoTop = 20;
  static const double _cardTop = 140;
  static const double _logoAspect = 3.094; // width / height of the logo image

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();

  late final AnimationController _intro;
  late final Animation<double> _logoFade;
  late final Animation<double> _ecgProgress;
  late final Animation<double> _contentFade;
  late final Animation<Offset> _contentSlide;

  bool _rememberMe = false;
  bool _isLoading = false;

  /// Runs the Google flow with the buttons disabled (no double taps).
  Future<void> _google() async {
    setState(() => _isLoading = true);
    try {
      await widget.onGoogleLogin!();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
  bool _introStarted = false;
  bool _showBiometric = false;

  @override
  void initState() {
    super.initState();
    _emailController.text = widget.initialEmail ?? '';
    _rememberMe = widget.initialRememberMe;
    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    );
    _logoFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.0, 0.3, curve: Curves.easeOut),
    );
    _ecgProgress = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.1, 0.75, curve: Curves.easeInOutCubic),
    );
    _contentFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.45, 1.0, curve: Curves.easeOut),
    );
    _contentSlide = Tween<Offset>(
      begin: const Offset(0, 0.03),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0.45, 1.0, curve: Curves.easeOutCubic),
      ),
    );
    _checkBiometric();
  }

  Future<void> _checkBiometric() async {
    final check = widget.canUseBiometric;
    if (check == null) return;
    bool ok = false;
    try {
      ok = await check();
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() => _showBiometric = ok);
  }

  Future<void> _biometricLogin() async {
    final handler = widget.onBiometricLogin;
    if (handler == null) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);
    try {
      await handler();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_introStarted) return;
    _introStarted = true;
    // Respect "reduce motion" system setting.
    if (MediaQuery.of(context).disableAnimations) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  void _openSignup() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => buildSignupPage()),
    );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);
    try {
      final handler = widget.onLogin;
      if (handler != null) {
        await handler(
          _emailController.text.trim(),
          _passwordController.text,
          _rememberMe,
        );
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        _showMessage('Login screen is ready. Connect it to AuthBloc next.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final double top = media.padding.top;
    final double logoWidth = math.min(media.size.width - 72, 230.0);
    final double logoHeight = logoWidth / _logoAspect;
    // Fixed height of the content area (does NOT shrink when the keyboard
    // opens), so the page fits one screen and only scrolls with the keyboard.
    final double areaH =
        media.size.height - media.viewPadding.bottom - top - _cardTop;
    final double contentW = math.min(media.size.width - 40, 440.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light, // light icons on the dark header
      child: Scaffold(
        body: Stack(
          children: [
            // Dark header with the heartbeat line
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
                  progress: _ecgProgress,
                  baselineY: top + 116,
                ),
              ),
            ),

            // Logo
            Positioned(
              top: top + _logoTop,
              left: 0,
              right: 0,
              child: Center(
                child: FadeTransition(
                  opacity: _logoFade,
                  child: Image.asset(
                    'assets/images/glance_logo_white.png',
                    width: logoWidth,
                    height: logoHeight,
                    fit: BoxFit.contain,
                    semanticLabel: 'GLANCE logo',
                  ),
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
                        child: FadeTransition(
                          opacity: _contentFade,
                          child: SlideTransition(
                            position: _contentSlide,
                            child: Column(
                              children: [
                                _buildCard(),
                                const SizedBox(height: 12),
                                _buildCreateAccountRow(),
                                const SizedBox(height: 6),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 12),
                                  child: Text(
                                    'GLANCE supports screening and does not '
                                    'replace a clinician’s diagnosis.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      height: 1.45,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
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
            'Sign in',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: AppColors.primaryDeep,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Continue to your screening dashboard.',
            style: TextStyle(
              fontSize: 14.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          AutofillGroup(
            child: Form(
              key: _formKey,
              child: Column(
                children: [
                  AppTextField(
                    label: 'Email address',
                    hint: 'name@hospital.com',
                    icon: Icons.mail_outline_rounded,
                    controller: _emailController,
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
                    validator: Validators.requiredPassword,
                    textInputAction: TextInputAction.done,
                    enabled: !_isLoading,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _RememberMe(
                value: _rememberMe,
                onChanged: (v) => setState(() => _rememberMe = v),
              ),
              TextButton(
                onPressed: _isLoading
                    ? null
                    : (widget.onForgotPassword ??
                        () => _showMessage(
                              'Forgot password screen is coming next.',
                            )),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Forgot password?'),
              ),
            ],
          ),
          const SizedBox(height: 13),
          PrimaryButton(
            label: 'Sign in',
            isLoading: _isLoading,
            onPressed: _submit,
          ),
          if (_showBiometric) ...[
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'Sign in with fingerprint',
              icon: Icons.fingerprint_rounded,
              onPressed: _isLoading ? null : _biometricLogin,
            ),
          ],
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
            onPressed: _isLoading
                ? null
                : (widget.onGoogleLogin == null
                    ? () => _showMessage('Google sign-in will be connected later.')
                    : _google),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateAccountRow() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'New to GLANCE?',
          style: TextStyle(fontSize: 14.5, color: AppColors.textSecondary),
        ),
        TextButton(
          onPressed: _isLoading
              ? null
              : (widget.onCreateAccount ?? _openSignup),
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
          child: const Text('Create account'),
        ),
      ],
    );
  }
}

/// Small custom checkbox with the "Remember me" label.
class _RememberMe extends StatelessWidget {
  const _RememberMe({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: value,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: value ? AppColors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: value ? AppColors.primary : AppColors.borderStrong,
                    width: 1.6,
                  ),
                ),
                child: value
                    ? const Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              const Text(
                'Remember me',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
