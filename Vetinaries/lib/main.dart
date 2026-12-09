import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:file_picker/file_picker.dart';

import 'api.dart';

const _offlineDemoEnabled =
    kDebugMode && bool.fromEnvironment('FARMAPP_ENABLE_OFFLINE_DEMO_LOGIN');
const _offlineDemoEmail = 'test@exampl.com';
const _offlineDemoPassword = 'Password@123';

void main() {
  runApp(const FarmAppVeterinarianApp());
}

enum AppPage {
  welcome,
  application,
  pending,
  login,
  otp,
  plans,
  payment,
  home,
  profile,
}

class AppController extends ChangeNotifier {
  AppController() : api = VetApi();

  static const _tokenKey = 'vet_access_token';
  static const _refreshTokenKey = 'vet_refresh_token';
  static const _applicationKey = 'vet_application_reference';
  static const _storage = FlutterSecureStorage();

  final VetApi api;
  AppPage page = AppPage.welcome;
  Map<String, dynamic> veterinarian = {};
  List<Map<String, dynamic>> plans = [];
  List<Map<String, dynamic>> veterinaryRequests = [];
  List<Map<String, dynamic>> appointments = [];
  List<Map<String, dynamic>> appointmentNotifications = [];
  bool _loadingAppointments = false;
  String? appointmentRefreshError;
  List<Map<String, dynamic>> veterinaryServices = [];
  List<Map<String, dynamic>> weeklyAvailability = List.generate(7, (index) => {
    'day_of_week': index + 1, 'enabled': false, 'start_time': '09:00', 'end_time': '17:00',
  });
  List<Map<String, dynamic>> availabilityExceptions = [];
  bool _loadingConfiguration = false;
  String? configurationError;
  Map<String, dynamic>? activeVeterinaryRequest;
  Timer? _requestTimer;
  bool _loadingRequests = false;
  bool _appIsResumed = true;
  String? requestRefreshError;
  DateTime? requestsUpdatedAt;

  bool get isRefreshingRequests => _loadingRequests;

  String? applicationReference;
  String? challengeId;
  String? otpDestination;
  String? paymentId;
  bool busy = false;
  bool isOfflineDemo = false;
  String? error;

  Future<void> initialize() async {
    final token = await _storage.read(key: _tokenKey);
    final refreshToken = await _storage.read(key: _refreshTokenKey);
    if (token != null || refreshToken != null) {
      api.setAccessToken(token);
      try {
        await _loadProfile();
        return;
      } catch (profileError) {
        if (refreshToken != null) {
          try {
            final refreshed = await api.refresh(refreshToken);
            final newAccessToken = refreshed['access_token']?.toString();
            final newRefreshToken = refreshed['refresh_token']?.toString();
            if (newAccessToken == null ||
                newAccessToken.isEmpty ||
                newRefreshToken == null ||
                newRefreshToken.isEmpty) {
              throw const FormatException(
                'The server did not return refreshed sign-in tokens.',
              );
            }
            api.setAccessToken(newAccessToken);
            await _storage.write(key: _tokenKey, value: newAccessToken);
            await _storage.write(key: _refreshTokenKey, value: newRefreshToken);
            await _loadProfile();
            return;
          } catch (refreshError) {
            error = refreshError.toString().replaceFirst('Exception: ', '');
          }
        } else {
          error = profileError.toString().replaceFirst('Exception: ', '');
        }
        isOfflineDemo = false;
        veterinarian = {};
        page = AppPage.login;
        _notify();
        return;
      }
    }

    applicationReference = await _storage.read(key: _applicationKey);
    if (applicationReference != null) {
      page = AppPage.pending;
      _notify();
      await checkApproval();
    } else {
      _notify();
    }
  }

  void openApplication() => _go(AppPage.application);
  void openLogin() => _go(AppPage.login);
  void openWelcome() => _go(AppPage.welcome);
  void openHome() => _go(AppPage.home);
  void openProfile() => _go(AppPage.profile);

  Future<void> submitApplication(Map<String, dynamic> data) async {
    await _run(() async {
      final result = await api.apply(data);
      final application = _map(result['application']);
      applicationReference = application['reference']?.toString();
      if (applicationReference == null || applicationReference!.isEmpty) {
        throw const FormatException(
          'The server did not return an application reference.',
        );
      }
      await _storage.write(key: _applicationKey, value: applicationReference);
      page = AppPage.pending;
    });
  }

  Future<void> checkApproval() async {
    final reference = applicationReference;
    if (reference == null || reference.isEmpty) return;
    await _run(() async {
      final result = await api.applicationStatus(reference);
      final application = _map(result['application']);
      switch (application['status']) {
        case 'approved':
          veterinarian = application;
          page = AppPage.login;
          error =
              'Your veterinary application is approved. Sign in to continue.';
          break;
        case 'rejected':
          error =
              application['review_note']?.toString() ??
              'Your application was not approved. Please contact support.';
          break;
        case 'pending':
          error = null;
          break;
        default:
          throw const FormatException(
            'The server returned an unknown application status.',
          );
      }
    });
  }

  Future<void> beginLogin(String identifier, String password) async {
    if (_offlineDemoEnabled &&
        identifier.trim().toLowerCase() == _offlineDemoEmail &&
        password == _offlineDemoPassword) {
      isOfflineDemo = true;
      api.setAccessToken(null);
      veterinarian = {
        'status': 'approved',
        'name': 'Demo Veterinarian',
        'email': _offlineDemoEmail,
        'phone': '+254700000003',
        'clinic_name': 'FarmApp Demo Veterinary Clinic',
        'county': 'Nairobi',
        'license_number': 'DEMO-VET-001',
        'specialization': 'General veterinary practice',
        'subscription_expires_at': DateTime.now()
            .add(const Duration(days: 365))
            .toIso8601String(),
      };
      plans = [];
      veterinaryRequests = [];
      appointments = [];
      activeVeterinaryRequest = null;
      page = AppPage.home;
      error = null;
      _notify();
      return;
    }
    await _run(() async {
      final result = await api.login(identifier.trim(), password);
      if (result['otp_required'] != true || result['challenge_id'] is! String) {
        throw const FormatException(
          'The server did not return a sign-in verification challenge.',
        );
      }
      challengeId = result['challenge_id'] as String;
      otpDestination = result['destination']?.toString();
      page = AppPage.otp;
    });
  }

  Future<void> verifyOtp(String code) async {
    final challenge = challengeId;
    if (challenge == null) return;
    await _run(() async {
      final result = await api.verifyLoginOtp(challenge, code.trim());
      final accessToken = result['access_token']?.toString();
      final refreshToken = result['refresh_token']?.toString();
      if (accessToken == null ||
          accessToken.isEmpty ||
          refreshToken == null ||
          refreshToken.isEmpty) {
        throw const FormatException(
          'The server did not return valid sign-in tokens.',
        );
      }
      api.setAccessToken(accessToken);
      await _storage.write(key: _tokenKey, value: accessToken);
      await _storage.write(key: _refreshTokenKey, value: refreshToken);
      await _loadProfile();
    });
  }

  Future<void> loadPlans() async {
    await _run(() async {
      await _loadProfile();
      if (veterinarian['status'] != 'approved') {
        throw const FormatException(
          'Your veterinary account must be approved before subscribing.',
        );
      }
    });
  }

  Future<void> requestPayment(String plan, String phone) async {
    await _run(() async {
      final result = await api.requestPayment(plan: plan, phone: phone);
      final payment = _map(result['payment']);
      paymentId = payment['id']?.toString();
      if (paymentId == null || paymentId!.isEmpty) {
        throw const FormatException(
          'The server did not return a payment reference.',
        );
      }
      page = AppPage.payment;
    });
  }

  Future<void> checkPayment() async {
    final id = paymentId;
    if (id == null) return;
    await _run(() async {
      final result = await api.payment(id);
      final payment = _map(result['payment']);
      if (payment['status'] == 'paid') {
        await _loadProfile();
        if (!hasActiveSubscription) {
          throw const FormatException(
            'Payment was received but account activation is still pending.',
          );
        }
        page = AppPage.home;
      } else if (payment['status'] == 'failed') {
        throw FormatException(
          payment['result_description']?.toString() ??
              'M-Pesa did not complete this payment. You can try again.',
        );
      }
    });
  }

