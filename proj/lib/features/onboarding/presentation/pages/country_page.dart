import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../data/country_catalog.dart';
import '../../data/location_country_service.dart';
import '../providers/onboarding_provider.dart';

class CountryPage extends ConsumerStatefulWidget {
  const CountryPage({super.key});

  @override
  ConsumerState<CountryPage> createState() => _CountryPageState();
}

class _CountryPageState extends ConsumerState<CountryPage>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  late final Animation<double> _headingFade = CurvedAnimation(
    parent: _entrance,
    curve: const Interval(0.04, 0.42, curve: Curves.easeOut),
  );
  late final Animation<Offset> _headingSlide = Tween<Offset>(
    begin: const Offset(0, 0.14),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _entrance,
    curve: const Interval(0.04, 0.48, curve: Curves.easeOutCubic),
  ));
  late final Animation<double> _panelFade = CurvedAnimation(
    parent: _entrance,
    curve: const Interval(0.18, 0.78, curve: Curves.easeOut),
  );
  late final Animation<Offset> _panelSlide = Tween<Offset>(
    begin: const Offset(0, 0.12),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _entrance,
    curve: const Interval(0.16, 0.82, curve: Curves.easeOutCubic),
  ));

  String _query = '';
  bool _detecting = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _entrance.forward();
    _detectCountry();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _entrance.dispose();
    super.dispose();
  }

  Future<void> _detectCountry() async {
    try {
      final detected = await LocationCountryService().detectCountry();
      if (!mounted || detected == null) return;
      final match = countryCatalog
          .where((country) => country.name.toLowerCase() == detected.toLowerCase())
          .firstOrNull;
      if (match != null && ref.read(onboardingProvider).country == null) {
        ref.read(onboardingProvider.notifier).setCountry(match.name);
      }
    } on Exception {
      // Country detection is optional; users can always select manually.
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  Future<void> _continue() async {
    if (_saving || ref.read(onboardingProvider).country == null) return;
    setState(() => _saving = true);
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;
    context.go(AppRoutes.accountType);
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(onboardingProvider).country;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final matches = countryCatalog.where((country) {
      final query = _query.trim().toLowerCase();
      return query.isEmpty || country.name.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) {
        if (a.name == selected) return -1;
        if (b.name == selected) return 1;
        if (_query.isEmpty && a.name == 'Kenya') return -1;
        if (_query.isEmpty && b.name == 'Kenya') return 1;
        return a.name.compareTo(b.name);
      });

    final headingFade = reduceMotion
        ? const AlwaysStoppedAnimation<double>(1)
        : _headingFade;
    final panelFade = reduceMotion
        ? const AlwaysStoppedAnimation<double>(1)
        : _panelFade;
    final headingSlide = reduceMotion
        ? const AlwaysStoppedAnimation<Offset>(Offset.zero)
        : _headingSlide;
    final panelSlide = reduceMotion
        ? const AlwaysStoppedAnimation<Offset>(Offset.zero)
        : _panelSlide;

    return Scaffold(
      backgroundColor: const Color(0xFF164B2C),
      body: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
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
                  Color(0x55102C1B),
                ],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
              child: Column(
                children: [
                  FadeTransition(
                    opacity: headingFade,
                    child: SlideTransition(
                      position: headingSlide,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 10, 4, 20),
                        child: Column(
                          children: [
                            Text(
                              'Where are you based?',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                                shadows: const [
                                  Shadow(color: Color(0x99000000), blurRadius: 16, offset: Offset(0, 3)),
                                ],
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              'Choose your country to personalise your farming experience',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: Colors.white.withValues(alpha: 0.96),
                                fontWeight: FontWeight.w500,
                                shadows: const [
                                  Shadow(color: Color(0x77000000), blurRadius: 10),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: FadeTransition(
                      opacity: panelFade,
                      child: SlideTransition(
                        position: panelSlide,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(32),
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.19),
                                borderRadius: BorderRadius.circular(32),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.42),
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
                                  TextField(
                                    controller: _searchController,
                                    onChanged: (value) => setState(() => _query = value),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    cursorColor: const Color(0xFFB9F56B),
                                    decoration: InputDecoration(
                                      hintText: 'Search your country…',
                                      hintStyle: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.82),
                                        fontWeight: FontWeight.w500,
                                      ),
                                      prefixIcon: const Icon(Icons.search, color: Colors.white, size: 27),
                                      suffixIcon: _query.isEmpty
                                          ? null
                                          : IconButton(
                                              tooltip: 'Clear search',
                                              onPressed: () {
                                                _searchController.clear();
                                                setState(() => _query = '');
                                              },
                                              icon: const Icon(Icons.close, color: Colors.white),
                                            ),
                                      filled: true,
                                      fillColor: Colors.white.withValues(alpha: 0.12),
                                      contentPadding: const EdgeInsets.symmetric(vertical: 17, horizontal: 16),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(22),
                                        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(22),
                                        borderSide: const BorderSide(color: Color(0xFFB9F56B), width: 1.8),
                                      ),
                                    ),
                                  ),
                                  if (_detecting) ...[
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                        ),
                                        const SizedBox(width: 9),
                                        Text(
                                          'Finding your location…',
                                          style: TextStyle(color: Colors.white.withValues(alpha: 0.92)),
                                        ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  Expanded(
                                    child: matches.isEmpty
                                        ? Center(
                                            child: Text(
                                              'No countries found',
                                              style: TextStyle(color: Colors.white.withValues(alpha: 0.95), fontWeight: FontWeight.w600),
                                            ),
                                          )
                                        : ListView.separated(
                                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                                            itemCount: matches.length,
                                            separatorBuilder: (_, __) => Divider(
                                              height: 1,
                                              indent: 58,
                                              color: Colors.white.withValues(alpha: 0.24),
                                            ),
                                            itemBuilder: (context, index) {
                                              final country = matches[index];
                                              final isSelected = selected == country.name;
                                              return Material(
                                                color: Colors.transparent,
                                                child: InkWell(
                                                  borderRadius: BorderRadius.circular(16),
                                                  onTap: () => ref
                                                      .read(onboardingProvider.notifier)
                                                      .setCountry(country.name),
                                                  child: Padding(
                                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                                                    child: Row(
                                                      children: [
                                                        Text(country.flag, style: const TextStyle(fontSize: 27)),
                                                        const SizedBox(width: 14),
                                                        Expanded(
                                                          child: Text(
                                                            country.name,
                                                            style: TextStyle(
                                                              color: Colors.white,
                                                              fontSize: 15.5,
                                                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                                            ),
                                                          ),
                                                        ),
                                                        AnimatedContainer(
                                                          duration: const Duration(milliseconds: 180),
                                                          width: 25,
                                                          height: 25,
                                                          decoration: BoxDecoration(
                                                            shape: BoxShape.circle,
                                                            color: isSelected ? const Color(0xFFB9F56B) : Colors.transparent,
                                                            border: Border.all(
                                                              color: isSelected ? const Color(0xFFB9F56B) : Colors.white.withValues(alpha: 0.75),
                                                              width: 1.5,
                                                            ),
                                                          ),
                                                          child: isSelected
                                                              ? const Icon(Icons.check, size: 17, color: Color(0xFF164B2C))
                                                              : null,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                  ),
                                  const SizedBox(height: 14),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 60,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(
                                          colors: [Color(0xFF35D32B), Color(0xFF087B35), Color(0xFF005C2C)],
                                        ),
                                        borderRadius: BorderRadius.circular(40),
                                        border: Border.all(color: Colors.white.withValues(alpha: 0.88), width: 1.5),
                                        boxShadow: const [
                                          BoxShadow(color: Color(0x5536E53A), blurRadius: 20, spreadRadius: 1),
                                        ],
                                      ),
                                      child: ElevatedButton(
                                        onPressed: _saving || selected == null ? null : _continue,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.transparent,
                                          disabledBackgroundColor: Colors.transparent,
                                          shadowColor: Colors.transparent,
                                          shape: const StadiumBorder(),
                                        ),
                                        child: _saving
                                            ? const SizedBox(
                                                width: 23,
                                                height: 23,
                                                child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                                              )
                                            : const Row(
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                children: [
                                                  Text('Continue', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                                                  SizedBox(width: 10),
                                                  Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 21),
                                                ],
                                              ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: () => context.go(AppRoutes.language),
                                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white70, size: 18),
                                    label: const Text('Back to language', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
