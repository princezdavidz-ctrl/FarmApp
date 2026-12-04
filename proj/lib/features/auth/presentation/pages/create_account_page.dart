import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../security/authorization/roles.dart';
import '../../../onboarding/presentation/providers/onboarding_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/auth_providers.dart';
import '../widgets/server_settings_dialog.dart';

class CreateAccountPage extends ConsumerStatefulWidget {
  const CreateAccountPage({super.key});

  @override
  ConsumerState<CreateAccountPage> createState() => _CreateAccountPageState();
}

class _CreateAccountPageState extends ConsumerState<CreateAccountPage> {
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
  final _farmName = TextEditingController();
  final _inviteCode = TextEditingController();
  final _organizationName = TextEditingController();
  final _registrationNumber = TextEditingController();
  String _organizationType = 'Company';
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _farmName.dispose();
    _inviteCode.dispose();
    _organizationName.dispose();
    _registrationNumber.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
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

      final session = await ref.read(registerUseCaseProvider)(
        name: _name.text.trim(),
        email: _email.text.trim(),
        phone: _phone.text.trim(),
        password: _password.text,
        role: isJoin ? UserRole.farmWorker : UserRole.farmOwner,
        farmName: isJoin ? null : _farmName.text.trim(),
        farmLocation: isJoin ? null : setup.country,
        inviteCode: isJoin ? _inviteCode.text.trim() : null,
        accountType: isCorporate ? 'corporate' : 'individual',
        organizationName:
            isCorporate ? _organizationName.text.trim() : null,
        organizationRegistrationNumber: isCorporate
            ? _registrationNumber.text.trim()
            : null,
        organizationType: isCorporate ? _organizationType : null,
        farmingType: farmingType,
        productionTypes: productionTypes,
      );
      await ref.read(authServiceProvider).setRememberMe(true);
      await ref.read(sessionManagerProvider).markActive();
      await ref.read(onboardingStorageProvider).markCompleted();
      ref.read(authProvider.notifier).setSession(session);

      if (mounted) {
        context.go(isJoin ? AppRoutes.home : AppRoutes.subscription);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final setup = ref.watch(onboardingProvider);
    final isJoin = setup.farmAccessType == FarmAccessType.join;
    final isCorporate = setup.farmAccessType == FarmAccessType.corporate;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isJoin
              ? 'Join a farm'
              : isCorporate
              ? 'Corporate registration'
              : 'Create account',
        ),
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
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 8),
              Icon(
                isJoin
                    ? Icons.group_add_outlined
                    : isCorporate
                    ? Icons.business_outlined
                    : Icons.agriculture_outlined,
                size: 56,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                isJoin
                    ? 'Join your farm'
                    : isCorporate
                    ? 'Register your organisation'
                    : 'Create your farm account',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isJoin
                    ? 'Enter your details and the invitation code shared by the farm.'
                    : isCorporate
                    ? 'Provide your organisation details and create its primary farm workspace.'
                    : 'Set up your account and name your farm.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              if (isCorporate) ...[
                TextFormField(
                  controller: _organizationName,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Registered organisation name',
                    prefixIcon: Icon(Icons.business_outlined),
                  ),
                  validator: (value) => isCorporate &&
                          (value == null || value.trim().isEmpty)
                      ? 'Enter the registered organisation name.'
                      : null,
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: _organizationType,
                  decoration: const InputDecoration(
                    labelText: 'Organisation type',
                    prefixIcon: Icon(Icons.account_balance_outlined),
                  ),
                  items: _organizationTypes
                      .map((type) => DropdownMenuItem(
                            value: type,
                            child: Text(type),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _organizationType = value);
                    }
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _registrationNumber,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Registration number (optional)',
                    prefixIcon: Icon(Icons.verified_outlined),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'Enter your full name.'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: (value) => (value == null || value.trim().length < 8)
                    ? 'Enter a valid phone number.'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.contact_mail_outlined),
                ),
                validator: (value) => (value == null || !value.contains('@'))
                    ? 'Enter a valid email.'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  prefixIcon: Icon(Icons.lock_outline),
                ),
                validator: (value) => (value == null || value.length < 8)
                    ? 'Use at least 8 characters.'
                    : null,
              ),
              const SizedBox(height: 16),
              if (isJoin)
                TextFormField(
                  controller: _inviteCode,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Farm invitation code',
                    prefixIcon: Icon(Icons.link_outlined),
                    helperText: 'Enter the code shared by the farm.',
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty
                      ? 'Enter the farm invitation code.'
                      : null,
                )
              else
                TextFormField(
                  controller: _farmName,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: isCorporate
                        ? 'Primary farm / site name'
                        : 'Farm name',
                    prefixIcon: const Icon(Icons.agriculture_outlined),
                  ),
                  validator: (value) =>
                      value == null || value.trim().isEmpty
                      ? 'Enter a farm name.'
                      : null,
                ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(isJoin ? 'Join farm' : 'Create account'),
              ),
              TextButton(
                onPressed: () => context.go(AppRoutes.login),
                child: const Text('Back to sign in'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
