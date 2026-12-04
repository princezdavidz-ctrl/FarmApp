import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../features/settings/presentation/providers/settings_providers.dart';
import '../../data/language_catalog.dart';
import '../providers/onboarding_provider.dart';

class LanguagePage extends ConsumerStatefulWidget {
  const LanguagePage({super.key});

  @override
  ConsumerState<LanguagePage> createState() => _LanguagePageState();
}

class _LanguagePageState extends ConsumerState<LanguagePage>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );

  late final Animation<double> _headingFade = CurvedAnimation(
    parent: _entrance,
    curve: const Interval(0.05, 0.42, curve: Curves.easeOut),
  );
  late final Animation<Offset> _headingSlide = Tween<Offset>(
    begin: const Offset(0, 0.16),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _entrance,
    curve: const Interval(0.05, 0.48, curve: Curves.easeOutCubic),
  ));
  late final Animation<double> _panelFade = CurvedAnimation(
    parent: _entrance,
    curve: const Interval(0.22, 0.72, curve: Curves.easeOut),
  );
  late final Animation<Offset> _panelSlide = Tween<Offset>(
    begin: const Offset(0, 0.12),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _entrance,
    curve: const Interval(0.18, 0.78, curve: Curves.easeOutCubic),
  ));

  String _query = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _entrance.forward();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _entrance.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (_saving) return;
    setState(() => _saving = true);
    final selected = ref.read(onboardingProvider);
    // Only en/sw currently have bundled app translations. Other catalogue
    // entries remain selectable, but are not falsely applied as translated UI.
    if (selected.languageCode == 'en' || selected.languageCode == 'sw') {
      try {
        await ref
            .read(userPreferencesProvider.notifier)
            .updateLanguage(selected.languageCode);
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save your language choice.')),
        );
        setState(() => _saving = false);
        return;
      }
    }
    if (!mounted) return;
    context.go(AppRoutes.country);
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(onboardingProvider);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final matches = languageCatalog.where((language) {
      final query = _query.trim().toLowerCase();
      if (query.isEmpty) return true;
      return language.name.toLowerCase().contains(query) ||
          language.nativeName.toLowerCase().contains(query) ||
          language.code.toLowerCase().contains(query);
    }).toList()
      ..sort((a, b) {
        if (a.code == selected.languageCode) return -1;
        if (b.code == selected.languageCode) return 1;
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
      extendBody: true,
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
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 22),
                        child: Column(
                          children: [
                            Text(
                              'Welcome to Agricore',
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
                              'Select your language',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: Colors.white.withValues(alpha: 0.96),
                                fontWeight: FontWeight.w600,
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
                                      hintText: 'Search any language or native name…',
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
                                  const SizedBox(height: 14),
                                  Expanded(
                                    child: matches.isEmpty
                                        ? Center(
                                            child: Text(
                                              'No languages found',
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
                                              final language = matches[index];
                                              final isSelected = selected.languageCode == language.code;
                                              return _LanguageTile(
                                                language: language,
                                                selected: isSelected,
                                                onTap: () => ref
                                                    .read(onboardingProvider.notifier)
                                                    .setLanguage(name: language.name, code: language.code),
                                              );
                                            },
                                          ),
                                  ),
                                  const SizedBox(height: 14),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 62,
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
                                        onPressed: _saving ? null : _continue,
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
                                                  Text('Continue', style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)),
                                                  SizedBox(width: 12),
                                                  Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 28),
                                                ],
                                              ),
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
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.language,
    required this.selected,
    required this.onTap,
  });

  final AppLanguage language;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = Colors.white.withValues(alpha: 0.98);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: selected
            ? const Color(0x6634D42E)
            : Colors.white.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 230),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 66),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: selected
                    ? const Color(0xFFB8FF35)
                    : Colors.white.withValues(alpha: 0.12),
                width: selected ? 1.8 : 0.7,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0x22FFFFFF),
                    shape: BoxShape.circle,
                  ),
                  child: Text(language.flag, style: const TextStyle(fontSize: 27)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        language.nativeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: foreground, fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      if (language.nativeName != language.name)
                        Text(
                          language.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: foreground.withValues(alpha: 0.76), fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 25,
                  height: 25,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? const Color(0xFF20D52F) : Colors.transparent,
                    border: Border.all(
                      color: selected ? Colors.white : Colors.white.withValues(alpha: 0.9),
                      width: selected ? 3 : 2,
                    ),
                    boxShadow: selected
                        ? const [BoxShadow(color: Color(0xAA39EF39), blurRadius: 12, spreadRadius: 1)]
                        : null,
                  ),
                  child: selected ? const Icon(Icons.check, color: Colors.white, size: 15) : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}