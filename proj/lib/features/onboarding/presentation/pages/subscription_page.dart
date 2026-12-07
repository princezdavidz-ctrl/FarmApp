import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../shared/widgets/farm_app_mark.dart';
import '../../../auth/presentation/providers/auth_providers.dart';

class SubscriptionPage extends ConsumerStatefulWidget {
  const SubscriptionPage({super.key});

  @override
  ConsumerState<SubscriptionPage> createState() => _SubscriptionPageState();
}

class _SubscriptionPageState extends ConsumerState<SubscriptionPage> {
  String? _plan;
  String? _plansError;
  List<Map<String, dynamic>> _plans = [];
  bool _loadingPlans = true;

  Map<String, dynamic>? get _selectedPlan {
    for (final plan in _plans) {
      if (plan['code'] == _plan) return plan;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _loadPlans();
  }

  Future<void> _loadPlans() async {
    if (mounted) {
      setState(() {
        _loadingPlans = true;
        _plansError = null;
      });
    }
    try {
      final response = await ref.read(dioProvider).get('/subscription-plans');
      final plans = List<Map<String, dynamic>>.from(
        (response.data['data'] as List<dynamic>? ?? []).map(
          (plan) => Map<String, dynamic>.from(plan as Map),
        ),
      );
      if (mounted) {
        setState(() {
          _plans = plans;
          _plan = plans.isEmpty ? null : plans.first['code'] as String?;
          _loadingPlans = false;
        });
      }
    } on DioException {
      if (mounted) {
        setState(() {
          _loadingPlans = false;
          _plansError = 'Could not load subscription plans. Check your connection and try again.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingPlans = false;
          _plansError = 'The subscription response could not be read. Please try again.';
        });
      }
    }
  }

  void _continue() {
    final selected = _selectedPlan;
    if (selected == null) return;
    context.go(AppRoutes.paymentMethod, extra: {'selected_plan': selected});
  }

  String _price(Map<String, dynamic> plan) {
    final amount = plan['amount'];
    final currency = (plan['currency'] ?? 'KES').toString();
    if (amount == null) return '$currency —';
    final parsed = amount is num ? amount : num.tryParse(amount.toString());
    if (parsed == null) return '$currency $amount';
    final formatted = parsed == parsed.roundToDouble()
        ? parsed.toStringAsFixed(0)
        : parsed.toStringAsFixed(2);
    return '$currency $formatted';
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedPlan;
    return Scaffold(
      backgroundColor: AppColors.deepGreen,
      body: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
            child: Image.asset(
              'assets/images/home_farm_background.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFB9D9A6), Color(0xFF39794B), Color(0xFF17452F)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
          ),
          ColoredBox(color: const Color(0xFF0B3B22).withValues(alpha: 0.22)),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 700;
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(wide ? 32 : 16, 12, wide ? 32 : 16, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1040),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(30),
                        child: BackdropFilter(
                          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: Container(
                            padding: EdgeInsets.all(wide ? 30 : 20),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.84),
                              borderRadius: BorderRadius.circular(30),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF082D1B).withValues(alpha: 0.20),
                                  blurRadius: 30,
                                  offset: const Offset(0, 14),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const _BrandHeader(),
                                const SizedBox(height: 24),
                                const _OnboardingProgress(),
                                const SizedBox(height: 28),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.workspace_premium_rounded, color: AppColors.primaryGreen, size: 34),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Subscription Plan', style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                            color: AppColors.deepGreen, fontWeight: FontWeight.w800,
                                          )),
                                          const SizedBox(height: 4),
                                          Text('Choose a plan that fits your farming needs. You can review the details before payment.',
                                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: AppColors.text)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 22),
                                if (_loadingPlans)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 48),
                                    child: Center(child: CircularProgressIndicator(color: AppColors.primaryGreen)),
                                  )
                                else if (_plansError != null)
                                  _MessagePanel(
                                    icon: Icons.cloud_off_outlined,
                                    message: _plansError!,
                                    action: OutlinedButton.icon(
                                      onPressed: _loadPlans,
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('Retry'),
                                    ),
                                  )
                                else if (_plans.isEmpty)
                                  const _MessagePanel(
                                    icon: Icons.inventory_2_outlined,
                                    message: 'No subscription plans are available at the moment. Please try again later.',
                                  )
                                else
                                  LayoutBuilder(
                                    builder: (context, cardConstraints) {
                                      if (cardConstraints.maxWidth >= 760) {
                                        return GridView.builder(
                                          shrinkWrap: true,
                                          physics: const NeverScrollableScrollPhysics(),
                                          itemCount: _plans.length,
                                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: _plans.length >= 3 ? 3 : _plans.length,
                                            crossAxisSpacing: 14,
                                            mainAxisSpacing: 14,
                                            mainAxisExtent: 286,
                                          ),
                                          itemBuilder: (context, index) => _PlanCard(
                                            plan: _plans[index],
                                            selected: _plans[index]['code'] == _plan,
                                            price: _price(_plans[index]),
                                            onTap: () => setState(() => _plan = _plans[index]['code'] as String?),
                                          ),
                                        );
                                      }
                                      return Column(
                                        children: [
                                          for (var index = 0; index < _plans.length; index++) ...[
                                            _PlanCard(
                                              plan: _plans[index],
                                              selected: _plans[index]['code'] == _plan,
                                              price: _price(_plans[index]),
                                              onTap: () => setState(() => _plan = _plans[index]['code'] as String?),
                                            ),
                                            if (index != _plans.length - 1) const SizedBox(height: 12),
                                          ],
                                        ],
                                      );
                                    },
                                  ),
                                const SizedBox(height: 18),
                                const _SecurityNote(),
                                const SizedBox(height: 22),
                                SizedBox(
                                  height: 58,
                                  child: FilledButton.icon(
                                    onPressed: _loadingPlans || selected == null ? null : _continue,
                                    icon: const Icon(Icons.credit_card_rounded),
                                    label: const Text('Continue with Selected Plan'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF078A35),
                                      foregroundColor: Colors.white,
                                      disabledBackgroundColor: AppColors.outline,
                                      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                      shape: const StadiumBorder(),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () => context.go(AppRoutes.home),
                                  icon: const Icon(Icons.fast_forward_rounded),
                                  label: const Text('Skip for Now'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.deepGreen,
                                    side: const BorderSide(color: AppColors.primaryGreen, width: 1.5),
                                    minimumSize: const Size.fromHeight(52),
                                    shape: const StadiumBorder(),
                                    textStyle: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const FarmAppMark(size: 54),
      const SizedBox(width: 12),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Agricore', style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            color: const Color(0xFF075526), fontWeight: FontWeight.w900, letterSpacing: -1,
          )),
          const Text('Grow • Farm • Prosper', style: TextStyle(
            color: AppColors.deepGreen, fontWeight: FontWeight.w600, letterSpacing: 0.2,
          )),
        ],
      ),
    ],
  );
}