  Future<void> refreshVeterinaryRequests() async {
    if (_loadingRequests || !hasActiveSubscription || page != AppPage.home) {
      return;
    }
    _loadingRequests = true;
    try {
      final response = await api.transportRequests();
      final rows = response['data'];
      veterinaryRequests = rows is List
          ? rows.whereType<Map>().map(_map).toList()
          : [];
      final active = response['active_request'];
      activeVeterinaryRequest = active is Map ? _map(active) : null;
      requestsUpdatedAt = DateTime.now();
      requestRefreshError = null;
      _notify();
    } catch (exception) {
      // Keep the last successful snapshot visible during temporary outages.
      requestRefreshError = exception.toString().replaceFirst(
        'Exception: ',
        '',
      );
    } finally {
      _loadingRequests = false;
      _notify();
    }
  }

  Future<void> refreshAppointments() async {
    if (_loadingAppointments || !hasActiveSubscription || isOfflineDemo) return;
    _loadingAppointments = true;
    try {
      final response = await api.appointments();
      final rows = response['data'];
      appointments = rows is List ? rows.whereType<Map>().map(_map).toList() : [];
      appointmentRefreshError = null;
    } catch (exception) {
      appointmentRefreshError = exception.toString().replaceFirst('Exception: ', '');
    } finally {
      _loadingAppointments = false;
      _notify();
    }
  }

  Future<void> refreshAppointmentNotifications() async {
    if (!hasActiveSubscription || isOfflineDemo) return;
    try {
      appointmentNotifications = await api.notifications();
      _notify();
    } catch (_) {
      // Preserve the last successful notification snapshot on temporary errors.
    }
  }

  Future<void> markAppointmentNotificationRead(String id) async {
    await api.markNotificationRead(id);
    appointmentNotifications = appointmentNotifications.map((item) {
      if (item['id']?.toString() != id) return item;
      return {...item, 'read_at': DateTime.now().toIso8601String()};
    }).toList();
    _notify();
  }

  Future<void> updateAppointment(String id, Map<String, dynamic> data) async {
    await _run(() async {
      final response = await api.updateAppointment(id, data);
      final updated = _map(response['data']);
      appointments = appointments.map((item) => item['id']?.toString() == id ? updated : item).toList();
    });
  }

  Future<void> refreshVeterinaryConfiguration() async {
    if (_loadingConfiguration || !hasActiveSubscription || isOfflineDemo) return;
    _loadingConfiguration = true;
    try {
      final results = await Future.wait([
        api.services(),
        api.availability(),
        api.availabilityExceptions(),
      ]);
      veterinaryServices = results[0];
      final savedDays = results[1];
      if (savedDays.isNotEmpty) {
        weeklyAvailability = List.generate(7, (index) {
          return savedDays.firstWhere(
            (day) => day['day_of_week'] == index + 1,
            orElse: () => {'day_of_week': index + 1, 'enabled': false, 'start_time': '09:00', 'end_time': '17:00'},
          );
        });
      }
      availabilityExceptions = results[2];
      configurationError = null;
    } catch (exception) {
      configurationError = exception.toString().replaceFirst('Exception: ', '');
    } finally {
      _loadingConfiguration = false;
      _notify();
    }
  }

  Future<void> saveWeeklyAvailability(List<Map<String, dynamic>> days) async {
    await _run(() async {
      final response = await api.saveAvailability(days);
      final rows = response['data'];
      if (rows is List) weeklyAvailability = rows.whereType<Map>().map(_map).toList();
    });
  }

