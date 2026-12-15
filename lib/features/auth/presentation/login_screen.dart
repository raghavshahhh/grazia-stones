import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:convert';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:grazia_stones/core/config/env_config.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:grazia_stones/shared/theme/theme_provider.dart';
import 'package:grazia_stones/shared/widgets/grazia_text_field.dart';
import 'package:grazia_stones/shared/widgets/grazia_button.dart';
import 'package:grazia_stones/core/di.dart';
import 'package:grazia_stones/config/router.dart' show guestModeProvider;
import 'package:grazia_stones/core/utils/user_friendly_error.dart';
import 'package:grazia_stones/core/services/storage_service.dart';
import 'package:grazia_stones/shared/widgets/grazia_logo.dart';
import 'package:grazia_stones/shared/widgets/google_brand_logo.dart';

/// Google works everywhere: the native SDK when the client IDs are in .env, else Supabase's browser flow.
bool googleSignInAvailable() => true;

/// Sign in with Apple on iPhone (App Store guideline 4.8 requires it next to Google there). Runner has the
/// com.apple.developer.applesignin entitlement and Supabase's Apple provider takes client id
/// com.graziastones.graziaStones (native ID-token flow, no web secret needed).
const _appleSignInReady = true;
bool appleSignInAvailable({
  TargetPlatform? platform,
  bool web = kIsWeb,
  bool ready = _appleSignInReady,
}) =>
    ready && !web && (platform ?? defaultTargetPlatform) == TargetPlatform.iOS;

/// 10-digit Indian mobile (an optional +91 / 0 in front is fine).
String? validateIndianMobile(String? v) {
  final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
  final local = digits.length == 12 && digits.startsWith('91')
      ? digits.substring(2)
      : (digits.length == 11 && digits.startsWith('0') ? digits.substring(1) : digits);
  return RegExp(r'^[6-9]\d{9}$').hasMatch(local) ? null : 'Enter a valid 10-digit mobile number';
}

