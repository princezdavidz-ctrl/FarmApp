import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/onboarding_storage.dart';

final onboardingStorageProvider = Provider<OnboardingStorage>(
  (ref) => OnboardingStorage(),
);

final onboardingCompletedProvider = FutureProvider<bool>(
  (ref) => ref.watch(onboardingStorageProvider).completed,
);

enum FarmAccessType { individual, join }

class OnboardingState {
  const OnboardingState({
    this.notifications = false,
    this.location = false,
    this.biometric = false,
    this.language = 'English',
    this.languageCode = 'en',
    this.country,
    this.farmAccessType = FarmAccessType.individual,
    this.farmActivities = const {},
    this.cropProductionTypes = const {},
    this.animalProductionTypes = const {},
    this.cropTypes = const {},
    this.animalTypes = const {},
  });

  final bool notifications;
  final bool location;
  final bool biometric;
  final String language;
  final String languageCode;
  final String? country;
  final FarmAccessType farmAccessType;
  final Set<String> farmActivities;
  final Set<String> cropProductionTypes;
  final Set<String> animalProductionTypes;
  final Set<String> cropTypes;
  final Set<String> animalTypes;

  OnboardingState copyWith({
    bool? notifications,
    bool? location,
    bool? biometric,
    String? language,
    String? languageCode,
    String? country,
    FarmAccessType? farmAccessType,
    Set<String>? farmActivities,
    Set<String>? cropProductionTypes,
    Set<String>? animalProductionTypes,
    Set<String>? cropTypes,
    Set<String>? animalTypes,
  }) => OnboardingState(
    notifications: notifications ?? this.notifications,
    location: location ?? this.location,
    biometric: biometric ?? this.biometric,
    language: language ?? this.language,
    languageCode: languageCode ?? this.languageCode,
    country: country ?? this.country,
    farmAccessType: farmAccessType ?? this.farmAccessType,
    farmActivities: farmActivities ?? this.farmActivities,
    cropProductionTypes: cropProductionTypes ?? this.cropProductionTypes,
    animalProductionTypes: animalProductionTypes ?? this.animalProductionTypes,
    cropTypes: cropTypes ?? this.cropTypes,
    animalTypes: animalTypes ?? this.animalTypes,
  );
}

final onboardingProvider =
    NotifierProvider<OnboardingNotifier, OnboardingState>(
      OnboardingNotifier.new,
    );

class OnboardingNotifier extends Notifier<OnboardingState> {
  @override
  OnboardingState build() => const OnboardingState();

  void setPermissions({required bool notifications, required bool location}) =>
      state = state.copyWith(notifications: notifications, location: location);
  void setBiometric(bool enabled) => state = state.copyWith(biometric: enabled);
  void setLanguage({required String name, required String code}) =>
      state = state.copyWith(language: name, languageCode: code);
  void setCountry(String country) => state = state.copyWith(country: country);
  void setFarmAccessType(FarmAccessType value) =>
      state = state.copyWith(farmAccessType: value);
  void setFarmActivities(Set<String> values) =>
      state = state.copyWith(farmActivities: Set.unmodifiable(values));
  void setCropProductionTypes(Set<String> values) =>
      state = state.copyWith(cropProductionTypes: Set.unmodifiable(values));
  void setAnimalProductionTypes(Set<String> values) =>
      state = state.copyWith(animalProductionTypes: Set.unmodifiable(values));
  void setCropTypes(Set<String> values) =>
      state = state.copyWith(cropTypes: Set.unmodifiable(values));
  void setAnimalTypes(Set<String> values) =>
      state = state.copyWith(animalTypes: Set.unmodifiable(values));
}
