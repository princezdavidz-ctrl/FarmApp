import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/components/bottom_navigation.dart';
import '../../../../shared/widgets/farm_app_mark.dart';

class FarmHubPage extends ConsumerWidget {
  const FarmHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authProvider).valueOrNull;
    final farm = session?.selectedFarm;
    final farmType = farm?.farmingType ?? 'mixed';
    final hasCrops = farmType == 'crops' || farmType == 'mixed';
    final hasAnimals = farmType == 'livestock' || farmType == 'mixed';
    final title = switch (farmType) {
      'crops' => 'Crop management',
      'livestock' => 'Animal management',
      _ => 'Farm management',
    };

    final modules = <({
      IconData icon,
      String title,
      String subtitle,
      String route,
      Color color,
      String group,
    })>[
      if (hasCrops) ...[
        (icon: Icons.agriculture_outlined, title: 'Crop cycles', subtitle: 'Planting, growing and harvest records', route: AppRoutes.crops, color: AppColors.leaf, group: 'Crop production'),
        (icon: Icons.map_outlined, title: 'Fields and plots', subtitle: 'Farm areas and crop assignments', route: AppRoutes.cropPlots, color: AppColors.leaf, group: 'Crop production'),
        (icon: Icons.event_note_outlined, title: 'Field activities', subtitle: 'Planned and completed crop work', route: AppRoutes.cropActivities, color: AppColors.leaf, group: 'Crop production'),
      ],
      if (hasAnimals) ...[
        (icon: Icons.pets_outlined, title: 'Animal records', subtitle: 'Animals, health and production records', route: AppRoutes.herd, color: AppColors.primaryGreen, group: 'Livestock'),
        (icon: Icons.health_and_safety_outlined, title: 'Animal health', subtitle: 'Care, vaccinations and treatments', route: AppRoutes.health, color: AppColors.danger, group: 'Livestock'),
        (icon: Icons.grass_outlined, title: 'Feed and supplies', subtitle: 'Schedules, formulations and stock', route: AppRoutes.feed, color: AppColors.warmGold, group: 'Livestock'),
        (icon: Icons.favorite_outline, title: 'Breeding', subtitle: 'Breeding records and schedules', route: AppRoutes.breeding, color: AppColors.violet, group: 'Livestock'),
      ],
      (icon: Icons.task_alt_outlined, title: 'Tasks', subtitle: 'Farm work and reminders', route: AppRoutes.tasks, color: AppColors.info, group: 'Business operations'),
      (icon: Icons.point_of_sale_outlined, title: 'Sales', subtitle: 'Sales, customers and buyers', route: AppRoutes.salesAndExpenses, color: AppColors.violet, group: 'Business operations'),
      (icon: Icons.account_balance_wallet_outlined, title: 'Finance', subtitle: 'Income and expenses', route: AppRoutes.finance, color: AppColors.info, group: 'Business operations'),
      (icon: Icons.inventory_2_outlined, title: 'Inventory', subtitle: 'Supplies and stock levels', route: AppRoutes.inventory, color: AppColors.warmGold, group: 'Business operations'),
    ];

    final groups = <String, List<({IconData icon, String title, String subtitle, String route, Color color, String group})>>{};
    for (final module in modules) {
      groups.putIfAbsent(module.group, () => []).add(module);
    }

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
              errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.deepGreen),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x3320442D), Color(0x553B673D), Color(0x9920442D)],
              ),
            ),
          ),
          SafeArea(
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      Row(
                        children: [
                          const FarmAppMark(size: 42),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Agricore', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: AppColors.deepGreen, fontWeight: FontWeight.w900)),
                                const Text('INTELLIGENT AGRICULTURE', style: TextStyle(color: AppColors.deepGreen, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Open menu',
                            onPressed: () => navigationScaffoldKey.currentState?.openDrawer(),
                            icon: const Icon(Icons.menu_rounded, color: AppColors.deepGreen),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _FarmGlassPanel(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              decoration: BoxDecoration(color: AppColors.primaryGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(30)),
                              child: const Text('FARM WORKSPACE', style: TextStyle(color: AppColors.deepGreen, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1)),
                            ),
                            const SizedBox(height: 14),
                            Text(title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: AppColors.deepGreen, fontWeight: FontWeight.w900, letterSpacing: -0.5)),
                            const SizedBox(height: 7),
                            Text(
                              farm?.name ?? 'Your farm',
                              style: TextStyle(color: AppColors.deepGreen.withValues(alpha: 0.82), fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              hasCrops && hasAnimals
                                  ? 'Coordinate crop production, livestock and daily farm operations in one place.'
                                  : hasCrops
                                      ? 'Plan field work, track crop cycles and keep production records organised.'
                                      : 'Manage animal records, health, feeding and everyday farm operations.',
                              style: TextStyle(color: AppColors.deepGreen.withValues(alpha: 0.78), height: 1.45),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      for (final entry in groups.entries) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 11),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(entry.key, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w900)),
                              ),
                              Text('${entry.value.length} tools', style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: entry.value.length,
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 230,
                            mainAxisSpacing: 11,
                            crossAxisSpacing: 11,
                            childAspectRatio: 1.08,
                          ),
                          itemBuilder: (context, index) {
                            final module = entry.value[index];
                            return _FarmModuleCard(
                              icon: module.icon,
                              title: module.title,
                              subtitle: module.subtitle,
                              color: module.color,
                              onTap: () => context.go(module.route),
                            );
                          },
                        ),
                        const SizedBox(height: 22),
                      ],
                      _FarmGlassPanel(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                        child: Row(
                          children: [
                            const Icon(Icons.tips_and_updates_outlined, color: AppColors.deepGreen),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Keep farm records up to date to get more useful insights from Agricore.',
                                style: TextStyle(color: AppColors.deepGreen.withValues(alpha: 0.82), fontSize: 12, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FarmGlassPanel extends StatelessWidget {
  const _FarmGlassPanel({required this.child, this.padding = const EdgeInsets.all(14)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.86),
              borderRadius: BorderRadius.circular(23),
              border: Border.all(color: Colors.white.withValues(alpha: 0.72)),
              boxShadow: [BoxShadow(color: AppColors.deepGreen.withValues(alpha: 0.10), blurRadius: 22, offset: const Offset(0, 9))],
            ),
            child: child,
          ),
        ),
      );
}

class _FarmModuleCard extends StatelessWidget {
  const _FarmModuleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white.withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.82)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: color, size: 23),
                ),
                const Spacer(),
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.deepGreen, fontWeight: FontWeight.w900, fontSize: 13)),
                const SizedBox(height: 5),
                Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.deepGreen.withValues(alpha: 0.72), fontSize: 10, height: 1.3)),
                const SizedBox(height: 7),
                Align(alignment: Alignment.centerRight, child: Icon(Icons.arrow_forward_rounded, size: 17, color: color)),
              ],
            ),
          ),
        ),
      );
}