class _OnboardingProgress extends StatelessWidget {
  const _OnboardingProgress();

  static const _steps = ['Production', 'Produce', 'Register', 'Verify', 'Subscribe', 'Complete'];

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var index = 0; index < _steps.length; index++) ...[
        Expanded(
          child: Column(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: index < 4 ? const Color(0xFF0B9B45) : index == 4 ? AppColors.primaryGreen : const Color(0xFFE0E5E1),
                  border: Border.all(color: Colors.white, width: 2),
                ),
                alignment: Alignment.center,
                child: index < 4
                    ? const Icon(Icons.check, color: Colors.white, size: 20)
                    : Text('${index + 1}', style: TextStyle(
                        color: index == 4 ? Colors.white : AppColors.mutedText,
                        fontWeight: FontWeight.w800,
                      )),
              ),
              const SizedBox(height: 6),
              Text(_steps[index], textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: index == 4 ? AppColors.deepGreen : AppColors.text,
                  fontSize: 10.5,
                  fontWeight: index == 4 ? FontWeight.w800 : FontWeight.w600,
                )),
            ],
          ),
        ),
        if (index != _steps.length - 1)
          Container(width: 8, height: 2, color: index < 4 ? const Color(0xFF0B9B45) : AppColors.outline),
      ],
    ],
  );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan, required this.selected, required this.price, required this.onTap});

  final Map<String, dynamic> plan;
  final bool selected;
  final String price;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = (plan['name'] ?? 'Farm plan').toString();
    final description = (plan['description'] ?? 'Subscription access for your farm').toString();
    final pigLimit = plan['pig_limit'];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE7F8E8) : Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? const Color(0xFF0B9B45) : const Color(0xFFD5E1D8),
              width: selected ? 2.2 : 1,
            ),
            boxShadow: selected
                ? [BoxShadow(color: const Color(0xFF0B9B45).withValues(alpha: 0.12), blurRadius: 16, offset: const Offset(0, 6))]
                : const [],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: AppColors.deepGreen, fontWeight: FontWeight.w800,
                    ))),
                  if (selected)
                    const Icon(Icons.check_circle_rounded, color: Color(0xFF0B9B45), size: 25)
                  else
                    const Icon(Icons.radio_button_unchecked, color: AppColors.outline, size: 24),
                ],
              ),
              const SizedBox(height: 8),
              Text(price, style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: const Color(0xFF087A32), fontWeight: FontWeight.w900,
              )),
              const SizedBox(height: 8),
              Expanded(child: Text(description, maxLines: 4, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.text, height: 1.35))),
              if (pigLimit != null) ...[
                const SizedBox(height: 8),
                Row(children: [
                  const Icon(Icons.pets_outlined, color: AppColors.primaryGreen, size: 18),
                  const SizedBox(width: 7),
                  Text('Up to $pigLimit pigs', style: const TextStyle(color: AppColors.deepGreen, fontWeight: FontWeight.w600)),
                ]),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: onTap,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.deepGreen,
                    side: BorderSide(color: selected ? const Color(0xFF0B9B45) : AppColors.primaryGreen, width: selected ? 2 : 1.2),
                    shape: const StadiumBorder(),
                    minimumSize: const Size.fromHeight(42),
                  ),
                  child: Text(selected ? 'Selected' : 'Select Plan', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SecurityNote extends StatelessWidget {
  const _SecurityNote();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: const Color(0xFFEAF4E7).withValues(alpha: 0.95),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white.withValues(alpha: 0.8)),
    ),
    child: const Row(
      children: [
        Icon(Icons.shield_lock_rounded, color: Color(0xFF16833D), size: 34),
        SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Secure & Flexible', style: TextStyle(color: AppColors.deepGreen, fontWeight: FontWeight.w800)),
            SizedBox(height: 3),
            Text('Your plan and payment details are handled securely.', style: TextStyle(color: AppColors.text, fontSize: 12.5)),
          ],
        )),
      ],
    ),
  );
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(18)),
    child: Column(
      children: [
        Icon(icon, color: AppColors.primaryGreen, size: 34),
        const SizedBox(height: 10),
        Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.text)),
        if (action != null) ...[const SizedBox(height: 14), action!],
      ],
    ),
  );
}
