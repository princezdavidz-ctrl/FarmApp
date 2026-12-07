import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../../app/routes/app_routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_dimensions.dart';
import '../../../../security/authorization/permissions.dart';
import '../../../../security/authorization/roles.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../notifications/data/notifications_api.dart';
import '../../../health/presentation/providers/health_providers.dart';
import '../../../../shared/components/bottom_navigation.dart';
import '../../../../shared/widgets/farm_app_mark.dart';
import '../../../settings/presentation/providers/farm_access_provider.dart';
import '../providers/farm_overview_provider.dart';

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  Timer? _notificationRefreshTimer;

  @override
  void initState() {
    super.initState();
    _notificationRefreshTimer = Timer.periodic(const Duration(seconds: 30), (
      _,
    ) {
      ref.invalidate(notificationsProvider);
    });
  }

  @override
  void dispose() {
    _notificationRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _clearNotifications(List<FarmNotification> notifications) async {
    final unread = notifications.where((notification) => !notification.isRead);
    if (unread.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No unread notifications.')));
      return;
    }

    try {
      for (final notification in unread) {
        await ref
            .read(notificationsProvider.notifier)
            .markAsRead(notification.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cleared ${unread.length} notifications.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not clear notifications: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(authProvider).valueOrNull;
    final role = session?.user.role;
    final access = ref.watch(farmAccessProvider);
    final permissions =
        access.valueOrNull?.permissionsFor(session?.user.id ?? '') ??
        (access.isLoading ? RolePermissions.all[role] ?? const {} : const {});
    bool allows(AppPermission permission) =>
        role == UserRole.farmOwner ||
        role == UserRole.superAdmin ||
        permissions.contains(permission);
    final canViewOverview =
        allows(AppPermission.manageHerd) ||
        allows(AppPermission.manageCrops) ||
        allows(AppPermission.manageFeed) ||
        allows(AppPermission.viewTasks) ||
        allows(AppPermission.viewSales);
    final farmId = session?.selectedFarm?.id;
    final overview = farmId == null || !canViewOverview
        ? const AsyncValue<Map<String, dynamic>>.data({})
        : ref.watch(farmOverviewProvider(farmId));
    final firstName = session?.user.name.split(' ').first ?? 'there';
    final farmName = session?.selectedFarm?.name ?? 'Farm App';
    final farmType = session?.selectedFarm?.farmingType ?? 'mixed';
    final hasCropOperations = farmType == 'crops' || farmType == 'mixed';
    final hasAnimalOperations = farmType == 'livestock' || farmType == 'mixed';
    final productionTypes = session?.selectedFarm?.productionTypes ?? const [];
    final hasPigOperations = productionTypes.any(
      (type) => type.toLowerCase() == 'animal:pigs',
    );
    final animalTypes = productionTypes
        .where((type) => type.startsWith('animal:'))
        .map((type) => type.substring('animal:'.length))
        .toList();
    final registeredHerdCount = session?.selectedFarm?.registeredHerdCount ?? 0;
    final liveHerdCount = overview.valueOrNull?['herd_count'] as num?;
    final herdCount = liveHerdCount == null
        ? registeredHerdCount
        : liveHerdCount.toInt() > registeredHerdCount
        ? liveHerdCount.toInt()
        : registeredHerdCount;
    final healthOverview = allows(AppPermission.manageHerd) && hasPigOperations
        ? ref.watch(healthOverviewProvider)
        : const AsyncValue<Map<String, dynamic>>.data({});
    final pregnantCount = session?.selectedFarm?.pregnantPigCount ?? 0;
    final vaccinatedCount = healthOverview.valueOrNull?['vaccinated'] ?? 0;
    final notifications =
        ref.watch(notificationsProvider).valueOrNull ??
        const <FarmNotification>[];
    FarmNotification? crmMessage;
    for (final notification in notifications) {
      if (notification.type == 'crm_message') {
        crmMessage = notification;
        break;
      }
    }
    final statCards = <Widget>[
      if (allows(AppPermission.manageHerd) && hasAnimalOperations)
        _StatCard(
          icon: Icons.pets_outlined,
          label: hasPigOperations ? 'Animals' : 'Animal types',
          value: hasPigOperations ? '$herdCount' : '${animalTypes.length}',
          color: AppColors.primaryGreen,
        ),
      if (allows(AppPermission.manageCrops) && hasCropOperations)
        _StatCard(
          icon: Icons.agriculture_outlined,
          label: 'Active crop cycles',
          value: overview.valueOrNull?['active_crop_cycles']?.toString() ?? '—',
          color: AppColors.leaf,
        ),
      if (allows(AppPermission.manageFeed) && hasAnimalOperations)
        _StatCard(
          icon: Icons.grass_outlined,
          label: l10n.feedStock,
          value: overview.valueOrNull?['feed_stock']?.toString() ?? '—',
          color: AppColors.warning,
        ),
      if (allows(AppPermission.viewTasks))
        _StatCard(
          icon: Icons.checklist_outlined,
          label: l10n.tasksDue,
          value: overview.valueOrNull?['tasks_due']?.toString() ?? '—',
          color: AppColors.danger,
        ),
      if (allows(AppPermission.viewSales))
        _StatCard(
          icon: Icons.point_of_sale_outlined,
          label: l10n.salesThisWeek,
          value: overview.valueOrNull?['sales_this_week']?.toString() ?? '—',
          color: AppColors.deepGreen,
        ),
    ];

    final activityItems = notifications.take(3).toList();
    final overviewData = overview.valueOrNull ?? const <String, dynamic>{};
    final overviewMetrics = <({String label, String value, IconData icon, Color color})>[
      if (hasAnimalOperations && allows(AppPermission.manageHerd))
        (label: 'Animals', value: '$herdCount', icon: Icons.pets_outlined, color: AppColors.primaryGreen),
      if (hasCropOperations && allows(AppPermission.manageCrops))
        (label: 'Crop cycles', value: overviewData['active_crop_cycles']?.toString() ?? '—', icon: Icons.grass_outlined, color: AppColors.leaf),
      if (hasAnimalOperations && allows(AppPermission.manageFeed))
        (label: 'Feed stock', value: overviewData['feed_stock']?.toString() ?? '—', icon: Icons.inventory_2_outlined, color: AppColors.warmGold),
      if (allows(AppPermission.viewTasks))
        (label: 'Tasks due', value: overviewData['tasks_due']?.toString() ?? '—', icon: Icons.assignment_outlined, color: AppColors.info),
      if (allows(AppPermission.viewSales))
        (label: 'Sales this week', value: overviewData['sales_this_week']?.toString() ?? '—', icon: Icons.point_of_sale_outlined, color: AppColors.violet),
    ];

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
            child: RefreshIndicator(
              color: AppColors.primaryGreen,
              onRefresh: () async {
                if (farmId == null) return;
                ref.invalidate(farmOverviewProvider(farmId));
                ref.invalidate(notificationsProvider);
                await ref.read(farmOverviewProvider(farmId).future);
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  Row(
                    children: [
                      const FarmAppMark(size: 42),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Agricore', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: AppColors.deepGreen, fontWeight: FontWeight.w900, letterSpacing: -0.4)),
                            const Text('Grow • Farm • Prosper', style: TextStyle(color: AppColors.deepGreen, fontSize: 11, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      _HeaderIconButton(
                        icon: Icons.notifications_none_rounded,
                        badge: notifications.where((item) => !item.isRead).length,
                        onTap: () => context.go(AppRoutes.notifications),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(30),
                        onTap: () => context.go(AppRoutes.profile),
                        child: CircleAvatar(
                          radius: 21,
                          backgroundColor: Colors.white,
                          child: Text(
                            session?.user.name.isNotEmpty == true ? session!.user.name.trim().substring(0, 1).toUpperCase() : '?',
                            style: const TextStyle(color: AppColors.deepGreen, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.openMenu,
                        onPressed: () => navigationScaffoldKey.currentState?.openDrawer(),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.deepGreen),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _DashboardWelcomeCard(
                    firstName: firstName,
                    farmName: farmName,
                    message: crmMessage?.body ?? l10n.farmRunningSmoothly,
                    onFarmTap: () => context.go(AppRoutes.farmSelection),
                  ),
                  const SizedBox(height: 16),
                  if (overview.isLoading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: LinearProgressIndicator(minHeight: 2),
                    ),
                  if (overview.hasError)
                    _DashboardGlassPanel(
                      child: Row(
                        children: [
                          const Icon(Icons.cloud_off_outlined, color: AppColors.danger),
                          const SizedBox(width: 10),
                          Expanded(child: Text(l10n.overviewLoadFailed)),
                          TextButton(
                            onPressed: farmId == null ? null : () => ref.invalidate(farmOverviewProvider(farmId)),
                            child: Text(l10n.retry),
                          ),
                        ],
                      ),
                    ),
                  if (overviewMetrics.isNotEmpty) ...[
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: overviewMetrics.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 1.55,
                      ),
                      itemBuilder: (context, index) {
                        final metric = overviewMetrics[index];
                        return _DashboardMetricCard(
                          icon: metric.icon,
                          label: metric.label,
                          value: metric.value,
                          color: metric.color,
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                  ],
                  _DashboardSectionHeader(
                    title: 'Quick Access',
                    action: 'View all',
                    onAction: () => navigationScaffoldKey.currentState?.openDrawer(),
                  ),
                  const SizedBox(height: 10),
                  _DashboardGlassPanel(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      alignment: WrapAlignment.spaceAround,
                      runSpacing: 14,
                      spacing: 8,
                      children: [
                        if (allows(AppPermission.manageHerd) && hasAnimalOperations)
                          _DashboardQuickAction(icon: Icons.pets_rounded, label: 'Animals', color: AppColors.primaryGreen, onTap: () => context.go(AppRoutes.herd)),
                        if (allows(AppPermission.manageCrops) && hasCropOperations)
                          _DashboardQuickAction(icon: Icons.grass_rounded, label: 'Crops', color: AppColors.leaf, onTap: () => context.go(AppRoutes.crops)),
                        if (allows(AppPermission.manageHerd) && hasAnimalOperations)
                          _DashboardQuickAction(icon: Icons.favorite_outline_rounded, label: 'Health', color: AppColors.danger, onTap: () => context.go(AppRoutes.health)),
                        if (allows(AppPermission.manageSales))
                          _DashboardQuickAction(icon: Icons.storefront_rounded, label: 'Market', color: AppColors.violet, onTap: () => context.go(AppRoutes.salesAndExpenses)),
                        if (allows(AppPermission.viewReports))
                          _DashboardQuickAction(icon: Icons.bar_chart_rounded, label: 'Reports', color: AppColors.info, onTap: () => context.go(AppRoutes.reports)),
                        _DashboardQuickAction(icon: Icons.smart_toy_outlined, label: 'AI Assistant', color: AppColors.deepGreen, onTap: () => context.go(AppRoutes.ai)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _DashboardSectionHeader(
                          title: 'Recent Activity',
                          action: 'View all',
                          onAction: () => context.go(AppRoutes.notifications),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _DashboardGlassPanel(
                    child: activityItems.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                Icon(Icons.notifications_none_rounded, color: AppColors.deepGreen),
                                SizedBox(width: 10),
                                Expanded(child: Text('Your latest farm updates will appear here.', style: TextStyle(color: AppColors.deepGreen))),
                              ],
                            ),
                          )
                        : Column(
                            children: [
                              for (var index = 0; index < activityItems.length; index++) ...[
                                _DashboardActivityRow(
                                  notification: activityItems[index],
                                  onTap: () => context.go(AppRoutes.notifications),
                                ),
                                if (index != activityItems.length - 1)
                                  Divider(height: 18, color: AppColors.deepGreen.withValues(alpha: 0.10)),
                              ],
                            ],
                          ),
                  ),
                  const SizedBox(height: 18),
                  _DashboardSectionHeader(title: 'Farm Overview'),
                  const SizedBox(height: 10),
                  _DashboardGlassPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(color: AppColors.primaryGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                              child: const Icon(Icons.agriculture_rounded, color: AppColors.deepGreen),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(farmName, style: const TextStyle(color: AppColors.deepGreen, fontWeight: FontWeight.w800, fontSize: 16)),
                                  Text(farmType == 'crops' ? 'Crop production' : farmType == 'livestock' ? 'Livestock production' : 'Mixed farming', style: TextStyle(color: AppColors.deepGreen.withValues(alpha: 0.72), fontSize: 12)),
                                ],
                              ),
                            ),
                            IconButton(onPressed: () => context.go(AppRoutes.farm), icon: const Icon(Icons.arrow_forward_rounded, color: AppColors.deepGreen)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (hasAnimalOperations)
                              _OverviewPill(label: 'Animals', value: '$herdCount'),
                            if (hasCropOperations)
                              _OverviewPill(label: 'Active cycles', value: overviewData['active_crop_cycles']?.toString() ?? '—'),
                            if (allows(AppPermission.viewTasks))
                              _OverviewPill(label: 'Tasks due', value: overviewData['tasks_due']?.toString() ?? '—'),
                          ],
                        ),
                        if (hasCropOperations && allows(AppPermission.manageCrops)) ...[
                          const SizedBox(height: 12),
                          _CropOverviewCard(
                            activeCycles: overviewData['active_crop_cycles'] as num?,
                            totalAcres: overviewData['crop_area_acres'] as num?,
                            upcomingHarvests: overviewData['upcoming_harvest_count'] as num?,
                            onTap: () => context.go(AppRoutes.crops),
                          ),
                        ],
                        if (allows(AppPermission.manageHerd) && hasPigOperations) ...[
                          const SizedBox(height: 12),
                          _HerdStatusCard(pregnant: pregnantCount, vaccinated: vaccinatedCount),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _DashboardAiBanner(onTap: () => context.go(AppRoutes.ai)),
                  const SizedBox(height: 12),
                  _DashboardGlassPanel(
                    child: Row(
                      children: [
                        const Icon(Icons.workspace_premium_rounded, color: AppColors.warmGold, size: 30),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Subscription', style: TextStyle(color: AppColors.deepGreen, fontWeight: FontWeight.w800, fontSize: 16)),
                              SizedBox(height: 3),
                              Text('Manage your Agricore plan', style: TextStyle(color: AppColors.deepGreen, fontSize: 12)),
                            ],
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: () => context.go(AppRoutes.billing),
                          child: const Text('Manage'),
                        ),
                      ],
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


class _DashboardGlassPanel extends StatelessWidget {
  const _DashboardGlassPanel({required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: const Color(0xEAF7FFF0),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withValues(alpha: 0.82), width: 1.2),
          boxShadow: const [BoxShadow(color: Color(0x2200180D), blurRadius: 18, offset: Offset(0, 7))],
        ),
        child: child,
      ),
    ),
  );
}

class _DashboardWelcomeCard extends StatelessWidget {
  const _DashboardWelcomeCard({required this.firstName, required this.farmName, required this.message, required this.onFarmTap});
  final String firstName, farmName, message;
  final VoidCallback onFarmTap;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1BAA42), Color(0xFF075526)]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('WELCOME BACK', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
          const SizedBox(height: 4),
          Text('$firstName 👋', style: const TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(message, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.35)),
          const SizedBox(height: 14),
          InkWell(
            onTap: onFarmTap,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.92), borderRadius: BorderRadius.circular(16)),
              child: Row(
                children: [
                  const Icon(Icons.home_work_outlined, color: AppColors.deepGreen),
                  const SizedBox(width: 9),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('MY FARM', style: TextStyle(color: AppColors.deepGreen, fontSize: 10, fontWeight: FontWeight.w800)),
                    Text(farmName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.deepGreen, fontSize: 13, fontWeight: FontWeight.w700)),
                  ])),
                  const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.deepGreen),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({required this.icon, required this.onTap, this.badge = 0});
  final IconData icon;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      IconButton(onPressed: onTap, icon: Icon(icon, color: AppColors.deepGreen, size: 27)),
      if (badge > 0)
        Positioned(right: 5, top: 4, child: Container(
          padding: const EdgeInsets.all(4),
          decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
          constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
          child: Text(badge > 9 ? '9+' : '$badge', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
        )),
    ],
  );
}

class _DashboardMetricCard extends StatelessWidget {
  const _DashboardMetricCard({required this.icon, required this.label, required this.value, required this.color});
  final IconData icon;
  final String label, value;
  final Color color;

  @override
  Widget build(BuildContext context) => _DashboardGlassPanel(
    padding: const EdgeInsets.all(13),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Container(padding: const EdgeInsets.all(9), decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle), child: Icon(icon, color: color, size: 21)),
      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF102A1B), fontSize: 25, fontWeight: FontWeight.w900)),
      Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF31513B), fontSize: 11, fontWeight: FontWeight.w700)),
    ]),
  );
}

