import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../security/authentication/biometric_auth.dart';
import '../providers/onboarding_provider.dart';

class PermissionsPage extends ConsumerWidget {
  const PermissionsPage({super.key});

  static const _forest = Color(0xFF174B32);
  static const _green = Color(0xFF28764B);
  static const _canvas = Color(0xFFF5F8F3);
  static const _ink = Color(0xFF20352A);
  static const _muted = Color(0xFF718078);

  Future<void> _continue(BuildContext context, WidgetRef ref) async {
    // These are onboarding preferences. The operating-system permission is
    // requested later, at the point where the feature is first used.
    context.go(AppRoutes.language);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);

    return Scaffold(
      backgroundColor: _canvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: _forest,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.eco_rounded, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('AGRICORE', style: TextStyle(
                          color: _forest, fontSize: 14, fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        )),
                        SizedBox(height: 2),
                        Text('Your farm. Connected.', style: TextStyle(
                          color: _muted, fontSize: 11, fontWeight: FontWeight.w600,
                        )),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go(AppRoutes.language),
                    child: const Text('Skip', style: TextStyle(color: _muted)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(
                children: List.generate(5, (index) => Expanded(
                  child: Container(
                    height: 4,
                    margin: EdgeInsets.only(right: index == 4 ? 0 : 6),
                    decoration: BoxDecoration(
                      color: index == 0 ? _green : const Color(0xFFDDE6DE),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                )),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [_forest, Color(0xFF286B45)],
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          right: -8,
                          top: -8,
                          child: Icon(Icons.agriculture_rounded,
                            size: 112, color: Colors.white.withValues(alpha: .09)),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(30),
                              ),
                              child: const Text('STEP 1 OF 5', style: TextStyle(
                                color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              )),
                            ),
                            const SizedBox(height: 18),
                            const Text('Let Agricore work
better for you.',
                              style: TextStyle(color: Colors.white, fontSize: 27,
                                height: 1.12, fontWeight: FontWeight.w900, letterSpacing: -.5)),
                            const SizedBox(height: 10),
                            Text(
                              'Choose the features you want to use. You can change these preferences later.',
                              style: TextStyle(color: Colors.white.withValues(alpha: .84),
                                fontSize: 13, height: 1.5),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 25),
                  const Text('RECOMMENDED ACCESS', style: TextStyle(
                    color: _muted, fontSize: 11, fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  )),
                  const SizedBox(height: 11),
                  _AccessTile(
                    icon: Icons.notifications_active_outlined,
                    tint: const Color(0xFFEAF3E9),
                    iconColor: _green,
                    title: 'Farm reminders',
                    description: 'Vaccination dates, tasks, breeding alerts and important updates.',
                    value: state.notifications,
                    onChanged: (value) => notifier.setPermissions(
                      notifications: value, location: state.location),
                  ),
                  const SizedBox(height: 11),
                  _AccessTile(
                    icon: Icons.location_on_outlined,
                    tint: const Color(0xFFFFF3DF),
                    iconColor: const Color(0xFFB17B25),
                    title: 'Location services',
                    description: 'Attach farm locations, support field records and improve local services.',
                    value: state.location,
                    onChanged: (value) => notifier.setPermissions(
                      notifications: state.notifications, location: value),
                  ),
                  const SizedBox(height: 11),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 15, 12, 15),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(19),
                      border: Border.all(color: const Color(0xFFE5EBE5)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 43,
                          height: 43,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF0FA),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.fingerprint_rounded,
                            color: Color(0xFF5867A6), size: 23),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Biometric unlock', style: TextStyle(
                                color: _ink, fontSize: 14, fontWeight: FontWeight.w800)),
                              SizedBox(height: 4),
                              Text('Use your device fingerprint or face recognition.',
                                style: TextStyle(color: _muted, fontSize: 11, height: 1.4)),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: state.biometric,
                          activeColor: _green,
                          onChanged: (value) async {
                            if (!value) {
                              notifier.setBiometric(false);
                              return;
                            }
                            try {
                              final auth = BiometricAuth();
                              if (await auth.isAvailable() &&
                                  await auth.authenticate()) {
                                notifier.setBiometric(true);
                              } else if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text(
                                    'Biometric authentication is not available on this device.')),
                                );
                              }
                            } on Exception {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text(
                                    'Could not enable biometric unlock. You can set it up later.')),
                                );
                              }
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF1EB),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lock_outline_rounded, color: _green, size: 18),
                        SizedBox(width: 9),
                        Expanded(child: Text(
                          'You stay in control. Agricore will ask for device permissions only when a feature needs them.',
                          style: TextStyle(color: _forest, fontSize: 11, height: 1.45),
                        )),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 18),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFE8EDE8))),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _forest,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () => _continue(context, ref),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('Continue', style: TextStyle(fontWeight: FontWeight.w800)),
                      SizedBox(width: 9),
                      Icon(Icons.arrow_forward_rounded, size: 19),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccessTile extends StatelessWidget {
  const _AccessTile({
    required this.icon,
    required this.tint,
    required this.iconColor,
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color tint;
  final Color iconColor;
  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(15, 15, 11, 15),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      border: Border.all(color: const Color(0xFFE5EBE5)),
    ),
    child: Row(
      children: [
        Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: iconColor, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(
                color: PermissionsPage._ink, fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(description, style: const TextStyle(
                color: PermissionsPage._muted, fontSize: 11, height: 1.4)),
            ],
          ),
        ),
        const SizedBox(width: 6),
        Switch.adaptive(value: value, activeColor: PermissionsPage._green, onChanged: onChanged),
      ],
    ),
  );
}