/// Phone OTP shows only once Supabase Auth has phone on (Auth > Providers > Phone, code delivered on WhatsApp by
/// the Send SMS hook api/send-otp-whatsapp.js), so switching it on
/// needs no app update. Any failure = hidden, never a dead "Send OTP" button.
Future<bool> phoneLoginEnabled() async {
  try {
    final env = EnvConfig();
    final res = await http
        .get(Uri.parse('${env.supabaseUrl}/auth/v1/settings'), headers: {'apikey': env.supabasePublishableKey})
        .timeout(const Duration(seconds: 6));
    final body = jsonDecode(res.body);
    return res.statusCode == 200 && body is Map && body['external'] is Map && body['external']['phone'] == true;
  } catch (_) {
    return false;
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();
  final _codeFocusNode = FocusNode();

  bool _isLoading = false;
  String? _errorMessage;
  String? _sentTo; // the number the code went to; null = still on the number step
  int _resendIn = 0;
  bool _phoneEnabled = false;
  Timer? _resendTimer;

  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _shakeAnimation = Tween<double>(begin: 0, end: 10).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticIn),
    );
    phoneLoginEnabled().then((on) {
      if (mounted && on) setState(() => _phoneEnabled = true);
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    _codeFocusNode.dispose();
    _resendTimer?.cancel();
    _shakeController.dispose();
    super.dispose();
  }

  void _triggerShake() {
    _shakeController.forward().then((_) => _shakeController.reverse());
  }

  void _navigateAfterAuth() {
    final state = GoRouterState.of(context);
    final redirectPath = state.uri.queryParameters['redirect'];
    if (redirectPath != null && redirectPath.isNotEmpty) {
      context.go(redirectPath);
    } else {
      context.go('/home');
    }
  }

  Future<void> _sendCode() async {
    if (!_formKey.currentState!.validate()) {
      _triggerShake();
      return;
    }
    final phone = _phoneController.text.trim();
    HapticFeedback.mediumImpact();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authRiverpodProvider.notifier).sendPhoneOtp(phone);
      if (!mounted) return;
      _codeController.clear();
      setState(() {
        _isLoading = false;
        _sentTo = phone;
      });
      _startResendTimer();
      _codeFocusNode.requestFocus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = UserFriendlyError.from(e, fallbackMessage: 'Could not send the code. Please try again.').message;
      });
      _triggerShake();
    }
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendIn = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _resendIn <= 1) {
        t.cancel();
        if (mounted) setState(() => _resendIn = 0);
        return;
      }
      setState(() => _resendIn--);
    });
  }

  Future<void> _verifyCode() async {
    final code = _codeController.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _errorMessage = 'Enter the 6-digit code we sent you.');
      _triggerShake();
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    await ref.read(authRiverpodProvider.notifier).verifyPhoneOtp(_sentTo!, code);
    if (!mounted) return;
    final state = ref.read(authRiverpodProvider);
    setState(() => _isLoading = false);
    if (state.isLoggedIn) {
      _navigateAfterAuth();
    } else {
      setState(() => _errorMessage = UserFriendlyError.from(
            state.error,
            fallbackMessage: 'That code is wrong or has expired. Check it or send a new one.',
          ).message);
      _triggerShake();
    }
  }

  void _changeNumber() {
    _resendTimer?.cancel();
    setState(() {
      _sentTo = null;
      _resendIn = 0;
      _errorMessage = null;
    });
  }

  Future<void> _signInWithGoogle() => _socialSignIn(
    'Google',
    ref.read(authRiverpodProvider.notifier).signInWithGoogle,
  );
  /// Browse signed out. Account-only screens (cart, orders, saved designs, AI renders) still bring the user back here.
  void _continueAsGuest() {
    HapticFeedback.selectionClick();
    unawaited(StorageService.instance.saveGuestMode(true));
    ref.read(guestModeProvider.notifier).state = true;
    context.go('/home');
  }

  Future<void> _signInWithApple() => _socialSignIn(
    'Apple',
    ref.read(authRiverpodProvider.notifier).signInWithApple,
  );

  /// Google on Android/iOS without native client IDs opens the browser and finishes through the
  /// graziastones://auth-callback deep link: the router then leaves Login on its own (authRedirect).
  Future<void> _socialSignIn(
    String name,
    Future<void> Function() signIn,
  ) async {
    HapticFeedback.mediumImpact();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await signIn();
      final state = ref.read(authRiverpodProvider);
      if (state.isLoggedIn) {
        unawaited(
          StorageService.instance.saveClientProfile(
            email: (state.userEmail?.isNotEmpty ?? false)
                ? state.userEmail
                : null,
            name: state.userName != 'Guest User' ? state.userName : null,
          ),
        );
      }
      if (mounted) {
        setState(() => _isLoading = false);
        if (state.isLoggedIn) {
          _navigateAfterAuth();
        } else if (state.error != null) {
          setState(
            () => _errorMessage = UserFriendlyError.from(
              state.error,
              fallbackMessage:
                  '$name sign-in could not be completed. Please try again.',
            ).message,
          );
          _triggerShake();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = UserFriendlyError.from(
            e,
            fallbackMessage: '$name sign-in failed. Please try again.',
          ).message;
        });
        _triggerShake();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ref.watch(themePaletteProvider);

    // Dark screen: light status-bar icons (they were dark on near-black).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0D0D0C),
        body: Stack(
          children: [
            // ── 1. Architectural Luxury Stone Background Image ──
            Positioned.fill(
              child: Image.asset(
                'assets/images/brand_real/auth_relief_touch.jpg',
                fit: BoxFit.cover,
                alignment: Alignment.center,
                errorBuilder: (_, _, _) =>
                    Container(color: const Color(0xFF0D0D0C)),
              ),
            ),

            // ── 2. Atmospheric Dark Luxury Vignette & Gradient Overlay ──
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF0D0D0C).withValues(alpha: 0.70),
                      const Color(0xFF0D0D0C).withValues(alpha: 0.88),
                      const Color(0xFF0D0D0C).withValues(alpha: 0.98),
                      const Color(0xFF0D0D0C),
                    ],
                    stops: const [0.0, 0.35, 0.75, 1.0],
                  ),
                ),
              ),
            ),

            // ── 3. Subtle Golden Ambient Glow Behind Form ──
            Positioned(
              top: 70,
              left: MediaQuery.of(context).size.width / 2 - 130,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFD4AF37).withValues(alpha: 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // ── 4. Main Scrollable Content ──
            SafeArea(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 12),

                      // Top Bar: Back Button only (Guest options removed)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    width: 0.8,
                                  ),
                                ),
                                child: IconButton(
                                  onPressed: () {
                                    if (context.canPop()) {
                                      context.pop();
                                    } else {
                                      context.go('/onboarding');
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.arrow_back_ios_new_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 22),

                      // Centered Brand Logo
                      const Center(
                        child: GraziaLogo(
                          variant: GraziaLogoVariant.full,
                          colorStyle: GraziaLogoColor.gold,
                          height: 82,
                          enableGlow: true,
                        ),
                      ),

                      const SizedBox(height: 26),

                      // Title & Subtitle with Shake
                      AnimatedBuilder(
                        animation: _shakeAnimation,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(_shakeAnimation.value, 0),
                            child: child,
                          );
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Welcome Back',
                              style: GoogleFonts.playfairDisplay(
                                fontSize: 32,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.3,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              !_phoneEnabled
                                  ? 'Sign in with Google or Apple in one tap. No password needed.'
                                  : _sentTo == null
                                  ? 'Sign in with your mobile number. We will send a one-time code on WhatsApp, no password needed.'
                                  : 'Enter the 6-digit code sent on WhatsApp to +91 ${_digits(_sentTo!)}.',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: 0.72),
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 22),

                      if (_phoneEnabled || _errorMessage != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(22),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF161514,
                              ).withValues(alpha: 0.82),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: const Color(
                                  0xFFD4AF37,
                                ).withValues(alpha: 0.28),
                                width: 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  blurRadius: 30,
                                  offset: const Offset(0, 14),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Error Message banner
                                if (_errorMessage != null) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    margin: const EdgeInsets.only(bottom: 16),
                                    decoration: BoxDecoration(
                                      color: palette.error.withValues(
                                        alpha: 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: palette.error.withValues(
                                          alpha: 0.45,
                                        ),
                                        width: 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.error_outline_rounded,
                                          color: palette.error,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            _errorMessage!,
                                            style: GoogleFonts.inter(
                                              color: palette.error,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],

                                if (_phoneEnabled && _sentTo == null) ...[
                                  GraziaTextField(
                                    label: 'Mobile Number',
                                    hint: '98765 43210',
                                    controller: _phoneController,
                                    keyboardType: TextInputType.phone,
                                    prefix: Padding(
                                      padding: const EdgeInsets.only(left: 16, right: 8),
                                      child: Align(
                                        widthFactor: 1,
                                        child: Text('+91',
                                            style: GoogleFonts.inter(
                                                color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                                      ),
                                    ),
                                    validator: validateIndianMobile,
                                  ),
                                  const SizedBox(height: 20),
                                  GraziaButton(
                                    label: 'Get OTP on WhatsApp',
                                    icon: Icons.chat_outlined,
                                    onPressed: _isLoading ? null : _sendCode,
                                    isLoading: _isLoading,
                                  ),
                                ] else if (_phoneEnabled) ...[
                                  GraziaTextField(
                                    label: 'OTP',
                                    hint: '6-digit code',
                                    controller: _codeController,
                                    focusNode: _codeFocusNode,
                                    keyboardType: TextInputType.number,
                                    prefixIcon: Icons.lock_outline_rounded,
                                    maxLength: 6,
                                    onChanged: (v) {
                                      if (v.length == 6 && !_isLoading) _verifyCode();
                                    },
                                  ),
                                  const SizedBox(height: 14),
                                  GraziaButton(
                                    label: 'Verify & Continue',
                                    icon: Icons.arrow_forward_rounded,
                                    onPressed: _isLoading ? null : _verifyCode,
                                    isLoading: _isLoading,
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      TextButton(
                                        onPressed: _isLoading ? null : _changeNumber,
                                        child: Text('Change number',
                                            style: GoogleFonts.inter(color: Colors.white70, fontSize: 12.5)),
                                      ),
                                      TextButton(
                                        onPressed: _isLoading || _resendIn > 0 ? null : _sendCode,
                                        child: Text(
                                          _resendIn > 0 ? 'Resend in ${_resendIn}s' : 'Resend OTP',
                                          style: GoogleFonts.inter(
                                            color: _resendIn > 0 ? Colors.white38 : const Color(0xFFD4AF37),
                                            fontWeight: FontWeight.w600,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),

                      if (googleSignInAvailable()) ...[
                        const SizedBox(height: 26),

                        // ── Alternative Sign In Divider ──
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 0.6,
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: Text(
                                'or continue with',
                                style: GoogleFonts.inter(
                                  color: Colors.white.withValues(alpha: 0.55),
                                  fontSize: 12,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Container(
                                height: 0.6,
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 18),

                        // ── Official Google Sign-In Luxury Button (Real 4-Color Logo) ──
                        _buildGoogleAuthButton(
                          label: 'Continue with Google',
                          onPressed: _signInWithGoogle,
                        ),
                        if (appleSignInAvailable()) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 52,
                            child: SignInWithAppleButton(
                              onPressed: _signInWithApple,
                              style: SignInWithAppleButtonStyle.white,
                              borderRadius: const BorderRadius.all(
                                Radius.circular(14),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 14),
                        // Client request (Dec 2026): browse without an account; email/Google stays optional.
                        Center(
                          child: TextButton(
                            onPressed: _isLoading ? null : _continueAsGuest,
                            child: Text(
                              'Continue as guest',
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.85),
                                decoration: TextDecoration.underline,
                                decorationColor: Colors.white.withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 28),

                      // Legal & Concierge Footer
                      Center(
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            GestureDetector(
                              onTap: () => context.push('/privacy'),
                              child: Text(
                                'Privacy Policy',
                                style: GoogleFonts.inter(
                                  color: Colors.white38,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const Text(
                              '•',
                              style: TextStyle(
                                color: Colors.white38,
                                fontSize: 11,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => context.push('/terms'),
                              child: Text(
                                'Terms of Service',
                                style: GoogleFonts.inter(
                                  color: Colors.white38,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const Text(
                              '•',
                              style: TextStyle(
                                color: Colors.white38,
                                fontSize: 11,
                              ),
                            ),
                            GestureDetector(
                              onTap: () => context.push('/help'),
                              child: Text(
                                'Concierge Help',
                                style: GoogleFonts.inter(
                                  color: const Color(0xFFD4AF37),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 28),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _digits(String phone) {
    final d = phone.replaceAll(RegExp(r'\D'), '');
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }

  Widget _buildGoogleAuthButton({
    required String label,
    required VoidCallback onPressed,
  }) {
    return Container(
      width: double.infinity,
      height: 52,
      decoration: BoxDecoration(
        color: const Color(0xFF1E1D1B).withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.20),
          width: 0.9,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.lightImpact();
            onPressed();
          },
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const GoogleBrandLogo(size: 22),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: GoogleFonts.inter(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