class _DashboardSectionHeader extends StatelessWidget {
  const _DashboardSectionHeader({required this.title, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(children: [
    Expanded(child: Text(title, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900, shadows: [Shadow(color: Color(0x55000000), blurRadius: 5)]))),
    if (action != null && onAction != null)
      TextButton(onPressed: onAction, style: TextButton.styleFrom(foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 4)), child: Text(action!)),
  ]);
}

class _DashboardQuickAction extends StatelessWidget {
  const _DashboardQuickAction({required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 88,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(17),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 58, height: 58, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(17), boxShadow: const [BoxShadow(color: Color(0x1800180D), blurRadius: 9, offset: Offset(0, 4))]), child: Icon(icon, color: color, size: 29)),
        const SizedBox(height: 7),
        Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.deepGreen, fontSize: 11, fontWeight: FontWeight.w800)),
      ]),
    ),
  );
}

class _DashboardActivityRow extends StatelessWidget {
  const _DashboardActivityRow({required this.notification, required this.onTap});
  final FarmNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = switch (notification.severity) {
      'warning' => AppColors.warning,
      'danger' => AppColors.danger,
      'success' => AppColors.success,
      _ => AppColors.info,
    };
    return InkWell(
      onTap: onTap,
      child: Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle), child: Icon(Icons.notifications_active_outlined, color: color)),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(notification.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.deepGreen, fontSize: 13, fontWeight: FontWeight.w800)),
          Text(notification.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF46604C), fontSize: 11)),
        ])),
        if (!notification.isRead) Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.primaryGreen, shape: BoxShape.circle)),
      ]),
    );
  }
}

