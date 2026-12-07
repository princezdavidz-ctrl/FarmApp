import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../providers/onboarding_provider.dart';
import '../widgets/onboarding_header.dart';
import '../widgets/onboarding_scaffold.dart';

class FarmActivitiesPage extends ConsumerStatefulWidget {
  const FarmActivitiesPage({super.key});

  @override
  ConsumerState<FarmActivitiesPage> createState() => _FarmActivitiesPageState();
}

class _FarmActivitiesPageState extends ConsumerState<FarmActivitiesPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..forward();

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  void _selectActivity(String activity) {
    final values = switch (activity) {
      'crops' => <String>{'crops'},
      'animals' => <String>{'animals'},
      'both' => <String>{'crops', 'animals'},
      _ => <String>{},
    };
    ref.read(onboardingProvider.notifier).setFarmActivities(values);
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(onboardingProvider).farmActivities;
    final selectedActivity = selected.length == 2
        ? 'both'
        : selected.contains('crops')
        ? 'crops'
        : selected.contains('animals')
        ? 'animals'
        : '';
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final animation = reduceMotion
        ? const AlwaysStoppedAnimation<double>(1)
        : CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic);

    return Scaffold(
      backgroundColor: const Color(0xFF174B2B),
      body: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 11, sigmaY: 11),
            child: Image.asset(
              'assets/images/home_farm_background.png',
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const ColoredBox(
                color: Color(0xFF174B2B),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x55102C1B),
                  Color(0x33102C1B),
                  Color(0x88102C1B),
                ],
              ),
            ),
          ),
          SafeArea(
            child: FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: reduceMotion
                    ? const AlwaysStoppedAnimation<Offset>(Offset.zero)
                    : Tween<Offset>(
                        begin: const Offset(0, 0.035),
                        end: Offset.zero,
                      ).animate(animation),
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 34,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          children: [
                            Row(
                              children: [
                                IconButton(
                                  onPressed: () =>
                                      context.go(AppRoutes.accountType),
                                  icon: const Icon(
                                    Icons.arrow_back_rounded,
                                    color: Colors.white,
                                  ),
                                  tooltip: 'Back',
                                ),
                                const Spacer(),
                                Text(
                                  'STEP 2 OF 5',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(
                                        color: Colors.white.withValues(
                                          alpha: 0.9,
                                        ),
                                        letterSpacing: 1.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                                const Spacer(),
                                const SizedBox(width: 48),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: List.generate(5, (index) {
                                final active = index <= 1;
                                return Expanded(
                                  child: Container(
                                    height: 5,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? const Color(0xFF42D477)
                                          : Colors.white.withValues(
                                              alpha: 0.35,
                                            ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                );
                              }),
                            ),
                            const SizedBox(height: 28),
                            Text(
                              'What do you mainly do\non your farm?',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    height: 1.12,
                                    letterSpacing: -0.6,
                                    shadows: const [
                                      Shadow(
                                        color: Color(0x99000000),
                                        blurRadius: 16,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Choose the activity that best describes your farm.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.94),
                                    height: 1.4,
                                  ),
                            ),
                            const SizedBox(height: 24),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(30),
                                child: BackdropFilter(
                                  filter: ui.ImageFilter.blur(
                                    sigmaX: 18,
                                    sigmaY: 18,
                                  ),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.fromLTRB(
                                      15,
                                      18,
                                      15,
                                      16,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.19,
                                      ),
                                      borderRadius: BorderRadius.circular(30),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.42,
                                        ),
                                        width: 1.2,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x3300180D),
                                          blurRadius: 28,
                                          offset: Offset(0, 12),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      children: [
                                        _FarmActivityChoice(
                                          title: 'Crops',
                                          subtitle:
                                              'Growing food, cash crops, fruits and vegetables',
                                          icon: Icons.grass_rounded,
                                          selected:
                                              selectedActivity == 'crops',
                                          onTap: () =>
                                              _selectActivity('crops'),
                                        ),
                                        const SizedBox(height: 13),
                                        _FarmActivityChoice(
                                          title: 'Animals',
                                          subtitle:
                                              'Rearing livestock, poultry, fish and other animals',
                                          icon: Icons.pets_rounded,
                                          selected:
                                              selectedActivity == 'animals',
                                          onTap: () =>
                                              _selectActivity('animals'),
                                        ),
                                        const SizedBox(height: 13),
                                        _FarmActivityChoice(
                                          title: 'Both',
                                          subtitle:
                                              'I grow crops and keep animals on my farm',
                                          icon: Icons.agriculture_rounded,
                                          selected: selectedActivity == 'both',
                                          onTap: () => _selectActivity('both'),
                                        ),
                                        const SizedBox(height: 18),
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(13),
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.13,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Icon(
                                                Icons.lightbulb_outline_rounded,
                                                color: Color(0xFFFFD66B),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  'We’ll tailor your Agricore tools and farm dashboard to your selection.',
                                                  style: TextStyle(
                                                    color: Colors.white
                                                        .withValues(alpha: 0.95),
                                                    fontSize: 12.5,
                                                    height: 1.4,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        SizedBox(
                                          width: double.infinity,
                                          height: 56,
                                          child: FilledButton(
                                            onPressed: selected.isEmpty
                                                ? null
                                                : () => context.go(
                                                    AppRoutes.cropProduction,
                                                  ),
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF18B94F),
                                              disabledBackgroundColor:
                                                  Colors.white24,
                                              foregroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(17),
                                              ),
                                            ),
                                            child: const Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  'Continue',
                                                  style: TextStyle(
                                                    fontSize: 17,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                SizedBox(width: 10),
                                                Icon(
                                                  Icons.arrow_forward_rounded,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () =>
                                  context.go(AppRoutes.accountType),
                              child: const Text(
                                'Back',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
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
    );
  }
}

class _FarmActivityChoice extends StatelessWidget {
  const _FarmActivityChoice({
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
  Widget build(BuildContext context) {
    const accent = Color(0xFF42D477);
    return Material(
      color: selected
          ? const Color(0xFF145B32).withValues(alpha: 0.91)
          : Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(21),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(21),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 91),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(21),
            border: Border.all(
              color: selected ? accent : Colors.white.withValues(alpha: 0.38),
              width: selected ? 2.1 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.95),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: Colors.white, size: 28),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? accent : Colors.white,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CropProductionPage extends ConsumerWidget {
  const CropProductionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      const ProductionTypesPage();
}

class AnimalProductionPage extends ConsumerWidget {
  const AnimalProductionPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      const ProductionTypesPage();
}

class ProductionTypesPage extends ConsumerWidget {
  const ProductionTypesPage({super.key});

  static const _animalOptions = [
    ('livestock', 'Livestock Production', 'Cattle, goats, sheep, pigs and other farm animals', Icons.pets_rounded),
    ('poultry', 'Poultry Production', 'Chickens, ducks, turkeys and other birds', Icons.egg_alt_rounded),
    ('aquaculture', 'Aquaculture', 'Fish farming and other aquatic production', Icons.water_rounded),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);
    final hasCrops = state.farmActivities.contains('crops');
    final hasAnimals = state.farmActivities.contains('animals');
    final selectedCrop = state.cropProductionTypes.contains('crop_production');

    void toggleCrop() {
      notifier.setCropProductionTypes(
        selectedCrop ? <String>{} : <String>{'crop_production'},
      );
    }

    void toggleAnimal(String value) {
      final next = Set<String>.of(state.animalProductionTypes);
      if (!next.add(value)) next.remove(value);
      notifier.setAnimalProductionTypes(next);
    }

    final canContinue =
        (!hasCrops || selectedCrop) &&
        (!hasAnimals || state.animalProductionTypes.isNotEmpty);

    return Scaffold(
      backgroundColor: const Color(0xFF174B2B),
      body: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 11, sigmaY: 11),
            child: Image.asset(
              'assets/images/home_farm_background.png',
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: Color(0xFF174B2B)),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x55102C1B),
                  Color(0x33102C1B),
                  Color(0x99102C1B),
                ],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            IconButton(
                              onPressed: () => context.go(AppRoutes.farmActivities),
                              icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                              tooltip: 'Back',
                            ),
                            const Spacer(),
                            Text(
                              'STEP 3 OF 5',
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                color: Colors.white,
                                letterSpacing: 1.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Spacer(),
                            const SizedBox(width: 48),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: List.generate(5, (index) => Expanded(
                            child: Container(
                              height: 5,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color: index < 3
                                    ? const Color(0xFF42D477)
                                    : Colors.white.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          )),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Choose your production\ntypes',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            height: 1.12,
                            letterSpacing: -0.5,
                            shadows: const [
                              Shadow(color: Color(0x99000000), blurRadius: 16, offset: Offset(0, 3)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          'Select every type of production on your farm.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.94),
                          ),
                        ),
                        const SizedBox(height: 22),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(28),
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(14, 17, 14, 16),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.19),
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.42)),
                                boxShadow: const [
                                  BoxShadow(color: Color(0x3300180D), blurRadius: 28, offset: Offset(0, 12)),
                                ],
                              ),
                              child: Column(
                                children: [
                                  if (hasCrops) ...[
                                    _ProductionTypeChoice(
                                      title: 'Crop Production',
                                      subtitle: 'Cereals, vegetables, fruits and cash crops',
                                      icon: Icons.grass_rounded,
                                      selected: selectedCrop,
                                      onTap: toggleCrop,
                                    ),
                                    if (hasAnimals) const SizedBox(height: 13),
                                  ],
                                  if (hasAnimals)
                                    for (var i = 0; i < _animalOptions.length; i++) ...[
                                      _ProductionTypeChoice(
                                        title: _animalOptions[i].$2,
                                        subtitle: _animalOptions[i].$3,
                                        icon: _animalOptions[i].$4,
                                        selected: state.animalProductionTypes.contains(_animalOptions[i].$1),
                                        onTap: () => toggleAnimal(_animalOptions[i].$1),
                                      ),
                                      if (i != _animalOptions.length - 1) const SizedBox(height: 13),
                                    ],
                                  const SizedBox(height: 18),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(13),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.13),
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Icon(Icons.tips_and_updates_outlined, color: Color(0xFFFFD66B)),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            'You can select more than one. Agricore will use these choices to set up the right tools for your farm.',
                                            style: TextStyle(color: Colors.white.withValues(alpha: 0.95), fontSize: 12.5, height: 1.4),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 56,
                                    child: FilledButton(
                                      onPressed: canContinue ? () => context.go(AppRoutes.farmProduce) : null,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(0xFF18B94F),
                                        disabledBackgroundColor: Colors.white24,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                                      ),
                                      child: const Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text('Continue', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                                          SizedBox(width: 10),
                                          Icon(Icons.arrow_forward_rounded),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () => context.go(AppRoutes.farmActivities),
                          child: const Text('Back', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductionTypeChoice extends StatelessWidget {
  const _ProductionTypeChoice({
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
  Widget build(BuildContext context) {
    const accent = Color(0xFF42D477);
    return Material(
      color: selected
          ? const Color(0xFF145B32).withValues(alpha: 0.91)
          : Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(21),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(21),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          constraints: const BoxConstraints(minHeight: 88),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(21),
            border: Border.all(
              color: selected ? accent : Colors.white.withValues(alpha: 0.38),
              width: selected ? 2.1 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(color: accent, shape: BoxShape.circle),
                child: Icon(icon, color: Colors.white, size: 27),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15.5)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(color: Colors.white.withValues(alpha: 0.92), fontSize: 11.8, height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                color: selected ? accent : Colors.white,
                size: 24,
              ),
            ],
          ),
        ),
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
