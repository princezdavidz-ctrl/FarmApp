import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../providers/onboarding_provider.dart';
import '../widgets/onboarding_header.dart';
import '../widgets/onboarding_scaffold.dart';

class FarmActivitiesPage extends ConsumerWidget {
  const FarmActivitiesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(onboardingProvider).farmActivities;
    final notifier = ref.read(onboardingProvider.notifier);
    void toggle(String value) {
      final next = Set<String>.of(selected);
      if (!next.add(value)) next.remove(value);
      notifier.setFarmActivities(next);
    }

    return OnboardingScaffold(
      progress: 0.25,
      body: OnboardingEntry(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            const OnboardingHeader(
              eyebrow: 'Farm setup · 1 of 4',
              title: 'What do you farm?',
              subtitle: 'Choose one or both. Your selection shapes the app.',
            ),
            const SizedBox(height: 24),
            _ActivityOption(
              title: 'Crops',
              subtitle: 'Fields, crop cycles, and harvest activities',
              icon: Icons.grass_outlined,
              selected: selected.contains('crops'),
              onTap: () => toggle('crops'),
            ),
            const SizedBox(height: 12),
            _ActivityOption(
              title: 'Animals',
              subtitle: 'Animal records, care, and production',
              icon: Icons.pets_outlined,
              selected: selected.contains('animals'),
              onTap: () => toggle('animals'),
            ),
          ],
        ),
      ),
      actions: Row(
        children: [
          TextButton(
            onPressed: () => context.go(AppRoutes.accountType),
            child: const Text('Back'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: selected.isEmpty
                ? null
                : () => context.go(
                    selected.contains('crops')
                        ? AppRoutes.cropProduction
                        : AppRoutes.animalProduction,
                  ),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}

class CropProductionPage extends ConsumerWidget {
  const CropProductionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(onboardingProvider).cropProductionTypes;
    final notifier = ref.read(onboardingProvider.notifier);
    void toggle(String value) {
      final next = Set<String>.of(selected);
      if (!next.add(value)) next.remove(value);
      notifier.setCropProductionTypes(next);
    }

    return OnboardingScaffold(
      progress: 0.5,
      body: OnboardingEntry(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            const OnboardingHeader(
              eyebrow: 'Farm setup · 2 of 4',
              title: 'What kind of crops?',
              subtitle: 'Choose all that apply to your farm.',
            ),
            const SizedBox(height: 24),
            _ActivityOption(
              title: 'Cash crops',
              subtitle: 'Crops mainly grown for sale',
              icon: Icons.sell_outlined,
              selected: selected.contains('cash_crops'),
              onTap: () => toggle('cash_crops'),
            ),
            const SizedBox(height: 12),
            _ActivityOption(
              title: 'Food crops',
              subtitle: 'Crops grown for household use or local food supply',
              icon: Icons.restaurant_outlined,
              selected: selected.contains('food_crops'),
              onTap: () => toggle('food_crops'),
            ),
          ],
        ),
      ),
      actions: Row(
        children: [
          TextButton(
            onPressed: () => context.go(AppRoutes.farmActivities),
            child: const Text('Back'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: selected.isEmpty
                ? null
                : () => context.go(
                    ref
                            .read(onboardingProvider)
                            .farmActivities
                            .contains('animals')
                        ? AppRoutes.animalProduction
                        : AppRoutes.farmProduce,
                  ),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}

class AnimalProductionPage extends ConsumerWidget {
  const AnimalProductionPage({super.key});

  static const _options = [
    ('meat', 'Meat', Icons.restaurant_outlined),
    ('eggs', 'Eggs', Icons.egg_outlined),
    ('milk', 'Milk', Icons.local_drink_outlined),
    ('breeding', 'Breeding', Icons.favorite_outline),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(onboardingProvider).animalProductionTypes;
    final notifier = ref.read(onboardingProvider.notifier);
    void toggle(String value) {
      final next = Set<String>.of(selected);
      if (!next.add(value)) next.remove(value);
      notifier.setAnimalProductionTypes(next);
    }

    return OnboardingScaffold(
      progress: 0.75,
      body: OnboardingEntry(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            const OnboardingHeader(
              eyebrow: 'Farm setup · 3 of 4',
              title: 'What do you produce from animals?',
              subtitle: 'Choose all that apply. You can change this later.',
            ),
            const SizedBox(height: 24),
            for (final option in _options) ...[
              _ActivityOption(
                title: option.$2,
                subtitle: '',
                icon: option.$3,
                selected: selected.contains(option.$1),
                onTap: () => toggle(option.$1),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
      actions: Row(
        children: [
          TextButton(
            onPressed: () => context.go(
              ref.read(onboardingProvider).farmActivities.contains('crops')
                  ? AppRoutes.cropProduction
                  : AppRoutes.farmActivities,
            ),
            child: const Text('Back'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: selected.isEmpty
                ? null
                : () => context.go(AppRoutes.farmProduce),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}

class FarmProducePage extends ConsumerStatefulWidget {
  const FarmProducePage({super.key});

  @override
  ConsumerState<FarmProducePage> createState() => _FarmProducePageState();
}

class _FarmProducePageState extends ConsumerState<FarmProducePage> {
  static const _cropOptions = [
    'Maize',
    'Beans',
    'Rice',
    'Vegetables',
    'Fruit',
    'Coffee',
    'Tea',
  ];
  static const _animalOptions = [
    'Poultry',
    'Cattle',
    'Goats',
    'Sheep',
    'Pigs',
    'Fish',
  ];

  String _cropSearch = '';
  String _animalSearch = '';

  void _toggle(String value, Set<String> selected, bool crops) {
    final next = Set<String>.of(selected);
    if (!next.add(value)) next.remove(value);
    if (crops) {
      ref.read(onboardingProvider.notifier).setCropTypes(next);
    } else {
      ref.read(onboardingProvider.notifier).setAnimalTypes(next);
    }
  }

  void _addCustom(String value, Set<String> selected, bool crops) {
    final normalized = value.trim();
    if (normalized.isEmpty) return;
    final next = Set<String>.of(selected)..add(normalized);
    if (crops) {
      ref.read(onboardingProvider.notifier).setCropTypes(next);
      setState(() => _cropSearch = '');
    } else {
      ref.read(onboardingProvider.notifier).setAnimalTypes(next);
      setState(() => _animalSearch = '');
    }
  }

  Widget _typeSelector({
    required String title,
    required List<String> options,
    required Set<String> selected,
    required String query,
    required bool crops,
  }) {
    final filtered = options
        .where((item) => item.toLowerCase().contains(query.toLowerCase()))
        .toList();
    final customExists =
        query.isNotEmpty &&
        !options.any((item) => item.toLowerCase() == query.toLowerCase()) &&
        !selected.any((item) => item.toLowerCase() == query.toLowerCase());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        TextField(
          onChanged: (value) => setState(() {
            if (crops) {
              _cropSearch = value;
            } else {
              _animalSearch = value;
            }
          }),
          onSubmitted: (value) => _addCustom(value, selected, crops),
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Search or add another',
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Add "$query"',
                    icon: const Icon(Icons.add),
                    onPressed: () => _addCustom(query, selected, crops),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final item in filtered)
              FilterChip(
                label: Text(item),
                selected: selected.contains(item),
                onSelected: (_) => _toggle(item, selected, crops),
              ),
            if (customExists)
              ActionChip(
                avatar: const Icon(Icons.add, size: 18),
                label: Text('Add "$query"'),
                onPressed: () => _addCustom(query, selected, crops),
              ),
          ],
        ),
        if (selected.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final item in selected)
                InputChip(
                  label: Text(item),
                  onDeleted: () => _toggle(item, selected, crops),
                ),
            ],
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(onboardingProvider);
    final hasCrops = state.farmActivities.contains('crops');
    final hasAnimals = state.farmActivities.contains('animals');
    final canContinue =
        (!hasCrops || state.cropTypes.isNotEmpty) &&
        (!hasAnimals || state.animalTypes.isNotEmpty);

    return OnboardingScaffold(
      progress: 1,
      body: OnboardingEntry(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            const OnboardingHeader(
              eyebrow: 'Farm setup · 4 of 4',
              title: 'What do you grow or raise?',
              subtitle: 'Choose all that apply, or search to add your own.',
            ),
            const SizedBox(height: 24),
            if (hasCrops) ...[
              _typeSelector(
                title: 'Crops',
                options: _cropOptions,
                selected: state.cropTypes,
                query: _cropSearch,
                crops: true,
              ),
              if (hasAnimals) const SizedBox(height: 28),
            ],
            if (hasAnimals)
              _typeSelector(
                title: 'Animals',
                options: _animalOptions,
                selected: state.animalTypes,
                query: _animalSearch,
                crops: false,
              ),
          ],
        ),
      ),
      actions: Row(
        children: [
          TextButton(
            onPressed: () => context.go(
              hasAnimals
                  ? AppRoutes.animalProduction
                  : AppRoutes.cropProduction,
            ),
            child: const Text('Back'),
          ),
          const Spacer(),
          FilledButton(
            onPressed: canContinue
                ? () => context.go(AppRoutes.createAccount)
                : null,
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }
}

class _ActivityOption extends StatelessWidget {
  const _ActivityOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      onTap: onTap,
      leading: CircleAvatar(child: Icon(icon)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      trailing: Checkbox(value: selected, onChanged: (_) => onTap()),
    ),
  );
}