  Future<void> saveVeterinaryService(Map<String, dynamic> data, {String? id}) async {
    await _run(() async {
      final response = id == null
          ? await api.createService(data)
          : await api.updateService(id, data);
      final saved = _map(response['data']);
      veterinaryServices = [
        for (final service in veterinaryServices)
          if (service['id']?.toString() != saved['id']?.toString()) service,
        saved,
      ]..sort((a, b) => (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
    });
  }

  Future<void> addAvailabilityException(Map<String, dynamic> data) async {
    await _run(() async {
      final response = await api.addAvailabilityException(data);
      availabilityExceptions = [...availabilityExceptions, _map(response['data'])];
    });
  }

  Future<void> removeAvailabilityException(String id) async {
    await _run(() async {
      await api.deleteAvailabilityException(id);
      availabilityExceptions = availabilityExceptions.where((item) => item['id']?.toString() != id).toList();
    });
  }

  Future<void> acceptVeterinaryRequest(String id) async {
    await _run(() async {
      final response = await api.acceptTransportRequest(id);
      activeVeterinaryRequest = _map(response['data']);
      veterinaryRequests = veterinaryRequests
          .where((request) => request['id']?.toString() != id)
          .toList();
    });
  }

  Future<void> completeVeterinaryRequest() async {
    final active = activeVeterinaryRequest;
    if (active == null) return;
    await _run(() async {
      await api.updateTransportRequestStatus(
        active['id'].toString(),
        'completed',
      );
      activeVeterinaryRequest = null;
      await refreshVeterinaryRequests();
    });
  }

  void _syncRequestPolling() {
    _requestTimer?.cancel();
    _requestTimer = null;
    if (!_appIsResumed ||
        page != AppPage.home ||
        !hasActiveSubscription ||
        isOfflineDemo) {
      return;
    }
    unawaited(refreshVeterinaryRequests());
    unawaited(refreshAppointments());
    unawaited(refreshAppointmentNotifications());
    _requestTimer = Timer.periodic(
      const Duration(seconds: 45),
      (_) { unawaited(refreshVeterinaryRequests()); unawaited(refreshAppointments()); unawaited(refreshAppointmentNotifications()); },
    );
  }

  void handleLifecycleState(AppLifecycleState state) {
    _appIsResumed = state == AppLifecycleState.resumed;
    _syncRequestPolling();
  }

  Future<void> logout() async {
    await _run(() async {
      try {
        if (!isOfflineDemo) await api.logout();
      } finally {
        api.setAccessToken(null);
        await _storage.delete(key: _tokenKey);
        await _storage.delete(key: _refreshTokenKey);
        isOfflineDemo = false;
        veterinarian = {};
        page = AppPage.login;
        _syncRequestPolling();
      }
    });
  }

  Future<void> _loadProfile() async {
    final result = await api.veterinarianProfile();
    veterinarian = _map(result['veterinarian']);
    switch (veterinarian['status']) {
      case 'pending':
        applicationReference = veterinarian['reference']?.toString();
        if (applicationReference != null) {
          await _storage.write(
            key: _applicationKey,
            value: applicationReference,
          );
        }
        page = AppPage.pending;
        break;
      case 'rejected':
        page = AppPage.pending;
        break;
      case 'approved':
        if (hasActiveSubscription) {
          page = AppPage.home;
          _syncRequestPolling();
        } else {
          plans = await api.subscriptionPlans();
          if (plans.isEmpty) {
            throw const FormatException(
              'No veterinary subscription plans are available yet. Please contact support.',
            );
          }
          page = AppPage.plans;
        }
        break;
      default:
        throw const FormatException(
          'The server returned an unknown veterinary account status.',
        );
    }
  }

  bool get hasActiveSubscription {
    final expiry = DateTime.tryParse(
      veterinarian['subscription_expires_at']?.toString() ?? '',
    );
    return expiry != null && expiry.isAfter(DateTime.now());
  }

  Future<void> _run(Future<void> Function() action) async {
    busy = true;
    error = null;
    _notify();
    try {
      await action();
    } on FormatException catch (exception) {
      error = exception.message;
    } catch (exception) {
      error = exception.toString().replaceFirst('Exception: ', '');
    } finally {
      busy = false;
      _notify();
    }
  }

  void _go(AppPage next) {
    error = null;
    page = next;
    _syncRequestPolling();
    _notify();
  }

  void dismissError() {
    error = null;
    _notify();
  }

  void _notify() => notifyListeners();

  @override
  void dispose() {
    _requestTimer?.cancel();
    super.dispose();
  }

  static Map<String, dynamic> _map(dynamic value) {
    if (value is! Map) return <String, dynamic>{};
    return value.map((key, value) => MapEntry('$key', value));
  }
}

class FarmAppVeterinarianApp extends StatefulWidget {
  const FarmAppVeterinarianApp({super.key});

  @override
  State<FarmAppVeterinarianApp> createState() => _FarmAppVeterinarianAppState();
}

class _FarmAppVeterinarianAppState extends State<FarmAppVeterinarianApp>
    with WidgetsBindingObserver {
  late final AppController _controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AppController();
    unawaited(_controller.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _controller.handleLifecycleState(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => MaterialApp(
      title: 'Veterinarian',
      debugShowCheckedModeBanner: false,
      theme: _theme,
      home: _page(),
    ),
  );

  Widget _page() {
    final controller = _controller;
    final error = controller.error;
    final child = switch (controller.page) {
      AppPage.welcome => WelcomePage(controller: controller),
      AppPage.application => ApplicationPage(controller: controller),
      AppPage.pending => PendingPage(controller: controller),
      AppPage.login => LoginPage(controller: controller),
      AppPage.otp => OtpPage(controller: controller),
      AppPage.plans => PlansPage(controller: controller),
      AppPage.payment => PaymentPage(controller: controller),
      AppPage.home => VeterinaryShell(controller: controller),
      AppPage.profile => ProfilePage(controller: controller),
    };
    return Stack(
      children: [
        child,
        if (controller.busy)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x44000000),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        if (error != null && error.isNotEmpty)
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: Material(
              elevation: 8,
              color: const Color(0xFF9F312C),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        error,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    IconButton(
                      onPressed: controller.dismissError,
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

final _theme = ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: _brand,
    brightness: Brightness.light,
  ),
  scaffoldBackgroundColor: const Color(0xFFF5F8F5),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFDCE6DD)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFDCE6DD)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: _brand, width: 1.6),
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
  ),
);

const _brand = Color(0xFF147D78);
const _ink = Color(0xFF18231C);
const _muted = Color(0xFF66746A);

class WelcomePage extends StatelessWidget {
  const WelcomePage({required this.controller, super.key});
  final AppController controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 172,
                  height: 172,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(40),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x12172F20),
                        blurRadius: 30,
                        offset: Offset(0, 12),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.medical_services,
                    size: 120,
                    color: _brand,
                    semanticLabel: 'Veterinarian',
                  ),
                ),
                const SizedBox(height: 28),
                const Text(
                  'Veterinarian',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _ink,
                    fontSize: 29,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'A smarter connection between pig farmers and veterinary professionals.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 16, height: 1.5),
                ),
                const SizedBox(height: 34),
                PrimaryButton(
                  label: 'Apply as a veterinarian',
                  icon: Icons.medical_services_outlined,
                  onPressed: controller.openApplication,
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: controller.openLogin,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                  child: const Text('Sign in'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class ApplicationPage extends StatefulWidget {
  const ApplicationPage({required this.controller, super.key});
  final AppController controller;

  @override
  State<ApplicationPage> createState() => _ApplicationPageState();
}

class _ApplicationPageState extends State<ApplicationPage> {
  final _formKey = GlobalKey<FormState>();
  final _fields = {
    'name': TextEditingController(),
    'email': TextEditingController(),
    'phone': TextEditingController(),
    'password': TextEditingController(),
    'password_confirmation': TextEditingController(),
    'license_number': TextEditingController(),
    'clinic_name': TextEditingController(),
    'county': TextEditingController(),
    'specialization': TextEditingController(),
    'years_experience': TextEditingController(text: '0'),
  };

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPageFrame(
    title: 'Veterinarian application',
    subtitle: 'Share your professional details for verification.',
    onBack: widget.controller.openWelcome,
    child: Form(
      key: _formKey,
      child: Column(
        children: [
          _input('name', 'Full name', Icons.person_outline),
          _input(
            'email',
            'Email address',
            Icons.mail_outline,
            keyboard: TextInputType.emailAddress,
          ),
          _input(
            'phone',
            'Phone number',
            Icons.phone_outlined,
            keyboard: TextInputType.phone,
          ),
          _input(
            'license_number',
            'Veterinary license number',
            Icons.badge_outlined,
          ),
          _input(
            'clinic_name',
            'Clinic or practice name',
            Icons.local_hospital_outlined,
          ),
          _input('county', 'County', Icons.location_on_outlined),
          _input(
            'specialization',
            'Specialization (optional)',
            Icons.medical_information_outlined,
            required: false,
          ),
          _input(
            'years_experience',
            'Years of experience',
            Icons.work_history_outlined,
            keyboard: TextInputType.number,
          ),
          _input(
            'password',
            'Password (8+ characters)',
            Icons.lock_outline,
            obscure: true,
            minLength: 8,
          ),
          _input(
            'password_confirmation',
            'Confirm password',
            Icons.lock_reset_outlined,
            obscure: true,
            matchesPassword: true,
          ),
          const SizedBox(height: 8),
          PrimaryButton(
            label: 'Submit for verification',
            icon: Icons.send_outlined,
            onPressed: _submit,
          ),
          const SizedBox(height: 20),
          const Text(
            'Your account remains pending until the platform verifies your professional details.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, height: 1.45),
          ),
        ],
      ),
    ),
  );

  Widget _input(
    String key,
    String label,
    IconData icon, {
    TextInputType? keyboard,
    bool obscure = false,
    bool required = true,
    int minLength = 1,
    bool matchesPassword = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: TextFormField(
      controller: _fields[key],
      keyboardType: keyboard,
      obscureText: obscure,
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
      validator: (value) {
        final text = value?.trim() ?? '';
        if (!required && text.isEmpty) return null;
        if (text.isEmpty) return 'This field is required.';
        if (text.length < minLength) {
          return 'Use at least $minLength characters.';
        }
        if (key == 'email' &&
            !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
          return 'Enter a valid email address.';
        }
        if (key == 'years_experience' && int.tryParse(text) == null) {
          return 'Enter a whole number.';
        }
        if (matchesPassword && text != _fields['password']!.text) {
          return 'Passwords do not match.';
        }
        return null;
      },
    ),
  );

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final data = <String, dynamic>{
      for (final entry in _fields.entries) entry.key: entry.value.text.trim(),
    };
    data['years_experience'] = int.parse(data['years_experience']!);
    data.remove('password_confirmation');
    await widget.controller.submitApplication({
      ...data,
      'password_confirmation': _fields['password_confirmation']!.text,
    });
  }
}

class PendingPage extends StatelessWidget {
  const PendingPage({required this.controller, super.key});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final rejected = controller.veterinarian['status'] == 'rejected';
    final approved = controller.veterinarian['status'] == 'approved';
    return StatusPageFrame(
      icon: rejected
          ? Icons.cancel_outlined
          : approved
          ? Icons.verified_outlined
          : Icons.hourglass_top_rounded,
      color: rejected ? const Color(0xFF9F312C) : _brand,
      title: rejected
          ? 'Application needs attention'
          : approved
          ? 'You’re approved'
          : 'Verification in progress',
      message: rejected
          ? (controller.veterinarian['review_note']?.toString() ??
                'Please contact support for more information.')
          : approved
          ? 'Your professional details have been approved. Sign in and choose a subscription to continue.'
          : 'We’re reviewing your veterinary license and practice details. You can check again later or sign in after approval.',
      button: rejected || approved ? 'Sign in' : 'Check application status',
      onPressed: rejected || approved
          ? controller.openLogin
          : controller.checkApproval,
      secondButton: rejected || approved ? null : 'Back to welcome',
      onSecondPressed: rejected || approved ? null : controller.openWelcome,
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({required this.controller, super.key});
  final AppController controller;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (_offlineDemoEnabled) {
      _identifier.text = _offlineDemoEmail;
      _password.text = _offlineDemoPassword;
    }
  }

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPageFrame(
    title: 'Welcome back',
    subtitle: 'Sign in to your verified veterinary account.',
    onBack: widget.controller.openWelcome,
    child: Column(
      children: [
        TextField(
          controller: _identifier,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email or phone number',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Password',
            prefixIcon: Icon(Icons.lock_outline),
          ),
          onSubmitted: (_) => _signIn(),
        ),
        const SizedBox(height: 20),
        PrimaryButton(
          label: 'Continue',
          icon: Icons.arrow_forward,
          onPressed: _signIn,
        ),
        if (_offlineDemoEnabled) ...[
          const SizedBox(height: 12),
          const Text(
            'Development demo · local access only',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
          PrimaryButton(
            label: 'Continue with offline demo',
            icon: Icons.wifi_off,
            onPressed: () =>
                widget.controller.beginLogin(_identifier.text, _password.text),
          ),
        ],
        const SizedBox(height: 14),
        TextButton(
          onPressed: widget.controller.openApplication,
          child: const Text('New to the platform? Apply as a veterinarian'),
        ),
      ],
    ),
  );

  Future<void> _signIn() {
    if (_identifier.text.trim().isEmpty || _password.text.isEmpty) {
      return Future<void>.value();
    }
    return widget.controller.beginLogin(_identifier.text, _password.text);
  }
}

class OtpPage extends StatefulWidget {
  const OtpPage({required this.controller, super.key});
  final AppController controller;

  @override
  State<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends State<OtpPage> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormPageFrame(
    title: 'Verify it’s you',
    subtitle:
        'Enter the six-digit code sent to ${widget.controller.otpDestination ?? 'your email'}.',
    onBack: widget.controller.openLogin,
    child: Form(
      key: _formKey,
      child: Column(
        children: [
          TextFormField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: 12,
            ),
            decoration: const InputDecoration(
              labelText: 'Verification code',
              counterText: '',
            ),
            validator: (value) =>
                RegExp(r'^\d{6}$').hasMatch(value?.trim() ?? '')
                ? null
                : 'Enter the six-digit code.',
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: 'Verify and continue',
            icon: Icons.verified_user_outlined,
            onPressed: () {
              if (_formKey.currentState?.validate() ?? false) {
                widget.controller.verifyOtp(_code.text);
              }
            },
          ),
        ],
      ),
    ),
  );
}

