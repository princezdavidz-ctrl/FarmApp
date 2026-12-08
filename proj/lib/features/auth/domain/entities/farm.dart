class Farm {
  const Farm({
    required this.id,
    required this.name,
    this.location,
    this.latitude,
    this.longitude,
    this.inviteCode,
    this.motherPigCount = 0,
    this.registeredPigletCount = 0,
    this.pregnantPigCount = 0,
    this.subscriptionPlan,
    this.subscriptionStartedAt,
    this.subscriptionExpiresAt,
    this.subscriptionGraceEndsAt,
    this.farmingType = 'mixed',
    this.productionTypes = const [],
    this.verificationStatus = 'pending',
    this.accountStatus = 'active',
    this.accountStatusReason,
  });

  final String id;
  final String name;
  final String? location;
  final double? latitude;
  final double? longitude;
  final String? inviteCode;
  final int motherPigCount;
  final int registeredPigletCount;
  final int pregnantPigCount;
  final String? subscriptionPlan;
  final DateTime? subscriptionStartedAt;
  final DateTime? subscriptionExpiresAt;
  final DateTime? subscriptionGraceEndsAt;
  final String farmingType;
  final List<String> productionTypes;
  final String verificationStatus;
  final String accountStatus;
  final String? accountStatusReason;

  int get registeredHerdCount => motherPigCount + registeredPigletCount;
}
