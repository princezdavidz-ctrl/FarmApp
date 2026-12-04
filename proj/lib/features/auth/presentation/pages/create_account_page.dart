import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimensions.dart';
import '../../../../shared/widgets/farm_app_mark.dart';
import '../../../../security/authorization/roles.dart';
import '../providers/auth_provider.dart';
import '../providers/auth_providers.dart';
import '../widgets/server_settings_dialog.dart';
import '../../../onboarding/presentation/providers/onboarding_provider.dart';

class CreateAccountPage extends ConsumerStatefulWidget {
  const CreateAccountPage({super.key});

  @override
  ConsumerState<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends ConsumerState<CreateAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _farmName = TextEditingController();
  final _productionTypes = TextEditingController();
  String _farmingType = 'mixed';
  bool _passwordVisible = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _farmName.dispose();
    _productionTypes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false) || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final onboarding = ref.read(onboardingProvider);
      final session = await ref.read(registerUseCaseProvider)(
        name: _name.text.trim(),
        email: _email.text.trim(),
        phone: _phone.text.trim(),
        password: _password.text,
        role: UserRole.farmOwner,
        farmName: _farmName.text.trim(),
        motherPigCount: onboarding.motherPigCount,
        pigletGroups: onboarding.pigletGroups
            .map((group) => group.toJson())
            .toList(),
        pregnantPigCount: onboarding.pregnantPigCount,
        farmingType: _farmingType,
        productionTypes: _productionTypes.text
            .split(',')
            .map((type) => type.trim())
            .where((type) => type.isNotEmpty)
            .toList(),
      );

      await ref.read(authServiceProvider).setRememberMe(true);
      await ref.read(sessionManagerProvider).markActive();
      await ref.read(onboardingStorageProvider).markCompleted();
      ref.read(authProvider.notifier).setSession(session);

      if (mounted) context.go(AppRoutes.subscription);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      title: const Text('Create your account'),
      actions: [
        IconButton(
          tooltip: 'Server address',
          icon: const Icon(Icons.settings_ethernet),
          onPressed: () => showServerSettingsDialog(context, ref),
        ),
      ],
    ),
    body: SafeArea(
      child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppDimensions.pagePadding,
            12,
            AppDimensions.pagePadding,
            32,
          ),
          children: [
            Center(
              child: Container(
                width: 88,
                height: 88,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.deepGreen.withValues(alpha: 0.10),
                      blurRadius: 22,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const FarmAppMark(size: 78),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Welcome to FarmApp',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: AppColors.deepGreen,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              'Create your farmer account and set up your farm workspace.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.mutedText,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            _SectionCard(
              title: 'Your details',
              subtitle: 'These details will be used to secure your account.',
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Full name',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty
                      ? 'Enter your full name.'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Phone number',
                    hintText: '+254 7XX XXX XXX',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  validator: (value) =>
                      value == null || value.trim().length < 8
                      ? 'Enter a valid phone number.'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Email address',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                  validator: (value) =>
                      value == null || !value.contains('@')
                      ? 'Enter a valid email address.'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _password,
                  obscureText: !_passwordVisible,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: 'Use at least 8 characters.',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _passwordVisible
                          ? 'Hide password'
                          : 'Show password',
                      onPressed: () => setState(
                        () => _passwordVisible = !_passwordVisible,
                      ),
                      icon: Icon(
                        _passwordVisible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                  validator: (value) =>
                      value == null || value.length < 8
                      ? 'Use at least 8 characters.'
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _SectionCard(
              title: 'Your farm',
              subtitle: 'You can add more farm details after registration.',
              children: [
                TextFormField(
                  controller: _farmName,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Farm name',
                    prefixIcon: Icon(Icons.agriculture_outlined),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty
                      ? 'Enter your farm name.'
                      : null,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _farmingType,
                  decoration: const InputDecoration(
                    labelText: 'Production type',
                    prefixIcon: Icon(Icons.grass_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'crops', child: Text('Crops')),
                    DropdownMenuItem(
                      value: 'livestock',
                      child: Text('Livestock'),
                    ),
                    DropdownMenuItem(
                      value: 'mixed',
                      child: Text('Mixed farming'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _farmingType = value);
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _productionTypes,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Crops and animals',
                    hintText: 'Maize, dairy cattle, poultry, goats',
                    helperText: 'Separate items with commas.',
                    prefixIcon: Icon(Icons.pets_outlined),
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: AppColors.danger),
                ),
              ),
            ],
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create farmer account'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.go(AppRoutes.login),
              child: const Text('Already have an account? Sign in'),
            ),
            const SizedBox(height: 8),
            Text(
              'By creating an account, you agree to FarmApp’s terms and privacy policy.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.mutedText,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.outline.withValues(alpha: 0.7)),
      boxShadow: [
        BoxShadow(
          color: AppColors.deepGreen.withValues(alpha: 0.035),
          blurRadius: 18,
          offset: const Offset(0, 7),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.deepGreen,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.mutedText,
          ),
        ),
        const SizedBox(height: 18),
        ...children,
      ],
    ),
  );
}
