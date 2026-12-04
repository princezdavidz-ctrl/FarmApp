import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../security/authorization/roles.dart';
import '../providers/onboarding_provider.dart';
import '../widgets/onboarding_header.dart';
import '../widgets/onboarding_scaffold.dart';

class AccountTypePage extends ConsumerWidget {
  const AccountTypePage({super.key});

  Future<void> _selectFarmerAccount(WidgetRef ref) async {
    ref
        .read(onboardingProvider.notifier)
        .toggleRole(UserRole.farmOwner, true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(onboardingProvider).roles.contains(
      UserRole.farmOwner,
    );

    return OnboardingScaffold(
      topAction: TextButton(
        onPressed: () async {
          await _selectFarmerAccount(ref);
          await ref.read(onboardingStorageProvider).markCompleted();
          if (context.mounted) context.go(AppRoutes.createAccount);
        },
        child: const Text('Skip setup'),
      ),
      body: OnboardingEntry(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            const OnboardingHeader(
              title: 'Set up your farmer account',
              eyebrow: 'Step 3 of 4 · Account',
              subtitle:
                  'FarmApp gives you one farmer workspace to manage your farm, livestock, crops, team and sales.',
            ),
            const SizedBox(height: 24),
            Card(
              elevation: 0,
              color: Theme.of(context).colorScheme.primaryContainer,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.primary.withValues(
                    alpha: 0.28,
                  ),
                ),
              ),
              child: const Padding(
                padding: EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 28,
                      child: Icon(Icons.agriculture_outlined, size: 30),
                    ),
                    SizedBox(height: 18),
                    Text(
                      'Farmer account',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Create and manage your own farm workspace. You can invite and manage team members later from your farm settings.',
                      style: TextStyle(height: 1.45),
                    ),
                    SizedBox(height: 16),
                    _AccountFeature(
                      icon: Icons.pets_outlined,
                      label: 'Livestock and animal records',
                    ),
                    _AccountFeature(
                      icon: Icons.grass_outlined,
                      label: 'Crops, fields and harvests',
                    ),
                    _AccountFeature(
                      icon: Icons.storefront_outlined,
                      label: 'Marketplace, sales and farm finances',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: Row(
        children: [
          TextButton(
            onPressed: () => context.go(AppRoutes.country),
            child: const Text('Back'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () async {
              await _selectFarmerAccount(ref);
              if (context.mounted) context.go(AppRoutes.herdSetup);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}

class _AccountFeature extends StatelessWidget {
  const _AccountFeature({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(label)),
      ],
    ),
  );
}
