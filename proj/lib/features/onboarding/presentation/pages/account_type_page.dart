import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../providers/onboarding_provider.dart';

class AccountTypePage extends ConsumerStatefulWidget {
  const AccountTypePage({super.key});

  @override
  ConsumerState<AccountTypePage> createState() => _AccountTypePageState();
}

class _AccountTypePageState extends ConsumerState<AccountTypePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..forward();

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  void _continue(FarmAccessType selected) {
    if (selected == FarmAccessType.join) {
      context.go(AppRoutes.createAccount);
      return;
    }
    context.go(AppRoutes.farmActivities);
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(onboardingProvider).farmAccessType;
    final notifier = ref.read(onboardingProvider.notifier);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final animation = reduceMotion
        ? const AlwaysStoppedAnimation<double>(1)
        : CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic);
    final slide = reduceMotion
        ? const AlwaysStoppedAnimation<Offset>(Offset.zero)
        : Tween<Offset>(
            begin: const Offset(0, 0.035),
            end: Offset.zero,
          ).animate(animation);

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
              errorBuilder: (_, __, ___) => const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF8BCBEB), Color(0xFF14532D)],
                  ),
                ),
              ),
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
            child: FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: slide,
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 38,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          children: [
                            const SizedBox(height: 22),
                            Text(
                              'Choose Account Type',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.7,
                                    shadows: const [
                                      Shadow(
                                        color: Color(0x99000000),
                                        blurRadius: 16,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Select how you want to use Agricore',
                              textAlign: TextAlign.center,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: Colors.white.withValues(alpha: 0.96),
                                    fontWeight: FontWeight.w500,
                                    shadows: const [
                                      Shadow(
                                        color: Color(0x77000000),
                                        blurRadius: 10,
                                      ),
                                    ],
                                  ),
                            ),
                            const SizedBox(height: 25),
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
                                    padding: const EdgeInsets.all(15),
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
                                        _AccountOption(
                                          icon: Icons.agriculture_rounded,
                                          title: 'Individual Farmer',
                                          description:
                                              'For an individual managing their '
                                              'own farm, livestock, crops and '
                                              'agricultural activities.',
                                          selected: selected ==
                                              FarmAccessType.individual,
                                          accent: const Color(0xFF22B94F),
                                          onTap: () => notifier.setFarmAccessType(
                                            FarmAccessType.individual,
                                          ),
                                        ),
                                        const SizedBox(height: 13),
                                        _AccountOption(
                                          icon: Icons.domain_rounded,
                                          title: 'Corporate Farm',
                                          description:
                                              'For registered agricultural '
                                              'companies, institutions, '
                                              'cooperatives and large-scale '
                                              'farm operations.',
                                          selected: selected ==
                                              FarmAccessType.corporate,
                                          accent: const Color(0xFF22B94F),
                                          onTap: () => notifier.setFarmAccessType(
                                            FarmAccessType.corporate,
                                          ),
                                        ),
                                        const SizedBox(height: 13),
                                        _AccountOption(
                                          icon: Icons.handshake_rounded,
                                          title: 'Join an Existing Farm',
                                          description:
                                              'If you have an invitation to '
                                              'join a farm managed on Agricore.',
                                          selected:
                                              selected == FarmAccessType.join,
                                          accent: const Color(0xFF22B94F),
                                          onTap: () => notifier.setFarmAccessType(
                                            FarmAccessType.join,
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        SizedBox(
                                          width: double.infinity,
                                          height: 56,
                                          child: FilledButton(
                                            onPressed: () => _continue(selected),
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF18B94F),
                                              foregroundColor: Colors.white,
                                              elevation: 5,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                              ),
                                            ),
                                            child: const Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Text(
                                                  'Continue',
                                                  style: TextStyle(
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                SizedBox(width: 12),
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
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () => context.go(AppRoutes.country),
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

class _AccountOption extends StatelessWidget {
  const _AccountOption({
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? const Color(0xFF145B32).withValues(alpha: 0.88)
          : Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(21),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(21),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 118),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(21),
            border: Border.all(
              color: selected
                  ? accent
                  : Colors.white.withValues(alpha: 0.42),
              width: selected ? 2.2 : 1.1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.28),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 29),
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
                    const SizedBox(height: 6),
                    Text(
                      description,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.94),
                        fontSize: 12.5,
                        height: 1.35,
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
                size: 25,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