class _OverviewPill extends StatelessWidget {
  const _OverviewPill({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
    decoration: BoxDecoration(color: AppColors.primaryGreen.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
    child: Text('$label  $value', style: const TextStyle(color: AppColors.deepGreen, fontSize: 11, fontWeight: FontWeight.w800)),
  );
}

class _DashboardAiBanner extends StatelessWidget {
  const _DashboardAiBanner({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(22),
    child: Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Color(0xFF087A32), Color(0xFF075526)]),
        boxShadow: const [BoxShadow(color: Color(0x3300180D), blurRadius: 16, offset: Offset(0, 7))],
      ),
      child: Row(children: [
        const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 34),
        const SizedBox(width: 12),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Agricore AI', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
          SizedBox(height: 3),
          Text('Smart insights and farming guidance, whenever you need it.', style: TextStyle(color: Colors.white, fontSize: 11, height: 1.3)),
        ])),
        const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 24),
      ]),
    ),
  );
}

class _CropOverviewCard extends StatelessWidget {
  const _CropOverviewCard({
    required this.activeCycles,
    required this.totalAcres,
    required this.upcomingHarvests,
    required this.onTap,
  });

  final num? activeCycles;
  final num? totalAcres;
  final num? upcomingHarvests;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppDimensions.spacingLarge),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.leaf.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.agriculture_outlined,
                      color: AppColors.leaf,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Crop farming',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Fields, growing cycles and harvests',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_ios, size: 16),
                ],
              ),
              const SizedBox(height: AppDimensions.spacingMedium),
              Row(
                children: [
                  Expanded(
                    child: _CropMetric(
                      label: 'Active cycles',
                      value: activeCycles?.toString() ?? '—',
                    ),
                  ),
                  Expanded(
                    child: _CropMetric(
                      label: 'Acres in production',
                      value: totalAcres?.toString() ?? '—',
                    ),
                  ),
                  Expanded(
                    child: _CropMetric(
                      label: 'Harvests in 30 days',
                      value: upcomingHarvests?.toString() ?? '—',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CropMetric extends StatelessWidget {
  const _CropMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.labelSmall?.copyWith(color: AppColors.mutedText),
        ),
      ],
    ),
  );
}