class PlansPage extends StatefulWidget {
  const PlansPage({required this.controller, super.key});
  final AppController controller;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  final _phone = TextEditingController();
  String? _selected;

  @override
  void initState() {
    super.initState();
    _phone.text = widget.controller.veterinarian['phone']?.toString() ?? '';
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppPageFrame(
    title: 'Choose your subscription',
    subtitle: 'Pay securely with M-Pesa to activate your account.',
    onProfile: widget.controller.openProfile,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...widget.controller.plans.map((plan) {
          final code = plan['code']?.toString() ?? '';
          final amount = plan['amount']?.toString() ?? '';
          final currency = plan['currency']?.toString() ?? 'KES';
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              onTap: () => setState(() => _selected = code),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _selected == code ? _brand : const Color(0xFFDCE6DD),
                    width: _selected == code ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _selected == code
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color: _selected == code ? _brand : _muted,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            plan['name']?.toString() ?? code,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (plan['description'] != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              plan['description'].toString(),
                              style: const TextStyle(color: _muted),
                            ),
                          ],
                          const SizedBox(height: 7),
                          Text(
                            '$currency $amount / ${plan['duration_days'] ?? 30} days',
                            style: const TextStyle(
                              color: _brand,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 8),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'M-Pesa phone number',
            helperText:
                'You can use the number on your profile or another line.',
            prefixIcon: Icon(Icons.phone_android_outlined),
          ),
        ),
        const SizedBox(height: 20),
        PrimaryButton(
          label: 'Pay with M-Pesa',
          icon: Icons.payments_outlined,
          onPressed: _selected == null
              ? null
              : () => widget.controller.requestPayment(_selected!, _phone.text),
        ),
      ],
    ),
  );
}

class PaymentPage extends StatelessWidget {
  const PaymentPage({required this.controller, super.key});
  final AppController controller;

  @override
  Widget build(BuildContext context) => StatusPageFrame(
    icon: Icons.phone_android_outlined,
    title: 'M-Pesa request sent',
    message:
        'Complete the payment on your phone, then check the payment status here. Your account activates after the backend confirms payment.',
    button: 'Check payment status',
    onPressed: controller.checkPayment,
    secondButton: 'Back to plans',
    onSecondPressed: controller.loadPlans,
  );
}

class VeterinaryShell extends StatefulWidget {
  const VeterinaryShell({required this.controller, super.key});

  final AppController controller;

  @override
  State<VeterinaryShell> createState() => _VeterinaryShellState();
}

class _VeterinaryShellState extends State<VeterinaryShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomePage(controller: widget.controller),
      VeterinaryRequestsPage(controller: widget.controller),
      VeterinaryActiveCasePage(controller: widget.controller),
      VeterinaryAppointmentsPage(controller: widget.controller),
      VeterinaryConfigurationPage(controller: widget.controller),
      VeterinaryNotificationsPage(controller: widget.controller),
      ProfilePage(controller: widget.controller),
    ];

    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Requests',
          ),
          NavigationDestination(
            icon: Icon(Icons.medical_services_outlined),
            selectedIcon: Icon(Icons.medical_services),
            label: 'Active case',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_note_outlined),
            selectedIcon: Icon(Icons.event_note),
            label: 'Appointments',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule),
            label: 'Services & hours',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications),
            label: 'Alerts',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class VeterinaryAppointmentsPage extends StatefulWidget {
  const VeterinaryAppointmentsPage({required this.controller, super.key});

  final AppController controller;

  @override
  State<VeterinaryAppointmentsPage> createState() => _VeterinaryAppointmentsPageState();
}

