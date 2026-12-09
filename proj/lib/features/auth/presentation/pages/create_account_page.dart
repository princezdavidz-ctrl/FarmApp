import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../security/authorization/roles.dart';
import '../../../onboarding/presentation/providers/onboarding_provider.dart';
import '../providers/auth_providers.dart';
import '../widgets/server_settings_dialog.dart';

class CreateAccountPage extends ConsumerStatefulWidget {
  const CreateAccountPage({super.key});

  @override
  ConsumerState<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends ConsumerState<CreateAccountPage> {
  static const _green = Color(0xFF087A32);
  static const _deepGreen = Color(0xFF075526);
  static const _organizationTypes = [
    'Company',
    'Cooperative',
    'Institution',
    'Large-scale farm',
  ];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _farmName = TextEditingController();
  final _inviteCode = TextEditingController();
  final _organizationName = TextEditingController();
  final _registrationNumber = TextEditingController();

  String _organizationType = 'Company';
  bool _submitting = false;
  bool _acceptedTerms = false;
  bool _showPassword = false;
  bool _showConfirmPassword = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _farmName.dispose();
    _inviteCode.dispose();
    _organizationName.dispose();
    _registrationNumber.dispose();
    super.dispose();
  }

  String _kenyanPhoneNumber(String value) {
    final digits = value.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.startsWith('+')) return digits;
    if (digits.startsWith('254')) return '+$digits';
    if (digits.startsWith('0')) return '+254${digits.substring(1)}';
    return '+254$digits';
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_acceptedTerms) {
      setState(
        () =>
            _error = 'Please accept the Terms and Privacy Policy to continue.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final setup = ref.read(onboardingProvider);
      final isJoin = setup.farmAccessType == FarmAccessType.join;
      final isCorporate = setup.farmAccessType == FarmAccessType.corporate;
      final farmingType =
          setup.farmActivities.contains('crops') &&
              setup.farmActivities.contains('animals')
          ? 'mixed'
          : setup.farmActivities.contains('crops')
          ? 'crops'
          : 'livestock';
      final productionTypes = <String>[
        if (setup.farmActivities.contains('crops')) ...[
          ...setup.cropProductionTypes.map((value) => 'crop_production:$value'),
          ...setup.cropTypes.map((value) => 'crop:$value'),
        ],
        if (setup.farmActivities.contains('animals')) ...[
          ...setup.animalProductionTypes.map(
            (value) => 'animal_production:$value',
          ),
          ...setup.animalTypes.map((value) => 'animal:$value'),
        ],
      ];

      final challenge = await ref.read(registerUseCaseProvider)(
        name: _name.text.trim(),
        email: _email.text.trim(),
        phone: _kenyanPhoneNumber(_phone.text.trim()),
        password: _password.text,
        role: isJoin ? UserRole.farmWorker : UserRole.farmOwner,
        farmName: isJoin ? null : _farmName.text.trim(),
        farmLocation: isJoin ? null : setup.country,
        inviteCode: isJoin ? _inviteCode.text.trim() : null,
        accountType: isCorporate ? 'corporate' : 'individual',
        organizationName: isCorporate ? _organizationName.text.trim() : null,
        organizationRegistrationNumber: isCorporate
            ? _registrationNumber.text.trim()
            : null,
        organizationType: isCorporate ? _organizationType : null,
        farmingType: farmingType,
        productionTypes: productionTypes,
      );
      await ref.read(onboardingStorageProvider).markCompleted();

      if (mounted) {
        context.go(
          Uri(
            path: AppRoutes.otpVerification,
            queryParameters: {
              'challengeId': challenge.id,
              'destination': challenge.destination,
              'rememberMe': 'true',
              'next': isJoin ? AppRoutes.home : AppRoutes.subscription,
              'registration': 'true',
            },
          ).toString(),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  InputDecoration _decoration(
    String label,
    IconData icon, {
    Widget? suffix,
    String? prefixText,
  }) {
    return InputDecoration(
      hintText: label,
      hintStyle: const TextStyle(color: Color(0xFF78827C), fontSize: 15),
      prefixIcon: Icon(icon, color: _green, size: 22),
      prefixText: prefixText,
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.94),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.8)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.85)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Color(0xFF39B85D), width: 1.7),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: Colors.redAccent, width: 1.5),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    String? Function(String?)? validator,
    bool obscureText = false,
    Widget? suffix,
    void Function(String)? onChanged,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      obscureText: obscureText,
      onChanged: onChanged,
      style: const TextStyle(
        color: Color(0xFF173C26),
        fontWeight: FontWeight.w600,
      ),
      decoration: _decoration(label, icon, suffix: suffix),
      validator: validator,
    );
  }

  Widget _glassCard({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 26, 18, 22),
          decoration: BoxDecoration(
            color: const Color(0xDDF4FFE9),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.78),
              width: 1.3,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x3300180D),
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

  @override
  Widget build(BuildContext context) {
    final setup = ref.watch(onboardingProvider);
    final isJoin = setup.farmAccessType == FarmAccessType.join;
    final isCorporate = setup.farmAccessType == FarmAccessType.corporate;
    final title = isJoin
        ? 'Join a Farm'
        : isCorporate
        ? 'Corporate Registration'
        : 'Account Registration';
    final subtitle = isJoin
        ? 'Create your account using the invitation shared by your farm.'
        : isCorporate
        ? 'Create your organisation account and primary farm workspace.'
        : 'Create your Agricore account to access personalised farming services.';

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
                  alignment: Alignment.topRight,
                  child: IconButton(
                    tooltip: 'Server address',
                    onPressed: () => showServerSettingsDialog(context, ref),
                    icon: const Icon(
                      Icons.settings_ethernet,
                      color: Colors.white,
                    ),
                  ),
                ),
                Expanded(
                  child: Form(
                    key: _formKey,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      children: [
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Image.asset(
                              'assets/images/logo.png',
                              width: 62,
                              height: 62,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.eco_rounded,
                                size: 58,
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
                                    color: Colors.white,
                                    fontSize: 34,
                                    height: 1,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -1.2,
                                  ),
                                ),
                                SizedBox(height: 5),
                                Text(
                                  'Grow  •  Farm  •  Prosper',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _glassCard(
                          child: Column(
                            children: [
                              Container(
                                width: 82,
                                height: 82,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFFE0F8D9),
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 4,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x3300180D),
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  isJoin
                                      ? Icons.group_add_rounded
                                      : isCorporate
                                      ? Icons.business_rounded
                                      : Icons.agriculture_rounded,
                                  size: 43,
                                  color: _green,
                                ),
                              ),
                              const SizedBox(height: 15),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: _deepGreen,
                                  fontSize: 27,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.6,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                subtitle,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Color(0xFF183C29),
                                  fontSize: 15,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 23),
                              if (isCorporate) ...[
                                _field(
                                  controller: _organizationName,
                                  label: 'Registered organisation name',
                                  icon: Icons.business_outlined,
                                  textCapitalization: TextCapitalization.words,
                                  validator: (value) =>
                                      value == null || value.trim().isEmpty
                                      ? 'Enter the registered organisation name.'
                                      : null,
                                ),
                                const SizedBox(height: 13),
                                DropdownButtonFormField<String>(
                                  value: _organizationType,
                                  decoration: _decoration(
                                    'Organisation type',
                                    Icons.account_balance_outlined,
                                  ),
                                  items: _organizationTypes
                                      .map(
                                        (type) => DropdownMenuItem(
                                          value: type,
                                          child: Text(type),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (value) {
                                    if (value != null)
                                      setState(() => _organizationType = value);
                                  },
                                ),
                                const SizedBox(height: 13),
                                _field(
                                  controller: _registrationNumber,
                                  label: 'Registration number (optional)',
                                  icon: Icons.verified_outlined,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                ),
                                const SizedBox(height: 13),
                              ],
                              _field(
                                controller: _name,
                                label: 'Full Name',
                                icon: Icons.person_rounded,
                                textCapitalization: TextCapitalization.words,
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                    ? 'Enter your full name.'
                                    : null,
                              ),
                              const SizedBox(height: 13),
                              _field(
                                controller: _email,
                                label: 'Email Address',
                                icon: Icons.mail_rounded,
                                keyboardType: TextInputType.emailAddress,
                                validator: (value) =>
                                    value == null ||
                                        !RegExp(
                                          r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                                        ).hasMatch(value.trim())
                                    ? 'Enter a valid email address.'
                                    : null,
                              ),
                              const SizedBox(height: 13),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    height: 58,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.94,
                                      ),
                                      borderRadius: BorderRadius.circular(18),
                                    ),
                                    child: const Row(
                                      children: [
                                        Text(
                                          '🇰🇪',
                                          style: TextStyle(fontSize: 22),
                                        ),
                                        SizedBox(width: 7),
                                        Text(
                                          '+254',
                                          style: TextStyle(
                                            color: Color(0xFF173C26),
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        SizedBox(width: 3),
                                        Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          color: _deepGreen,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _field(
                                      controller: _phone,
                                      label: 'Phone Number',
                                      icon: Icons.phone_rounded,
                                      keyboardType: TextInputType.phone,
                                      validator: (value) =>
                                          value == null ||
                                              value
                                                      .replaceAll(
                                                        RegExp(r'\D'),
                                                        '',
                                                      )
                                                      .length <
                                                  9
                                          ? 'Enter a valid phone number.'
                                          : null,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 13),
                              _field(
                                controller: _password,
                                label: 'Password',
                                icon: Icons.lock_rounded,
                                obscureText: !_showPassword,
                                suffix: IconButton(
                                  tooltip: _showPassword
                                      ? 'Hide password'
                                      : 'Show password',
                                  onPressed: () => setState(
                                    () => _showPassword = !_showPassword,
                                  ),
                                  icon: Icon(
                                    _showPassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                    color: Colors.blueGrey,
                                  ),
                                ),
                                validator: (value) =>
                                    value == null || value.length < 8
                                    ? 'Use at least 8 characters.'
                                    : null,
                              ),
                              const SizedBox(height: 13),
                              _field(
                                controller: _confirmPassword,
                                label: 'Confirm Password',
                                icon: Icons.lock_rounded,
                                obscureText: !_showConfirmPassword,
                                suffix: IconButton(
                                  tooltip: _showConfirmPassword
                                      ? 'Hide password'
                                      : 'Show password',
                                  onPressed: () => setState(
                                    () => _showConfirmPassword =
                                        !_showConfirmPassword,
                                  ),
                                  icon: Icon(
                                    _showConfirmPassword
                                        ? Icons.visibility_off
                                        : Icons.visibility,
                                    color: Colors.blueGrey,
                                  ),
                                ),
                                validator: (value) => value != _password.text
                                    ? 'Passwords do not match.'
                                    : null,
                              ),
                              if (isJoin) ...[
                                const SizedBox(height: 13),
                                _field(
                                  controller: _inviteCode,
                                  label: 'Farm Invitation Code',
                                  icon: Icons.link_rounded,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  validator: (value) =>
                                      value == null || value.trim().isEmpty
                                      ? 'Enter the farm invitation code.'
                                      : null,
                                ),
                              ] else ...[
                                const SizedBox(height: 13),
                                _field(
                                  controller: _farmName,
                                  label: isCorporate
                                      ? 'Primary Farm / Site Name'
                                      : 'Farm Name',
                                  icon: Icons.agriculture_rounded,
                                  textCapitalization: TextCapitalization.words,
                                  validator: (value) =>
                                      value == null || value.trim().isEmpty
                                      ? 'Enter a farm name.'
                                      : null,
                                ),
                              ],
                              const SizedBox(height: 12),
                              CheckboxListTile(
                                value: _acceptedTerms,
                                onChanged: (value) => setState(() {
                                  _acceptedTerms = value ?? false;
                                  if (_acceptedTerms) _error = null;
                                }),
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                activeColor: _green,
                                title: const Text(
                                  'I agree to the Terms and Conditions and Privacy Policy',
                                  style: TextStyle(
                                    color: Color(0xFF173C26),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFE9E7),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    _error!,
                                    style: const TextStyle(
                                      color: Color(0xFF9D2118),
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                height: 58,
                                child: FilledButton.icon(
                                  onPressed: _submitting ? null : _submit,
                                  icon: _submitting
                                      ? const SizedBox(
                                          width: 19,
                                          height: 19,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.person_add_alt_1_rounded,
                                        ),
                                  label: Text(
                                    _submitting
                                        ? 'Creating Account...'
                                        : isJoin
                                        ? 'Join Farm'
                                        : 'Create Account',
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
                                    elevation: 5,
                                  ),
                                ),
                              ),
                              if (_submitting) ...[
                                const SizedBox(height: 10),
                                const Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    'Connecting securely. The first connection may take a little longer while the service starts.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xFF42634D),
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 18),
                              const Text(
                                'Already have an account?',
                                style: TextStyle(
                                  color: Color(0xFF173C26),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                height: 52,
                                child: OutlinedButton.icon(
                                  onPressed: () => context.go(AppRoutes.login),
                                  icon: const Icon(Icons.login_rounded),
                                  label: const Text(
                                    'Login Here',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: _deepGreen,
                                    side: const BorderSide(
                                      color: _green,
                                      width: 1.6,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(28),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (isJoin)
                          TextButton(
                            onPressed: () => context.go(AppRoutes.login),
                            child: const Text(
                              'Back to sign in',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                      ],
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
