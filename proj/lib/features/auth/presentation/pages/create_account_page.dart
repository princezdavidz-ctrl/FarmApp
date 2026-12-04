import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../security/authorization/roles.dart';
import '../../../../shared/widgets/farm_app_mark.dart';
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
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _farmName = TextEditingController();
  final _inviteCode = TextEditingController();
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
      final isIndividual = setup.farmAccessType == FarmAccessType.individual;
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
        role: isIndividual ? UserRole.farmOwner : UserRole.farmWorker,
        farmName: isIndividual ? _farmName.text.trim() : null,
        farmLocation: isIndividual ? setup.country : null,
        inviteCode: isIndividual ? null : _inviteCode.text.trim(),
        farmingType: farmingType,
        productionTypes: productionTypes,
      );
      await ref.read(authServiceProvider).setRememberMe(true);
      await ref.read(sessionManagerProvider).markActive();
      await ref.read(onboardingStorageProvider).markCompleted();
      ref.read(authProvider.notifier).setSession(session);

      if (mounted) {
        context.go(isIndividual ? AppRoutes.subscription : AppRoutes.home);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIndividual =
        ref.watch(onboardingProvider).farmAccessType ==
        FarmAccessType.individual;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create account'),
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
              const Center(child: FarmAppMark(size: 88)),
              const SizedBox(height: 16),
              Text(
                isIndividual ? 'Create your farm account' : 'Join your farm',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isIndividual
                    ? 'Set up your account and name your farm.'
                    : 'Set up your account and enter the farm invitation code.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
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
              if (isIndividual)
                TextFormField(
                  controller: _farmName,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Farm name',
                    prefixIcon: Icon(Icons.agriculture_outlined),
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Name your farm.'
                      : null,
                )
              else
                TextFormField(
                  controller: _inviteCode,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Farm invitation code',
                    prefixIcon: Icon(Icons.link_outlined),
                    helperText: 'Enter the code shared by the farm.',
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Enter the farm invitation code.'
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
                    : const Text('Create account'),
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