class _VeterinaryAppointmentsPageState extends State<VeterinaryAppointmentsPage> {
  Future<void> _reviewRefund(Map<String, dynamic> payment, String decision) async {
    final note = TextEditingController();
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(decision == 'approve' ? 'Approve refund request' : 'Decline refund request'),
        content: TextField(
          controller: note,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Review note'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Submit review')),
        ],
      ),
    );
    if (approved != true || !mounted) { note.dispose(); return; }
    try {
      await widget.controller.api.reviewAppointmentRefund(
        payment['id'].toString(), decision, note.text.trim(),
      );
      await widget.controller.refreshAppointments();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(decision == 'approve' ? 'Refund approved for Finance processing.' : 'Refund request declined.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      note.dispose();
    }
  }

  Future<void> _complete(Map<String, dynamic> appointment) async {
    final notes = TextEditingController();
    final diagnosis = TextEditingController();
    final treatment = TextEditingController();
    final followUp = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Complete consultation'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Consultation notes'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null),
                const SizedBox(height: 10),
                TextFormField(controller: diagnosis, maxLines: 2, decoration: const InputDecoration(labelText: 'Diagnosis'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null),
                const SizedBox(height: 10),
                TextFormField(controller: treatment, maxLines: 2, decoration: const InputDecoration(labelText: 'Treatment / advice')),
                const SizedBox(height: 10),
                TextFormField(controller: followUp, decoration: const InputDecoration(labelText: 'Follow-up date (optional)', hintText: 'YYYY-MM-DD')),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (formKey.currentState!.validate()) Navigator.pop(context, true); }, child: const Text('Save clinical record')),
        ],
      ),
    );
    if (saved == true) {
      String? followUpAt;
      if (followUp.text.trim().isNotEmpty) {
        final parsed = DateTime.tryParse(followUp.text.trim());
        if (parsed == null || !parsed.isAfter(DateTime.now())) {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid future follow-up date as YYYY-MM-DD.')));
          return;
        }
        followUpAt = parsed.toIso8601String();
      }
      await widget.controller.updateAppointment(appointment['id'].toString(), {
        'status': 'completed',
        'consultation_notes': notes.text.trim(),
        'diagnosis': diagnosis.text.trim(),
        if (treatment.text.trim().isNotEmpty) 'treatment': treatment.text.trim(),
        if (followUpAt != null) 'follow_up_at': followUpAt,
      });
    }
    notes.dispose();
    diagnosis.dispose();
    treatment.dispose();
    followUp.dispose();
  }

  @override
  Widget build(BuildContext context) => AppPageFrame(
    title: 'Appointments',
    subtitle: 'Manage bookings and maintain a clinical consultation record.',
    onProfile: null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Upcoming appointments', style: TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w800))),
            IconButton(
              tooltip: 'Refresh appointments',
              onPressed: widget.controller.refreshAppointments,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (widget.controller.appointmentRefreshError != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFFFF4E5), borderRadius: BorderRadius.circular(12)),
            child: const Text('Could not refresh appointments. Please try again.', style: TextStyle(color: Color(0xFF9A5B12))),
          ),
        if (widget.controller.appointments.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE3EAE4))),
            child: const Column(
              children: [
                Icon(Icons.event_available_outlined, size: 34, color: Color(0xFF8A9A90)),
                SizedBox(height: 10),
                Text('No appointments scheduled', style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                SizedBox(height: 5),
                Text('New farm bookings will appear here.', textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12)),
              ],
            ),
          )
        else
          ...widget.controller.appointments.map((appointment) {
            final status = appointment['status']?.toString() ?? 'pending';
            final date = DateTime.tryParse(appointment['scheduled_at']?.toString() ?? '');
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE3EAE4))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(appointment['service_type']?.toString() ?? 'Veterinary consultation', style: const TextStyle(color: _ink, fontWeight: FontWeight.w800, fontSize: 16))),
                      Text(status.replaceAll('_', ' ').toUpperCase(), style: TextStyle(color: status == 'confirmed' ? _brand : _muted, fontSize: 10, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('${appointment['farm_name'] ?? 'Farm'} · ${appointment['animal_type'] ?? 'Animal'}${appointment['animal_name'] == null ? '' : ' · ${appointment['animal_name']}'}', style: const TextStyle(color: _muted, fontSize: 13)),
                  const SizedBox(height: 5),
                  Text(date == null ? 'Date to be confirmed' : '${date.toLocal().toString().substring(0, 16)}', style: const TextStyle(color: _ink, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 5),
                  Text(appointment['location']?.toString() ?? 'Location not provided', style: const TextStyle(color: _muted, fontSize: 12)),
                  if (appointment['service_price'] != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text('Consultation fee: ${appointment['service_currency'] ?? 'KES'} ${appointment['service_price']}', style: const TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                    ),
                  if (appointment['latest_payment'] is Map) ...[
                    const SizedBox(height: 4),
                    Builder(builder: (context) {
                      final payment = Map<String, dynamic>.from(appointment['latest_payment'] as Map);
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Payment: ${payment['status'] ?? 'pending'} · Refund: ${payment['refund_status'] ?? 'none'}', style: const TextStyle(color: _muted, fontSize: 12)),
                        if (payment['refund_status'] == 'requested')
                          Wrap(spacing: 8, children: [
                            OutlinedButton(
                              onPressed: widget.controller.busy ? null : () => _reviewRefund(payment, 'reject'),
                              child: const Text('Decline refund'),
                            ),
                            FilledButton(
                              onPressed: widget.controller.busy ? null : () => _reviewRefund(payment, 'approve'),
                              child: const Text('Approve refund'),
                            ),
                          ]),
                      ]);
                    }),
                  ],
                  const SizedBox(height: 7),
                  Text(appointment['reason']?.toString() ?? '', style: const TextStyle(color: _ink, height: 1.35)),
                  if (appointment['requester_name'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Contact: ${appointment['requester_name']} · ${appointment['requester_phone'] ?? ''}', style: const TextStyle(color: _muted, fontSize: 12))),
                  const SizedBox(height: 8),
                  AppointmentAttachmentsPanel(controller: widget.controller, appointmentId: appointment['id'].toString()),
                  if (status == 'pending') ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: OutlinedButton(onPressed: widget.controller.busy ? null : () => widget.controller.updateAppointment(appointment['id'].toString(), {'status': 'declined'}), child: const Text('Decline'))),
                        const SizedBox(width: 8),
                        Expanded(child: FilledButton(onPressed: widget.controller.busy ? null : () => widget.controller.updateAppointment(appointment['id'].toString(), {'status': 'confirmed'}), child: const Text('Confirm booking'))),
                      ],
                    ),
                  ],
                  if (status == 'confirmed') ...[
                    const SizedBox(height: 12),
                    SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: widget.controller.busy ? null : () => _complete(appointment), icon: const Icon(Icons.note_add_outlined), label: const Text('Complete & save clinical record'))),
                  ],
                ],
              ),
            );
          }),
      ],
    ),
  );
}


class AppointmentAttachmentsPanel extends StatefulWidget {
  const AppointmentAttachmentsPanel({
    required this.controller,
    required this.appointmentId,
    super.key,
  });

  final AppController controller;
  final String appointmentId;

  @override
  State<AppointmentAttachmentsPanel> createState() => _AppointmentAttachmentsPanelState();
}

class _AppointmentAttachmentsPanelState extends State<AppointmentAttachmentsPanel> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = false;
  bool _uploading = false;
  String? _error;

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final items = await widget.controller.api.appointmentAttachments(widget.appointmentId);
      if (!mounted) return;
      setState(() => _items = items);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path == null || path.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This file could not be accessed on the device.')),
      );
      return;
    }
    setState(() => _uploading = true);
    try {
      await widget.controller.api.uploadAppointmentAttachment(widget.appointmentId, path);
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Consultation document uploaded securely.')),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _showAudit() async {
    try {
      final events = await widget.controller.api.attachmentAudit(widget.appointmentId);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Document activity'),
          content: SizedBox(
            width: 420,
            child: events.isEmpty
                ? const Text('No document activity recorded yet.')
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 420),
                    child: ListView(
                      shrinkWrap: true,
                      children: events.map((event) {
                      final metadata = event['metadata'] is Map
                          ? Map<String, dynamic>.from(event['metadata'] as Map)
                          : <String, dynamic>{};
                      final when = DateTime.tryParse(event['created_at']?.toString() ?? '')?.toLocal();
                      return ListTile(
                        dense: true,
                        title: Text('${event['action'] ?? 'activity'} · ${metadata['original_name'] ?? 'attachment'}'),
                        subtitle: Text('${event['actor_name'] ?? 'Former user'} · ${when?.toString().substring(0, 16) ?? ''}'),
                      );
                      }).toList(),
                    ),
                  ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
        ),
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _open(Map<String, dynamic> item) async {
    final id = item['id']?.toString() ?? '';
    final mime = item['mime_type']?.toString() ?? '';
    final name = item['original_name']?.toString() ?? 'Attachment';
    if (id.isEmpty) return;
    try {
      final bytes = await widget.controller.api.attachmentBytes(
        widget.appointmentId,
        id,
        preview: true,
      );
      if (!mounted) return;
      if (mime.startsWith('image/')) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => Dialog(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  SizedBox(height: 420, child: Image.memory(bytes, fit: BoxFit.contain)),
                ],
              ),
            ),
          ),
        );
      } else {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('PDF consultation document'),
            content: Text('$name is stored securely. Save a copy to open it with a PDF reader on this device.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
              FilledButton(
                onPressed: () async {
                  await FilePicker.platform.saveFile(fileName: name, bytes: bytes);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                },
                child: const Text('Save PDF'),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    tilePadding: EdgeInsets.zero,
    leading: const Icon(Icons.attach_file, color: _brand),
    title: const Text('Consultation documents', style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
    subtitle: Text('${_items.length} file(s) attached', style: const TextStyle(color: _muted, fontSize: 12)),
    onExpansionChanged: (expanded) { if (expanded && _items.isEmpty && !_loading) _load(); },
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: _uploading ? null : _upload,
          icon: _uploading
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.upload_file),
          label: Text(_uploading ? 'Uploading…' : 'Add document or image'),
        ),
      ),
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _showAudit, icon: const Icon(Icons.history), label: const Text('View document activity'))),
      if (_loading) const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()),
      if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
      if (!_loading && _items.isEmpty && _error == null)
        const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('No consultation documents yet.', style: TextStyle(color: _muted, fontSize: 12))),
      ..._items.map((item) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon((item['mime_type']?.toString() ?? '').startsWith('image/')
            ? Icons.image_outlined : Icons.picture_as_pdf_outlined, color: _brand),
        title: Text(item['original_name']?.toString() ?? 'Attachment', maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(item['category']?.toString() ?? 'Consultation'),
        trailing: IconButton(
          tooltip: 'Preview or save attachment',
          onPressed: () => _open(item),
          icon: const Icon(Icons.open_in_new),
        ),
      )),
    ],
  );
}

