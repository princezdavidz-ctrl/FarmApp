import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/routes/app_routes.dart';
import '../providers/onboarding_provider.dart';
import '../widgets/onboarding_header.dart';
import '../widgets/onboarding_scaffold.dart';

class AccountTypePage extends ConsumerWidget {
  const AccountTypePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(onboardingProvider).farmAccessType;
    final onboarding = ref.read(onboardingProvider.notifier);
    return OnboardingScaffold(
      body: OnboardingEntry(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            const OnboardingHeader(
              title: 'How will you use FarmApp?',
              eyebrow: 'Farm setup',
              subtitle: 'Create a farm or connect to one that already exists.',
            ),
            const SizedBox(height: 24),
            for (final option in [
              (
                FarmAccessType.individual,
                'Individual',
                'Set up a new farm and choose what you produce.',
                Icons.agriculture_outlined,
              ),
              (
                FarmAccessType.join,
                'Join an existing farm',
                'Connect using the invitation code for your farm.',
                Icons.link_outlined,
              ),
            ])
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                clipBehavior: Clip.antiAlias,
                color: selected == option.$1
                    ? Theme.of(context).colorScheme.primaryContainer
                    : Theme.of(context).colorScheme.surface,
                child: ListTile(
                  onTap: () => onboarding.setFarmAccessType(option.$1),
                  leading: Icon(option.$4),
                  title: Text(option.$2),
                  subtitle: Text(option.$3),
                  trailing: Icon(
                    selected == option.$1
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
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
            onPressed: () => context.go(
              selected == FarmAccessType.individual
                  ? AppRoutes.farmActivities
                  : AppRoutes.createAccount,
            ),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}
