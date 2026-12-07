import '../../../../security/authorization/roles.dart';
import '../entities/login_challenge.dart';
import '../repositories/auth_repository.dart';

class Register {
  const Register(this.repository);
  final AuthRepository repository;

  Future<LoginChallenge> call({
    required String name,
    required String email,
    required String phone,
    required String password,
    required UserRole role,
    String? farmName,
    String? farmLocation,
    String? inviteCode,
    String accountType = 'individual',
    String? organizationName,
    String? organizationRegistrationNumber,
    String? organizationType,
    int motherPigCount = 0,
    List<Map<String, dynamic>> pigletGroups = const [],
    int? pregnantPigCount,
    String farmingType = 'mixed',
    List<String> productionTypes = const [],
  }) => repository.register(
    name: name,
    email: email,
    phone: phone,
    password: password,
    role: role,
    farmName: farmName,
    farmLocation: farmLocation,
    inviteCode: inviteCode,
    accountType: accountType,
    organizationName: organizationName,
    organizationRegistrationNumber: organizationRegistrationNumber,
    organizationType: organizationType,
    motherPigCount: motherPigCount,
    pigletGroups: pigletGroups,
    pregnantPigCount: pregnantPigCount,
    farmingType: farmingType,
    productionTypes: productionTypes,
  );
}