class VeterinaryNotificationsPage extends StatelessWidget {
  const VeterinaryNotificationsPage({required this.controller, super.key});

  final AppController controller;

  @override
  Widget build(BuildContext context) => AppPageFrame(
    title: 'Appointment reminders',
    subtitle: 'Upcoming booking reminders for your veterinary practice.',
    onProfile: null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Your alerts', style: TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w800))),
            IconButton(
              tooltip: 'Refresh reminders',
              onPressed: controller.refreshAppointmentNotifications,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (controller.appointmentNotifications.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE3EAE4))),
            child: const Column(
              children: [
                Icon(Icons.notifications_none_outlined, size: 34, color: Color(0xFF8A9A90)),
                SizedBox(height: 10),
                Text('No appointment reminders yet', style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                SizedBox(height: 5),
                Text('You will see reminders here before upcoming appointments.', textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12)),
              ],
            ),
          )
        else
          ...controller.appointmentNotifications.map((item) {
            final read = item['read_at'] != null;
            final created = DateTime.tryParse(item['created_at']?.toString() ?? '')?.toLocal();
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: read ? const Color(0xFFE3EAE4) : const Color(0xFF8CC8C2)),
              ),
              child: InkWell(
                onTap: read ? null : () => controller.markAppointmentNotificationRead(item['id'].toString()),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.event_available_outlined, color: _brand),
                      const SizedBox(width: 8),
                      Expanded(child: Text(item['title']?.toString() ?? 'Appointment reminder', style: const TextStyle(color: _ink, fontWeight: FontWeight.w800))),
                      if (!read) const Icon(Icons.circle, size: 8, color: _brand),
                    ]),
                    const SizedBox(height: 8),
                    Text(item['body']?.toString() ?? '', style: const TextStyle(color: _ink, height: 1.4)),
                    if (created != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(created.toString().substring(0, 16), style: const TextStyle(color: _muted, fontSize: 11))),
                  ],
                ),
              ),
            );
          }),
      ],
    ),
  );
}

class VeterinaryRequestsPage extends StatelessWidget {
  const VeterinaryRequestsPage({required this.controller, super.key});

  final AppController controller;

  @override
  Widget build(BuildContext context) => AppPageFrame(
    title: 'Nearby requests',
    subtitle: 'Accept a farm care request in your service area.',
    onProfile: null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Open requests',
                style: TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh farm requests',
              onPressed: controller.isRefreshingRequests
                  ? null
                  : controller.refreshVeterinaryRequests,
              icon: controller.isRefreshingRequests
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ],
        ),
        if (controller.requestRefreshError != null)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4E5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Could not refresh requests. Showing the last saved results.',
              style: const TextStyle(color: Color(0xFF9A5B12), fontSize: 12),
            ),
          ),
        if (controller.veterinaryRequests.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE3EAE4)),
            ),
            child: const Column(
              children: [
                Icon(
                  Icons.medical_services_outlined,
                  size: 34,
                  color: Color(0xFF8A9A90),
                ),
                SizedBox(height: 9),
                Text(
                  'No open farm requests yet',
                  style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 4),
                Text(
                  'New cases in your service area will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          )
        else
          ...controller.veterinaryRequests.map(
            (request) => _VeterinaryRequestCard(
              request: request,
              onAccept: () =>
                  controller.acceptVeterinaryRequest(request['id'].toString()),
            ),
          ),
      ],
    ),
  );
}

class VeterinaryActiveCasePage extends StatelessWidget {
  const VeterinaryActiveCasePage({required this.controller, super.key});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final active = controller.activeVeterinaryRequest;
    return AppPageFrame(
      title: 'Active case',
      subtitle: 'Review and complete the farm request you are handling.',
      onProfile: null,
      child: active != null
          ? _VeterinaryRequestCard(
              request: active,
              active: true,
              onComplete: controller.completeVeterinaryRequest,
            )
          : Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE3EAE4)),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.assignment_outlined,
                    size: 34,
                    color: Color(0xFF8A9A90),
                  ),
                  SizedBox(height: 9),
                  Text(
                    'No active case',
                    style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Accept a nearby request to start a case.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({required this.controller, super.key});
  final AppController controller;

  @override
  Widget build(BuildContext context) => AppPageFrame(
    title: 'Veterinary workspace',
    subtitle: 'Clinical requests and practice overview.',
    onProfile: controller.openProfile,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1E6042), Color(0xFF39845A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(23),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Icon(
                      Icons.health_and_safety_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        SizedBox(width: 5),
                        Text(
                          'APPROVED',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Welcome, ${controller.veterinarian['name'] ?? 'Veterinarian'}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'Your veterinary practice is connected to nearby farm care requests.',
                style: TextStyle(
                  color: Color(0xFFE2F3E7),
                  height: 1.4,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: _VeterinaryMetricCard(
                icon: Icons.assignment_outlined,
                label: 'Open requests',
                value: controller.veterinaryRequests.length.toString(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _VeterinaryMetricCard(
                icon: Icons.medical_services_outlined,
                label: 'Active case',
                value: controller.activeVeterinaryRequest == null
                    ? 'None'
                    : '1 active',
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Practice details',
                style: TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TextButton(
              onPressed: controller.openProfile,
              child: const Text('View profile'),
            ),
          ],
        ),
        InfoTile(
          icon: Icons.local_hospital_outlined,
          label: 'Practice',
          value: controller.veterinarian['clinic_name']?.toString() ?? '—',
        ),
        InfoTile(
          icon: Icons.location_on_outlined,
          label: 'County',
          value: controller.veterinarian['county']?.toString() ?? '—',
        ),
        InfoTile(
          icon: Icons.badge_outlined,
          label: 'License',
          value: controller.veterinarian['license_number']?.toString() ?? '—',
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                controller.activeVeterinaryRequest == null
                    ? 'Nearby farm requests'
                    : 'Active farm request',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Refresh farm requests',
              onPressed: controller.isRefreshingRequests
                  ? null
                  : controller.refreshVeterinaryRequests,
              icon: controller.isRefreshingRequests
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ],
        ),
        if (controller.requestRefreshError != null)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4E5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Could not refresh requests. Showing the last saved results. ${controller.requestRefreshError!}',
              style: const TextStyle(color: Color(0xFF9A5B12), fontSize: 12),
            ),
          ),
        if (controller.requestsUpdatedAt != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Text(
              'Last updated ${TimeOfDay.fromDateTime(controller.requestsUpdatedAt!).format(context)}',
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
          ),
        if (controller.activeVeterinaryRequest case final active?)
          _VeterinaryRequestCard(
            request: active,
            active: true,
            onComplete: controller.completeVeterinaryRequest,
          )
        else if (controller.veterinaryRequests.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE3EAE4)),
            ),
            child: const Column(
              children: [
                Icon(
                  Icons.medical_services_outlined,
                  size: 34,
                  color: Color(0xFF8A9A90),
                ),
                SizedBox(height: 9),
                Text(
                  'No open farm requests yet',
                  style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 4),
                Text(
                  'New cases in your service area will appear here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),
          )
        else
          ...controller.veterinaryRequests.map(
            (request) => _VeterinaryRequestCard(
              request: request,
              onAccept: () =>
                  controller.acceptVeterinaryRequest(request['id'].toString()),
            ),
          ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: controller.openProfile,
          icon: const Icon(Icons.manage_accounts_outlined),
          label: const Text('Manage professional profile'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
        ),
      ],
    ),
  );
}

class _VeterinaryMetricCard extends StatelessWidget {
  const _VeterinaryMetricCard({
    required this.icon,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: const Color(0xFFE3EAE4)),
    ),
    child: Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xFFE7F0E8),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: _brand, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(label, style: const TextStyle(color: _muted, fontSize: 11)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _VeterinaryRequestCard extends StatelessWidget {
  const _VeterinaryRequestCard({
    required this.request,
    this.active = false,
    this.onAccept,
    this.onComplete,
  });

  final Map<String, dynamic> request;
  final bool active;
  final VoidCallback? onAccept;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: const BorderSide(color: Color(0xFFE3EAE4)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F0E8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.pets_outlined, color: _brand),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${request['animal_type'] ?? 'Animal'} · ${request['county'] ?? 'County not provided'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                    if (request['farm_name'] != null)
                      Text(
                        'Farm: ${request['farm_name']}',
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              if (active)
                const Text(
                  'ACTIVE',
                  style: TextStyle(
                    color: Color(0xFF216B41),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (request['animal_name']?.toString().isNotEmpty == true)
            _VeterinaryDetailLine(
              icon: Icons.pets_outlined,
              text: 'Animal: ${request['animal_name']}',
            ),
          _VeterinaryDetailLine(
            icon: Icons.location_on_outlined,
            text: 'Location: ${request['location'] ?? 'Not provided'}',
          ),
          if (request['requester_phone'] != null)
            _VeterinaryDetailLine(
              icon: Icons.phone_outlined,
              text: 'Contact: ${request['requester_phone']}',
            ),
          if (request['issue_description']?.toString().isNotEmpty == true) ...[
            const SizedBox(height: 8),
            Text(
              request['issue_description'].toString(),
              style: const TextStyle(color: _muted, height: 1.4),
            ),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: active
                ? FilledButton.tonalIcon(
                    onPressed: onComplete,
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text('Mark complete'),
                  )
                : FilledButton.tonalIcon(
                    onPressed: onAccept,
                    icon: const Icon(Icons.assignment_turned_in_outlined),
                    label: const Text('Accept case'),
                  ),
          ),
        ],
      ),
    ),
  );
}

class _VeterinaryDetailLine extends StatelessWidget {
  const _VeterinaryDetailLine({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: _muted),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ),
      ],
    ),
  );
}

