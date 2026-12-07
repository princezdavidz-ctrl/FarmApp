import '../../../../security/authorization/roles.dart';

class RegisterRequest {
  const RegisterRequest({
    required this.name,
    required this.email,
    required this.phone,
    required this.password,
    required this.role,
    this.farmName,
    this.farmLocation,
    this.inviteCode,
    this.accountType = 'individual',
    this.organizationName,
    this.organizationRegistrationNumber,
    this.organizationType,
    this.motherPigCount = 0,
    this.pigletGroups = const [],
    this.pregnantPigCount,
    this.farmingType = 'mixed',
    this.productionTypes = const [],
  });

  final String name;
  final String email;
  final String phone;
  final String password;
  final UserRole role;
  final String? farmName;
  final String? farmLocation;
  final String? inviteCode;
  final String accountType;
  final String? organizationName;
  final String? organizationRegistrationNumber;
  final String? organizationType;
  final int motherPigCount;
  final List<Map<String, dynamic>> pigletGroups;
  final int? pregnantPigCount;
  final String farmingType;
  final List<String> productionTypes;

  Map<String, dynamic> toJson() => {
    'name': name,
    'email': email,
    'phone': phone,
    'password': password,
    'password_confirmation': password,
    'role': role.value,
    if (farmName != null) 'farm_name': farmName,
    if (farmLocation != null) 'farm_location': farmLocation,
    if (inviteCode != null) 'invite_code': inviteCode,
    if (role == UserRole.farmOwner) ...{
      'account_type': accountType,
      if (organizationName != null) 'organization_name': organizationName,
      if (organizationRegistrationNumber != null)
        'organization_registration_number': organizationRegistrationNumber,
      if (organizationType != null) 'organization_type': organizationType,
      'mother_pig_count': motherPigCount,
      'piglet_groups': pigletGroups,
      if (pregnantPigCount != null) 'pregnant_pig_count': pregnantPigCount,
      'farming_type': farmingType,
      'production_types': productionTypes,
    },
  };
}
