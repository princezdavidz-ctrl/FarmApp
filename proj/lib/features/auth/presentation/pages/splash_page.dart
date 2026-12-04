import 'package:flutter/material.dart';
import '../../../../shared/widgets/farm_app_mark.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/routes/app_routes.dart';
import '../../../onboarding/presentation/providers/onboarding_provider.dart';
import '../../domain/entities/session.dart';
import '../providers/auth_provider.dart';
import '../../../../security/authentication/pin_auth.dart';
import '../../../settings/data/settings_local_data_source.dart';
import '../providers/auth_providers.dart';

class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage>
    with TickerProviderStateMixin {
  bool _navigated = false;
  final DateTime _startedAt = DateTime.now();

  late final AnimationController _introController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );

  late final Animation<Offset> _logoSlide = Tween<Offset>(
    begin: const Offset(0, -1.15),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _introController,
    curve: const Interval(0.08, 0.48, curve: Curves.easeOutBack),
  ));

  late final Animation<double> _logoFade = CurvedAnimation(
    parent: _introController,
    curve: const Interval(0.08, 0.36, curve: Curves.easeOut),
  );

  late final Animation<Offset> _wordmarkSlide = Tween<Offset>(
    begin: const Offset(-1.25, 0),
    end: Offset.zero,
  ).animate(CurvedAnimation(
    parent: _introController,
    curve: const Interval(0.34, 0.68, curve: Curves.easeOutCubic),
  ));

  late final Animation<double> _wordmarkFade = CurvedAnimation(
    parent: _introController,
    curve: const Interval(0.34, 0.58, curve: Curves.easeOut),
  );

  late final Animation<double> _taglineFade = CurvedAnimation(
    parent: _introController,
    curve: const Interval(0.62, 0.88, curve: Curves.easeOut),
  );

  @override
  void initState() {
    super.initState();
    _introController.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) => _navigate());
  }

  Future<void> _navigate() async {
    if (_navigated || !mounted) return;
    Session? session;
    try {
      session = await ref.read(sessionRestoreProvider.future);
    } catch (_) {
      ref.read(authProvider.notifier).clearSession();
    }
    if (!mounted) return;
    if (session != null) {
      bool hasPin;
      try {
        final security = await SettingsLocalDataSource().readSecuritySettings();
        hasPin = await PinAuth().hasPin || security.hasBiometricEnabled;
      } catch (_) {
        await _finishSplashTransition();
        if (!mounted) return;
        _navigated = true;
        context.go(AppRoutes.login);
        return;
      }
      if (!mounted) return;
      await _finishSplashTransition();
      if (!mounted) return;
      _navigated = true;
      context.go(
        hasPin
            ? AppRoutes.pinLock
            : session.selectedFarm != null
                ? AppRoutes.home
                : AppRoutes.farmSelection,
      );
      return;
    }

    bool onboardingCompleted;
    try {
      onboardingCompleted = await ref.read(onboardingCompletedProvider.future);
    } catch (_) {
      onboardingCompleted = true;
    }
    if (!mounted) return;
    await _finishSplashTransition();
    if (!mounted) return;
    _navigated = true;
    context.go(onboardingCompleted ? AppRoutes.login : AppRoutes.permissions);
  }

  Future<void> _finishSplashTransition() async {
    const minimumVisible = Duration(milliseconds: 2300);
    final remaining = minimumVisible - DateTime.now().difference(_startedAt);
    if (remaining > Duration.zero) await Future<void>.delayed(remaining);
  }

  @override
  void dispose() {
    _introController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final logoSlide = reduceMotion
        ? const AlwaysStoppedAnimation<Offset>(Offset.zero)
        : _logoSlide;
    final logoFade = reduceMotion
        ? const AlwaysStoppedAnimation<double>(1)
        : _logoFade;
    final wordmarkSlide = reduceMotion
        ? const AlwaysStoppedAnimation<Offset>(Offset.zero)
        : _wordmarkSlide;
    final wordmarkFade = reduceMotion
        ? const AlwaysStoppedAnimation<double>(1)
        : _wordmarkFade;
    final taglineFade = reduceMotion
        ? const AlwaysStoppedAnimation<double>(1)
        : _taglineFade;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/home_farm_background.png',
            fit: BoxFit.cover,
            alignment: Alignment.center,
            errorBuilder: (_, __, ___) => const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF77C9EF), Color(0xFF0C6638)],
                ),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.center,
                colors: [
                  Color(0x3300180D),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Column(
                  children: [
                    SizedBox(height: constraints.maxHeight * 0.105),
                    SlideTransition(
                      position: logoSlide,
                      child: FadeTransition(
                        opacity: logoFade,
                        child: const FarmAppMark(size: 112),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SlideTransition(
                      position: wordmarkSlide,
                      child: FadeTransition(
                        opacity: wordmarkFade,
                        child: Column(
                          children: [
                            Text(
                              'Agricore',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.1,
                                shadows: const [
                                  Shadow(
                                    color: Color(0x9900180D),
                                    blurRadius: 14,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'TECHNOLOGIES LTD',
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                color: Colors.white.withValues(alpha: 0.94),
                                fontWeight: FontWeight.w700,
                                letterSpacing: 3.2,
                                shadows: const [
                                  Shadow(
                                    color: Color(0x9900180D),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FadeTransition(
                      opacity: taglineFade,
                      child: Text(
                        'Intelligent Agriculture. Connected Future.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.25,
                          shadows: const [
                            Shadow(
                              color: Color(0x9900180D),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 34),
                      child: FadeTransition(
                        opacity: taglineFade,
                        child: Column(
                          children: [
                            SizedBox(
                              width: 112,
                              child: LinearProgressIndicator(
                                value: reduceMotion ? 0.55 : null,
                                minHeight: 3,
                                borderRadius: BorderRadius.circular(99),
                                backgroundColor: Colors.white.withValues(alpha: 0.38),
                                color: const Color(0xFFB9E66A),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Growing a smarter future',
                              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                shadows: const [
                                  Shadow(
                                    color: Color(0x9900180D),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
