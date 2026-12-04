import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../shared/components/bottom_navigation.dart';

class FarmHubPage extends ConsumerWidget {
  const FarmHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final farmType =
        ref.watch(authProvider).valueOrNull?.selectedFarm?.farmingType ??
        'mixed';
    final hasCrops = farmType == 'crops' || farmType == 'mixed';
    final hasAnimals = farmType == 'livestock' || farmType == 'mixed';
    final title = switch (farmType) {
      'crops' => 'Crops',
      'livestock' => 'Animals',
      _ => 'Farm',
    };

    final modules =
        <
          ({
            IconData icon,
            String title,
            String subtitle,
            String route,
            Color color,
          })
        >[
          if (hasCrops) ...[
            (
              icon: Icons.agriculture_outlined,
              title: 'Crop cycles',
              subtitle: 'Planting, growing, and harvest records',
              route: AppRoutes.crops,
              color: const Color(0xFF4D9668),
            ),
            (
              icon: Icons.map_outlined,
              title: 'Fields and plots',
              subtitle: 'Farm areas and crop assignments',
              route: AppRoutes.cropPlots,
              color: const Color(0xFF4D9668),
            ),
            (
              icon: Icons.event_note_outlined,
              title: 'Field activities',
              subtitle: 'Planned and completed crop work',
              route: AppRoutes.cropActivities,
              color: const Color(0xFF4D9668),
            ),
          ],
          if (hasAnimals) ...[
            (
              icon: Icons.pets_outlined,
              title: 'Animal records',
              subtitle: 'Animals, health, and production records',
              route: AppRoutes.herd,
              color: const Color(0xFFC66D83),
            ),
            (
              icon: Icons.health_and_safety_outlined,
              title: 'Animal health',
              subtitle: 'Care, vaccinations, and treatments',
              route: AppRoutes.health,
              color: const Color(0xFFC66D83),
            ),
            (
              icon: Icons.grass_outlined,
              title: 'Feed and supplies',
              subtitle: 'Schedules, formulations, and stock',
              route: AppRoutes.feed,
              color: const Color(0xFFB58A35),
            ),
            (
              icon: Icons.favorite_outline,
              title: 'Breeding',
              subtitle: 'Breeding records and schedules',
              route: AppRoutes.breeding,
              color: const Color(0xFFB66B91),
            ),
          ],
          (
            icon: Icons.task_alt_outlined,
            title: 'Tasks',
            subtitle: 'Farm work and reminders',
            route: AppRoutes.tasks,
            color: const Color(0xFF5489B7),
          ),
          (
            icon: Icons.point_of_sale_outlined,
            title: 'Sales',
            subtitle: 'Sales, customers, and buyers',
            route: AppRoutes.salesAndExpenses,
            color: const Color(0xFF9A7B4C),
          ),
          (
            icon: Icons.account_balance_wallet_outlined,
            title: 'Finance',
            subtitle: 'Income and expenses',
            route: AppRoutes.finance,
            color: const Color(0xFF5489B7),
          ),
          (
            icon: Icons.inventory_2_outlined,
            title: 'Inventory',
            subtitle: 'Supplies and stock levels',
            route: AppRoutes.inventory,
            color: const Color(0xFFB58A35),
          ),
        ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Open menu',
          icon: const Icon(Icons.menu),
          onPressed: () => navigationScaffoldKey.currentState?.openDrawer(),
        ),
        title: Text(title),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2F8051), Color(0xFF174D35)],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: const Text(
                    'FARM MANAGEMENT',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 15),
                Text(
                  hasCrops && hasAnimals
                      ? 'Manage crops and animals'
                      : hasCrops
                      ? 'Manage your crops'
                      : 'Manage your animals',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Manage daily work and farm records with connected tools.',
                  style: TextStyle(color: Colors.white70, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Text(
            'Farm operations',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 230,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.98,
            ),
            itemCount: modules.length,
            itemBuilder: (context, index) {
              final module = modules[index];
              return Material(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => context.go(module.route),
                  child: Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: module.color.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: module.color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(
                            module.icon,
                            color: module.color,
                            size: 25,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          module.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          module.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                height: 1.3,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: module.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