class _RegisteredHerdBanner extends StatelessWidget {
  const _RegisteredHerdBanner({
    required this.motherPigs,
    required this.piglets,
    required this.pregnantPigs,
  });

  final int motherPigs;
  final int piglets;
  final int pregnantPigs;

  @override
  Widget build(BuildContext context) {
    final details = <String>[
      if (motherPigs > 0) '$motherPigs mother pigs',
      if (piglets > 0) '$piglets piglets',
      if (pregnantPigs > 0) '$pregnantPigs pregnant',
    ];
    return Container(
      padding: const EdgeInsets.all(AppDimensions.spacingMedium),
      decoration: BoxDecoration(
        color: AppColors.secondaryContainer,
        borderRadius: BorderRadius.circular(AppDimensions.radius),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: const BoxDecoration(
              color: AppColors.pigPink,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.pets, color: AppColors.inverseText),
          ),
          const SizedBox(width: AppDimensions.spacingMedium),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your registered herd',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  details.join(' • '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [color.withValues(alpha: 0.065), AppColors.surface],
          ),
          border: Border.all(color: color.withValues(alpha: 0.10)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 21),
                ),
                const Spacer(),
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
            ),
          ],
        ),
      ),
    );
  }
}

class _HerdStatusCard extends StatelessWidget {
  const _HerdStatusCard({required this.pregnant, required this.vaccinated});

