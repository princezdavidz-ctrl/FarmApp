import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../providers/auth_provider.dart';
import '../providers/auth_providers.dart';

class OtpVerificationPage extends ConsumerStatefulWidget {
  const OtpVerificationPage({
    super.key,
    required this.challengeId,
    required this.destination,
    required this.rememberMe,
    this.successRoute = AppRoutes.home,
  });

  final String challengeId;
  final String destination;
  final bool rememberMe;
  final String successRoute;

  @override
  ConsumerState<OtpVerificationPage> createState() =>
      _OtpVerificationPageState();
}

class _OtpVerificationPageState extends ConsumerState<OtpVerificationPage> {
  static const _green = Color(0xFF087A32);
  static const _deepGreen = Color(0xFF075526);

  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();
  final _formKey = GlobalKey<FormState>();
  bool _submitting = false;
  bool _resending = false;
  int _resendSeconds = 0;
  int _expirySeconds = 600;
  Timer? _resendTimer;
  Timer? _expiryTimer;
  late String _challengeId;
  late String _destination;
  String? _error;

  @override
  void initState() {
    super.initState();
    _challengeId = widget.challengeId;
    _destination = widget.destination;
    _otpController.addListener(_onCodeChanged);
    _startExpiryTimer();
  }

  void _onCodeChanged() {
    if (mounted) setState(() => _error = null);
  }

