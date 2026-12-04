import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../shared/components/bottom_navigation.dart';

class FarmHubPage extends StatelessWidget {
  const FarmHubPage({super.key});

  @override
  Widget build(BuildContext context) {
    final modules = <({IconData icon, String title, String subtitle, String route, Color color})>[
      (icon: Icons.pets_outlined, title: 'Animals & livestock', subtitle: 'Herd records, breeding and animal health', route: AppRoutes.herd, color: const Color(0xFFC66D83)),
      (icon: Icons.agriculture_outlined, title: 'Crops & fields', subtitle: 'Crop cycles, plots and field activities', route: AppRoutes.crops, color: const Color(0xFF4D9668)),
      (icon: Icons.grass_outlined, title: 'Feed & supplies', subtitle: 'Feed schedules, formulations and stock', route: AppRoutes.feed, color: const Color(0xFFB58A35)),
      (icon: Icons.favorite_outline, title: 'Breeding', subtitle: 'Breeding records and schedules', route: AppRoutes.breeding, color: const Color(0xFFB66B91)),
      (icon: Icons.task_alt_outlined, title: 'Farm tasks', subtitle: 'Daily work and assigned activities', route: AppRoutes.tasks, color: const Color(0xFF5489B7)),
      (icon: Icons.point_of_sale_outlined, title: 'Sales', subtitle: 'Sales, customers and buyers', route: AppRoutes.salesAndExpenses, color: const Color(0xFF9A7B4C)),
    ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Open menu',
          icon: const Icon(Icons.menu),
          onPressed: () => navigationScaffoldKey.currentState?.openDrawer(),
        ),
        title: const Text('Farm'),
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
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF174D35).withValues(alpha: 0.16),
                  blurRadius: 20,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -14,
                  bottom: -24,
                  child: Icon(Icons.agriculture, size: 118, color: Colors.white.withValues(alpha: 0.09)),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: const Text('FARM MANAGEMENT', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    ),
                    const SizedBox(height: 15),
                    Text('Everything on your farm,\nin one place.', style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800, height: 1.15)),
                    const SizedBox(height: 8),
                    Text('Manage livestock, fields, daily work and sales with connected farm tools.', style: TextStyle(color: Colors.white.withValues(alpha: 0.84), height: 1.4)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          Text('Farm operations', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text('Choose an area to view and manage its records.', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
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
                      border: Border.all(color: module.color.withValues(alpha: 0.16)),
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
                          child: Icon(module.icon, color: module.color, size: 25),
                        ),
                        const Spacer(),
                        Text(module.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 5),
                        Text(module.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.3)),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: Icon(Icons.arrow_forward_rounded, size: 18, color: module.color),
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