  final int pregnant;
  final int vaccinated;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      _HerdStatusMetric(
        label: AppLocalizations.of(context).pregnant,
        value: '$pregnant',
        color: AppColors.pigPink,
      ),
      _HerdStatusMetric(
        label: AppLocalizations.of(context).vaccinated,
        value: '$vaccinated',
        color: AppColors.info,
      ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppDimensions.spacingLarge),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pregnancy & vaccination',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppDimensions.spacingMedium),
            Row(
              children: metrics
                  .map(
                    (metric) => Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: metric.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              metric.label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              metric.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _HerdStatusMetric {
  const _HerdStatusMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppDimensions.radius),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          vertical: AppDimensions.spacingSmall,
        ),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.12)),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.045),
              blurRadius: 18,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 9),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title})
    : actionLabel = null,
      onAction = null;

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(title, style: Theme.of(context).textTheme.titleLarge),
      if (actionLabel != null && onAction != null) ...[
        const Spacer(),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(actionLabel!),
        ),
      ],
    ],
  );
}

class _NotificationBanner extends StatelessWidget {
  const _NotificationBanner({
    required this.notification,
    required this.onOpen,
    required this.onClear,
  });

  final FarmNotification notification;
  final VoidCallback onOpen;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final color = switch (notification.severity) {
      'warning' => AppColors.warning,
      'danger' => AppColors.danger,
      'success' => AppColors.success,
      _ => AppColors.info,
    };
    return Card(
      color: color.withValues(alpha: 0.12),
      child: ListTile(
        leading: Icon(Icons.notifications_active_outlined, color: color),
        title: Text(notification.title),
        subtitle: Text(
          notification.body,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: IconButton(
          tooltip: 'Mark all as read',
          onPressed: onClear,
          icon: const Icon(Icons.done_all),
        ),
        onTap: onOpen,
      ),
    );
  }
}