  void _startExpiryTimer() {
    _expiryTimer?.cancel();
    _expiryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _expirySeconds <= 1) {
        timer.cancel();
        if (mounted) setState(() => _expirySeconds = 0);
        return;
      }
      setState(() => _expirySeconds--);
    });
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendSeconds = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _resendSeconds <= 1) {
        timer.cancel();
        if (mounted) setState(() => _resendSeconds = 0);
        return;
      }
      setState(() => _resendSeconds--);
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _expiryTimer?.cancel();
    _otpController.removeListener(_onCodeChanged);
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_otpController.text.trim().length != 6 ||
        _submitting ||
        _resending ||
        _expirySeconds == 0) {
      setState(
        () => _error = _expirySeconds == 0
            ? 'This code has expired. Request a new code to continue.'
            : 'Enter the complete 6-digit verification code.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final session = await ref.read(verifyLoginOtpUseCaseProvider)(
        _challengeId,
        _otpController.text.trim(),
      );
      await ref.read(authServiceProvider).setRememberMe(widget.rememberMe);
      await ref.read(sessionManagerProvider).markActive();
      ref.read(authProvider.notifier).setSession(session);
      if (mounted) context.go(widget.successRoute);
    } on Object {
      if (mounted) {
        setState(
          () => _error =
              'That code is invalid or expired. Check it or request a new one.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _resend() async {
    if (_submitting || _resending || _resendSeconds > 0) return;
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      final challenge = await ref.read(resendLoginOtpUseCaseProvider)(
        _challengeId,
      );
      if (!mounted) return;
      setState(() {
        _challengeId = challenge.id;
        _destination = challenge.destination;
        _otpController.clear();
        _expirySeconds = 600;
      });
      _startExpiryTimer();
      _startResendCooldown();
      _otpFocusNode.requestFocus();
    } on Object {
      if (mounted) {
        setState(
          () => _error =
              'We could not resend the code. Please wait a moment and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  String get _formattedExpiry {
    final minutes = (_expirySeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (_expirySeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Widget _glassPanel({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 30, 20, 24),
          decoration: BoxDecoration(
            color: const Color(0xDDF4FFE9),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: Colors.white.withValues(alpha: .8),
              width: 1.4,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x4400180D),
                blurRadius: 28,
                offset: Offset(0, 12),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _codeBoxes() {
    return GestureDetector(
      onTap: () => _otpFocusNode.requestFocus(),
      child: SizedBox(
        height: 76,
        child: Stack(
          children: [
            Row(
              children: List.generate(6, (index) {
                final value = _otpController.text;
                final hasValue = index < value.length;
                final active = index == value.length && _expirySeconds > 0;
                return Expanded(
                  child: Container(
                    margin: EdgeInsets.only(right: index == 5 ? 0 : 7),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .96),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: active ? const Color(0xFF36B95A) : Colors.white,
                        width: active ? 2 : 1,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1F00180D),
                          blurRadius: 8,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Text(
                      hasValue ? value[index] : '',
                      style: const TextStyle(
                        color: Color(0xFF102C1B),
                        fontSize: 29,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                );
              }),
            ),
            Positioned.fill(
              child: Opacity(
                opacity: 0.015,
                child: TextFormField(
                  key: const ValueKey('login-otp-code'),
                  controller: _otpController,
                  focusNode: _otpFocusNode,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  maxLength: 6,
                  decoration: const InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onFieldSubmitted: (_) => _verify(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _deepGreen,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Image.asset(
              'assets/images/home_farm_background.png',
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const ColoredBox(color: _deepGreen),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x33102C1B),
                  Color(0x22102C1B),
                  Color(0x77102C1B),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: 'Back',
                    onPressed: () => context.pop(),
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      color: Colors.white,
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 2, 18, 24),
                    child: Form(
                      key: _formKey,
                      child: _glassPanel(
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Image.asset(
                                  'assets/images/logo.png',
                                  width: 52,
                                  height: 52,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.eco_rounded,
                                    size: 48,
                                    color: Color(0xFF55D84A),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                const Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Agricore',
                                      style: TextStyle(
                                        color: _deepGreen,
                                        fontSize: 30,
                                        height: 1,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -1,
                                      ),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      'Grow  •  Farm  •  Prosper',
                                      style: TextStyle(
                                        color: _green,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 25),
                            Container(
                              width: 86,
                              height: 86,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: .96),
                                border: Border.all(
                                  color: const Color(0xFF69D92B),
                                  width: 3,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x2200180D),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.mark_email_read_rounded,
                                size: 47,
                                color: Color(0xFF08A83B),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'OTP Verification',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _deepGreen,
                                fontSize: 29,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -.7,
                              ),
                            ),
                            const SizedBox(height: 9),
                            const Text(
                              'We have sent a verification code to your registered contact.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFF173C26),
                                fontSize: 15,
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 17),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFFCFF2B8,
                                ).withValues(alpha: .9),
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.verified_user_rounded,
                                    color: _green,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 9),
                                  Flexible(
                                    child: Text(
                                      _destination.isEmpty
                                          ? 'Your registered contact'
                                          : _destination,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: _deepGreen,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'Enter the 6-digit code below to verify your account.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Color(0xFF173C26),
                                fontSize: 15,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 19),
                            _codeBoxes(),
                            const SizedBox(height: 19),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  color: _green,
                                  size: 24,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _expirySeconds == 0
                                      ? 'Code expired'
                                      : 'Code expires in ',
                                  style: const TextStyle(
                                    color: Color(0xFF334B3B),
                                    fontSize: 15,
                                  ),
                                ),
                                if (_expirySeconds > 0)
                                  Text(
                                    _formattedExpiry,
                                    style: const TextStyle(
                                      color: _deepGreen,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                              ],
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFE9E7),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xFF9D2118),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 22),
                            SizedBox(
                              width: double.infinity,
                              height: 58,
                              child: FilledButton.icon(
                                onPressed: _submitting || _resending
                                    ? null
                                    : _verify,
                                icon: _submitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.check_rounded, size: 25),
                                label: Text(
                                  _submitting
                                      ? 'Verifying...'
                                      : 'Verify Account',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF08A83B),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                  elevation: 4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 13),
                            SizedBox(
                              width: double.infinity,
                              height: 56,
                              child: OutlinedButton.icon(
                                onPressed:
                                    _submitting ||
                                        _resending ||
                                        _resendSeconds > 0
                                    ? null
                                    : _resend,
                                icon: _resending
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.refresh_rounded,
                                        size: 24,
                                      ),
                                label: Text(
                                  _resending
                                      ? 'Sending code...'
                                      : _resendSeconds > 0
                                      ? 'Resend Code in ${_resendSeconds}s'
                                      : 'Resend Code',
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _deepGreen,
                                  side: const BorderSide(
                                    color: _green,
                                    width: 1.7,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(30),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .45),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.support_agent_rounded,
                                    color: _green,
                                    size: 36,
                                  ),
                                  SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Having trouble?',
                                          style: TextStyle(
                                            color: _deepGreen,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        SizedBox(height: 3),
                                        Text(
                                          'Check your inbox or contact Agricore support.',
                                          style: TextStyle(
                                            color: Color(0xFF173C26),
                                            fontSize: 12,
                                            height: 1.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            SizedBox(
                              width: 190,
                              height: 50,
                              child: TextButton.icon(
                                onPressed: () => context.pop(),
                                icon: const Icon(Icons.chevron_left_rounded),
                                label: const Text('Back'),
                                style: TextButton.styleFrom(
                                  foregroundColor: _deepGreen,
                                  backgroundColor: Colors.white.withValues(
                                    alpha: .48,
                                  ),
                                  shape: const StadiumBorder(),
                                  textStyle: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