class VeterinaryConfigurationPage extends StatefulWidget {
  const VeterinaryConfigurationPage({required this.controller, super.key});

  final AppController controller;

  @override
  State<VeterinaryConfigurationPage> createState() => _VeterinaryConfigurationPageState();
}

class _VeterinaryConfigurationPageState extends State<VeterinaryConfigurationPage> {
  static const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  late List<Map<String, dynamic>> _days;

  @override
  void initState() {
    super.initState();
    _days = widget.controller.weeklyAvailability.map((day) => Map<String, dynamic>.from(day)).toList();
    unawaited(_load());
  }

  Future<void> _load() async {
    await widget.controller.refreshVeterinaryConfiguration();
    if (mounted) setState(() => _days = widget.controller.weeklyAvailability.map((day) => Map<String, dynamic>.from(day)).toList());
  }

  Future<void> _editService([Map<String, dynamic>? service]) async {
    final name = TextEditingController(text: service?['name']?.toString() ?? '');
    final description = TextEditingController(text: service?['description']?.toString() ?? '');
    final price = TextEditingController(text: service?['price']?.toString() ?? '');
    final duration = TextEditingController(text: service?['duration_minutes']?.toString() ?? '60');
    final formKey = GlobalKey<FormState>();
    bool active = service?['active'] == true;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(service == null ? 'Add veterinary service' : 'Edit veterinary service'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Service name'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a service name' : null),
                  TextFormField(controller: description, maxLines: 2, decoration: const InputDecoration(labelText: 'Description (optional)')),
                  TextFormField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Price (KES)'), validator: (v) => (double.tryParse(v ?? '') == null || double.parse(v!) < 0) ? 'Enter a valid price' : null),
                  TextFormField(controller: duration, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration (minutes)'), validator: (v) { final n = int.tryParse(v ?? ''); return n == null || n < 15 || n > 480 ? 'Use 15–480 minutes' : null; }),
                  if (service != null) SwitchListTile(title: const Text('Service active'), value: active, onChanged: (value) => setDialogState(() => active = value)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () { if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true); }, child: const Text('Save service')),
          ],
        ),
      ),
    );
    if (result == true) {
      await widget.controller.saveVeterinaryService({
        'name': name.text.trim(),
        'description': description.text.trim(),
        'price': double.parse(price.text.trim()),
        'duration_minutes': int.parse(duration.text.trim()),
        if (service != null) 'active': active,
      }, id: service?['id']?.toString());
    }
    name.dispose(); description.dispose(); price.dispose(); duration.dispose();
  }

  Future<void> _pickTime(int index, String field) async {
    final current = TimeOfDay(
      hour: int.tryParse((_days[index][field] ?? '09:00').toString().split(':')[0]) ?? 9,
      minute: int.tryParse((_days[index][field] ?? '09:00').toString().split(':')[1]) ?? 0,
    );
    final picked = await showTimePicker(context: context, initialTime: current);
    if (picked != null) {
      setState(() => _days[index][field] = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
    }
  }

  Future<void> _blockDate() async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: DateTime.now(),
    );
    if (date == null) return;
    final reason = TextEditingController();
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Block a date'),
        content: TextField(controller: reason, decoration: const InputDecoration(labelText: 'Reason (optional)'), maxLength: 255),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Block date')),
        ],
      ),
    );
    if (save == true) {
      final dateValue = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      await widget.controller.addAvailabilityException({
        'exception_date': dateValue,
        'available': false,
        if (reason.text.trim().isNotEmpty) 'reason': reason.text.trim(),
      });
    }
    reason.dispose();
  }

  @override
  Widget build(BuildContext context) => AppPageFrame(
    title: 'Services & availability',
    subtitle: 'Set your veterinary services, consultation prices and working calendar.',
    onProfile: null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: Text('Service catalogue', style: TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w800))),
          IconButton(tooltip: 'Refresh service settings', onPressed: widget.controller.busy ? null : _load, icon: const Icon(Icons.refresh)),
        ]),
        Row(children: [
          const Expanded(child: Text('Manage your bookable services', style: TextStyle(color: _muted, fontSize: 12))),
          FilledButton.icon(onPressed: widget.controller.busy ? null : () => _editService(), icon: const Icon(Icons.add, size: 18), label: const Text('Add service')),
        ]),
        if (widget.controller.configurationError != null)
          Container(width: double.infinity, padding: const EdgeInsets.all(12), margin: const EdgeInsets.only(top: 10), decoration: BoxDecoration(color: const Color(0xFFFFF4E5), borderRadius: BorderRadius.circular(12)), child: const Text('Could not load your service settings. Refresh to try again.', style: TextStyle(color: Color(0xFF9A5B12)))),
        if (widget.controller.veterinaryServices.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('No services listed yet. Add the services farmers can book.', style: TextStyle(color: _muted, fontSize: 13)))
        else
          ...widget.controller.veterinaryServices.map((service) => Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE3EAE4))),
            child: Row(children: [
              const CircleAvatar(backgroundColor: Color(0xFFEAF3EC), child: Icon(Icons.medical_services_outlined, color: _brand)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(service['name']?.toString() ?? 'Service', style: const TextStyle(color: _ink, fontWeight: FontWeight.w800)),
                Text('KES ${service['price']} · ${service['duration_minutes']} minutes · ${service['active'] == true ? 'Active' : 'Hidden'}', style: const TextStyle(color: _muted, fontSize: 12)),
                if ((service['description'] ?? '').toString().isNotEmpty) Text(service['description'].toString(), style: const TextStyle(color: _muted, fontSize: 12)),
              ])),
              IconButton(tooltip: 'Edit service', onPressed: widget.controller.busy ? null : () => _editService(service), icon: const Icon(Icons.edit_outlined)),
            ]),
          )),
        const SizedBox(height: 24),
        const Text('Weekly working hours', style: TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('Choose the days and hours when farmers can book appointments.', style: TextStyle(color: _muted, fontSize: 12)),
        ...List.generate(7, (index) {
          final day = _days[index];
          final enabled = day['enabled'] == true;
          return Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE3EAE4))),
            child: Column(children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_dayNames[index], style: const TextStyle(color: _ink, fontWeight: FontWeight.w700)),
                subtitle: Text(enabled ? '${day['start_time']} – ${day['end_time']}' : 'Closed'),
                value: enabled,
                onChanged: (value) => setState(() => day['enabled'] = value),
              ),
              if (enabled) Row(children: [
                Expanded(child: OutlinedButton.icon(onPressed: () => _pickTime(index, 'start_time'), icon: const Icon(Icons.access_time, size: 16), label: Text('From ${day['start_time']}'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(onPressed: () => _pickTime(index, 'end_time'), icon: const Icon(Icons.access_time, size: 16), label: Text('Until ${day['end_time']}'))),
              ]),
            ]),
          );
        }),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: widget.controller.busy ? null : () => widget.controller.saveWeeklyAvailability(_days),
          icon: const Icon(Icons.save_outlined),
          label: const Text('Save weekly hours'),
        )),
        const SizedBox(height: 24),
        Row(children: [
          const Expanded(child: Text('Blocked dates & holidays', style: TextStyle(color: _ink, fontSize: 18, fontWeight: FontWeight.w800))),
          IconButton(tooltip: 'Block a date', onPressed: widget.controller.busy ? null : _blockDate, icon: const Icon(Icons.event_busy_outlined)),
        ]),
        const Text('Blocked dates override your normal weekly schedule.', style: TextStyle(color: _muted, fontSize: 12)),
        if (widget.controller.availabilityExceptions.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('No special dates configured.', style: TextStyle(color: _muted, fontSize: 13)))
        else
          ...widget.controller.availabilityExceptions.map((item) => ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_busy_outlined, color: _brand),
            title: Text(item['exception_date']?.toString() ?? ''),
            subtitle: Text(item['reason']?.toString().isNotEmpty == true ? item['reason'].toString() : 'Unavailable'),
            trailing: IconButton(tooltip: 'Remove blocked date', onPressed: widget.controller.busy ? null : () => widget.controller.removeAvailabilityException(item['id'].toString()), icon: const Icon(Icons.delete_outline)),
          )),
      ],
    ),
  );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({required this.controller, super.key});
  final AppController controller;

  @override
  Widget build(BuildContext context) => AppPageFrame(
    title: 'Professional profile',
    subtitle: 'Your veterinary credentials and account details.',
    onProfile: null,
    leading: IconButton(
      onPressed: () {
        if (!controller.hasActiveSubscription) {
          controller.loadPlans();
        } else {
          controller.openHome();
        }
      },
      icon: const Icon(Icons.arrow_back),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1E6042), Color(0xFF39845A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 37,
                backgroundColor: Colors.white.withValues(alpha: .18),
                child: Text(
                  _initialFor(controller.veterinarian['name']?.toString()),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                controller.veterinarian['name']?.toString() ?? 'Veterinarian',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                controller.veterinarian['clinic_name']?.toString() ??
                    'Veterinary practice',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFE2F3E7), fontSize: 12),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Text(
                  'APPROVED PROFESSIONAL',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'PERSONAL CONTACT',
          style: TextStyle(
            color: _ink,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: .7,
          ),
        ),
        const SizedBox(height: 8),
        InfoTile(
          icon: Icons.person_outline,
          label: 'Name',
          value: controller.veterinarian['name']?.toString() ?? '—',
        ),
        InfoTile(
          icon: Icons.email_outlined,
          label: 'Email',
          value: controller.veterinarian['email']?.toString() ?? '—',
        ),
        InfoTile(
          icon: Icons.phone_outlined,
          label: 'Phone',
          value: controller.veterinarian['phone']?.toString() ?? '—',
        ),
        const SizedBox(height: 18),
        const Text(
          'PRACTICE CREDENTIALS',
          style: TextStyle(
            color: _ink,
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: .7,
          ),
        ),
        const SizedBox(height: 8),
        InfoTile(
          icon: Icons.badge_outlined,
          label: 'License number',
          value: controller.veterinarian['license_number']?.toString() ?? '—',
        ),
        InfoTile(
          icon: Icons.local_hospital_outlined,
          label: 'Practice',
          value: controller.veterinarian['clinic_name']?.toString() ?? '—',
        ),
        InfoTile(
          icon: Icons.location_on_outlined,
          label: 'County',
          value: controller.veterinarian['county']?.toString() ?? '—',
        ),
        InfoTile(
          icon: Icons.medical_information_outlined,
          label: 'Specialization',
          value:
              controller.veterinarian['specialization']?.toString() ??
              'Not provided',
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F6F1),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFDCE9DE)),
          ),
          child: Row(
            children: [
              const Icon(Icons.workspace_premium_outlined, color: _brand),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Subscription status',
                      style: TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      controller.hasActiveSubscription
                          ? 'Active'
                          : 'Renewal required',
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                    Text(
                      'Expires ${controller.veterinarian['subscription_expires_at']?.toString().split('T').first ?? '—'}',
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        OutlinedButton.icon(
          onPressed: controller.logout,
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFF9F312C),
            side: const BorderSide(color: Color(0xFFE7CACA)),
            minimumSize: const Size.fromHeight(52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
        ),
      ],
    ),
  );
}

class FormPageFrame extends StatelessWidget {
  const FormPageFrame({
    required this.title,
    required this.subtitle,
    required this.child,
    required this.onBack,
    super.key,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      leading: IconButton(
        onPressed: onBack,
        icon: const Icon(Icons.arrow_back),
      ),
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 36),
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                style: const TextStyle(color: _muted, height: 1.45),
              ),
              const SizedBox(height: 24),
              child,
            ],
          ),
        ),
      ),
    ),
  );
}

class AppPageFrame extends StatelessWidget {
  const AppPageFrame({
    required this.title,
    required this.subtitle,
    required this.child,
    required this.onProfile,
    this.leading,
    super.key,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final VoidCallback? onProfile;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: leading,
      title: const Text(
        'Veterinarian',
        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
      ),
      actions: [
        if (onProfile != null)
          IconButton(
            tooltip: 'Profile',
            onPressed: onProfile,
            icon: const Icon(Icons.account_circle_outlined),
          ),
      ],
      backgroundColor: Colors.transparent,
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 32),
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(subtitle, style: const TextStyle(color: _muted)),
              const SizedBox(height: 22),
              child,
            ],
          ),
        ),
      ),
    ),
  );
}

class StatusPageFrame extends StatelessWidget {
  const StatusPageFrame({
    required this.icon,
    required this.title,
    required this.message,
    required this.button,
    required this.onPressed,
    this.secondButton,
    this.onSecondPressed,
    this.color = _brand,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String button;
  final VoidCallback onPressed;
  final String? secondButton;
  final VoidCallback? onSecondPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 86,
                  height: 86,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 40, color: color),
                ),
                const SizedBox(height: 24),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted, height: 1.5),
                ),
                const SizedBox(height: 28),
                PrimaryButton(
                  label: button,
                  icon: Icons.arrow_forward,
                  onPressed: onPressed,
                ),
                if (secondButton != null && onSecondPressed != null) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: onSecondPressed,
                    child: Text(secondButton!),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    icon: Icon(icon),
    label: Text(label),
    style: FilledButton.styleFrom(
      backgroundColor: _brand,
      foregroundColor: Colors.white,
      minimumSize: const Size.fromHeight(54),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ),
  );
}

class InfoTile extends StatelessWidget {
  const InfoTile({
    required this.icon,
    required this.label,
    required this.value,
    super.key,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: const Color(0xFFE3EAE4)),
    ),
    child: Row(
      children: [
        Icon(icon, color: _brand),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

String _initialFor(String? name) {
  final value = name?.trim() ?? '';
  return value.isEmpty
      ? 'V'
      : String.fromCharCode(value.runes.first).toUpperCase();
}
