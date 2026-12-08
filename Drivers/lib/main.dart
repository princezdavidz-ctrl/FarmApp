import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'api.dart';

const _offlineDemoEnabled =
    kDebugMode && bool.fromEnvironment('FARMAPP_ENABLE_OFFLINE_DEMO_LOGIN');
const _offlineDemoEmail = 'test@exampl.com';
const _offlineDemoPassword = 'Password@123';

void main() => runApp(const FarmAppDriverApp());

enum DriverPage { welcome, register, pending, login, otp, plans, payment, home }

class DriverController extends ChangeNotifier {
  DriverController() : api = DriverApi();

  static const _storage = FlutterSecureStorage();
  static const _accessKey = 'driver_access_token';
  static const _refreshKey = 'driver_refresh_token';
  static const _applicationKey = 'driver_application_reference';

  final DriverApi api;
  DriverPage page = DriverPage.welcome;
  Map<String, dynamic> driver = {};
  List<Map<String, dynamic>> plans = [];
  List<Map<String, dynamic>> transportRequests = [];
  List<Map<String, dynamic>> deliveryHistory = [];
  Map<String, dynamic> deliverySummary = {};
  String? deliveryHistoryWarning;
  int deliveryHistoryPage = 1;
  int deliveryHistoryLastPage = 1;
  bool loadingMoreDeliveryHistory = false;
  Map<String, dynamic> earningsSummary = {};
  List<Map<String, dynamic>> earningsRecords = [];
  String? earningsWarning;
  Map<String, dynamic>? activeTransportRequest;
  String? reference;
  String? challengeId;
  String? otpDestination;
  String? paymentId;
  bool busy = false;
  bool isOfflineDemo = false;
  String? error;
  StreamSubscription<Position>? _locationSubscription;
  Timer? _locationHeartbeat;
  Timer? _requestPollingTimer;
  bool _refreshingLocation = false;
  bool _refreshingRequests = false;
  bool _appResumed = true;
  DateTime? requestsUpdatedAt;
  String? requestRefreshWarning;

  LatLng get position {
    final lat = double.tryParse(driver['latitude']?.toString() ?? '');
    final lng = double.tryParse(driver['longitude']?.toString() ?? '');
    if (lat == null || lng == null) return const LatLng(-1.286389, 36.817223);
    return LatLng(lat, lng);
  }

  bool get isAvailable => driver['available'] == true;

  Future<void> initialize() async {
    final token = await _storage.read(key: _accessKey);
    final refreshToken = await _storage.read(key: _refreshKey);
    if (token != null || refreshToken != null) {
      api.setAccessToken(token);
      try {
        await _loadProfile();
        notifyListeners();
        return;
      } catch (profileError) {
        if (refreshToken != null) {
          try {
            final refreshed = await api.refresh(refreshToken);
            final newAccess = refreshed['access_token']?.toString();
            final newRefresh = refreshed['refresh_token']?.toString();
            if (newAccess == null ||
                newAccess.isEmpty ||
                newRefresh == null ||
                newRefresh.isEmpty) {
              throw const FormatException(
                'The server could not refresh your sign-in.',
              );
            }
            api.setAccessToken(newAccess);
            await _storage.write(key: _accessKey, value: newAccess);
            await _storage.write(key: _refreshKey, value: newRefresh);
            await _loadProfile();
            notifyListeners();
            return;
          } catch (refreshError) {
            error = refreshError.toString().replaceFirst('Exception: ', '');
          }
        } else {
          error = profileError.toString().replaceFirst('Exception: ', '');
        }
        api.setAccessToken(null);
        await _storage.delete(key: _accessKey);
        await _storage.delete(key: _refreshKey);
        page = DriverPage.login;
        notifyListeners();
        return;
      }
    }
    reference = await _storage.read(key: _applicationKey);
    if (reference != null) {
      page = DriverPage.pending;
      notifyListeners();
      await checkApproval();
    } else {
      notifyListeners();
    }
  }

  void openPage(DriverPage next) {
    error = null;
    page = next;
    notifyListeners();
  }

  Future<void> submitApplication(Map<String, dynamic> data) async {
    await _run(() async {
      final result = await api.apply(data);
      reference = _map(result['application'])['reference']?.toString();
      if (reference == null || reference!.isEmpty) {
        throw const FormatException(
          'The server did not return an application reference.',
        );
      }
      await _storage.write(key: _applicationKey, value: reference);
      page = DriverPage.pending;
    });
  }

  Future<void> checkApproval() async {
    final savedReference = reference;
    if (savedReference == null || savedReference.isEmpty) return;
    await _run(() async {
      final application = _map(
        (await api.applicationStatus(savedReference))['application'],
      );
      switch (application['status']) {
        case 'approved':
          await _storage.delete(key: _applicationKey);
          page = DriverPage.login;
          error = 'Your driver application is approved. Sign in to continue.';
        case 'rejected':
          error =
              application['review_note']?.toString() ??
              'Your application was not approved. Please contact support.';
        case 'pending':
          error = null;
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
      driver = {
        'status': 'approved',
        'name': 'Demo Driver',
        'email': _offlineDemoEmail,
        'phone': '+254700000001',
        'license_number': 'DEMO-DRIVER',
        'vehicle_registration': 'DEMO 001',
        'service_types': ['herd', 'supplies'],
        'available': false,
        'latitude': -1.286389,
        'longitude': 36.817223,
        'subscription_expires_at': DateTime.now()
            .add(const Duration(days: 365))
            .toIso8601String(),
      };
      plans = [];
      transportRequests = [];
      activeTransportRequest = null;
      deliverySummary = {'completed_deliveries': 0, 'completed_last_30_days': 0, 'active_deliveries': 0};
      page = DriverPage.home;
      error = null;
      notifyListeners();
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
      page = DriverPage.otp;
    });
  }

  Future<void> verifyOtp(String code) async {
    final challenge = challengeId;
    if (challenge == null) return;
    await _run(() async {
      final result = await api.verifyOtp(challenge, code.trim());
      final access = result['access_token']?.toString();
      final refresh = result['refresh_token']?.toString();
      if (access == null ||
          access.isEmpty ||
          refresh == null ||
          refresh.isEmpty) {
        throw const FormatException(
          'The server did not return valid sign-in tokens.',
        );
      }
      api.setAccessToken(access);
      await _storage.write(key: _accessKey, value: access);
      await _storage.write(key: _refreshKey, value: refresh);
      await _loadProfile();
    });
  }

  Future<void> loadPlans() async {
    await _run(() async {
      await _loadProfile();
      if (driver['status'] != 'approved') {
        throw const FormatException(
          'Your driver account must be approved before subscribing.',
        );
      }
      plans = await api.plans();
      if (plans.isEmpty) {
        throw const FormatException(
          'No driver subscription plans are available. Please contact support.',
        );
      }
      page = DriverPage.plans;
    });
  }

  Future<void> startPayment(String plan, String phone) async {
    await _run(() async {
      final response = await api.requestPayment(plan, phone);
      paymentId = _map(response['payment'])['id']?.toString();
      if (paymentId == null || paymentId!.isEmpty) {
        throw const FormatException(
          'The server did not return a payment reference.',
        );
      }
      page = DriverPage.payment;
    });
  }

  Future<void> checkPayment() async {
    final id = paymentId;
    if (id == null) return;
    await _run(() async {
      final payment = _map((await api.payment(id))['payment']);
      if (payment['status'] == 'paid') {
        await _loadProfile();
        if (!hasActiveSubscription) {
          throw const FormatException(
            'Payment was received but account activation is still pending.',
          );
        }
        page = DriverPage.home;
      } else if (payment['status'] == 'failed') {
        throw FormatException(
          payment['result_description']?.toString() ??
              'M-Pesa did not complete this payment. You can try again.',
        );
      }
    });
  }

  Future<void> toggleAvailability() async {
    await _run(() async {
      final available = !isAvailable;
      if (!available) await _stopLocationUpdates();
      Position? current;
      if (available) current = await _currentPosition();
      final location = current == null
          ? position
          : LatLng(current.latitude, current.longitude);
      final response = await api.updateLocation(
        latitude: location.latitude,
        longitude: location.longitude,
        available: available,
      );
      driver = {...driver, ..._map(response['driver'])};
      if (available) {
        _startLocationUpdates();
        _syncRequestPolling();
      } else {
        _requestPollingTimer?.cancel();
        _requestPollingTimer = null;
        await refreshTransportRequests();
      }
    });
  }

  Future<void> refreshTransportRequests() async {
    if (_refreshingRequests || page != DriverPage.home) return;
    _refreshingRequests = true;
    try {
      final response = await api.transportRequests();
      transportRequests = _list(response['data']);
      final active = response['active_request'];
      activeTransportRequest = active is Map ? _map(active) : null;
      requestsUpdatedAt = DateTime.now();
      requestRefreshWarning = null;
    } catch (exception) {
      requestRefreshWarning = exception.toString().replaceFirst(
        'Exception: ',
        '',
      );
    } finally {
      _refreshingRequests = false;
      notifyListeners();
    }
  }

  Future<void> loadEarnings() async {
    if (isOfflineDemo) {
      earningsSummary = {'gross_total': 0, 'commission_total': 0, 'net_total': 0, 'pending_review': 0, 'approved_unpaid': 0, 'paid_total': 0};
      earningsRecords = [];
      earningsWarning = null;
      notifyListeners();
      return;
    }
    try {
      final response = await api.earnings();
      earningsSummary = _map(response['summary']);
      earningsRecords = _list(response['data']);
      earningsWarning = null;
    } catch (exception) {
      earningsWarning = exception.toString().replaceFirst('Exception: ', '');
    }
    notifyListeners();
  }

  Future<void> loadDeliveryHistory({bool loadMore = false}) async {
    if (isOfflineDemo) {
      deliveryHistory = [];
      deliverySummary = {'completed_deliveries': 0, 'completed_last_30_days': 0, 'active_deliveries': 0};
      deliveryHistoryWarning = null;
      deliveryHistoryPage = 1;
      deliveryHistoryLastPage = 1;
      notifyListeners();
      return;
    }
    if (loadingMoreDeliveryHistory) return;
    final requestedPage = loadMore ? deliveryHistoryPage + 1 : 1;
    if (loadMore && requestedPage > deliveryHistoryLastPage) return;
    loadingMoreDeliveryHistory = true;
    notifyListeners();
    try {
      final response = await api.deliveryHistory(page: requestedPage);
      final items = _list(response['data']);
      deliveryHistory = loadMore ? [...deliveryHistory, ...items] : items;
      deliverySummary = _map(response['summary']);
      final meta = _map(response['meta']);
      deliveryHistoryPage = int.tryParse(meta['current_page']?.toString() ?? '') ?? requestedPage;
      deliveryHistoryLastPage = int.tryParse(meta['last_page']?.toString() ?? '') ?? requestedPage;
      deliveryHistoryWarning = null;
    } catch (exception) {
      deliveryHistoryWarning = exception.toString().replaceFirst('Exception: ', '');
    } finally {
      loadingMoreDeliveryHistory = false;
      notifyListeners();
    }
  }

  Future<void> acceptTransportRequest(String id) async {
    await _run(() async {
      final response = await api.acceptTransportRequest(id);
      activeTransportRequest = _map(response['data']);
      transportRequests = transportRequests
          .where((request) => request['id']?.toString() != id)
          .toList();
    });
  }

  Future<void> startTransportRequest() async {
    final request = activeTransportRequest;
    if (request == null || request['status'] != 'accepted') return;
    await _run(() async {
      final response = await api.updateTransportRequestStatus(
        request['id'].toString(),
        'in_transit',
      );
      activeTransportRequest = _map(response['data']);
    });
  }

  Future<void> arriveAtDelivery() async {
    final request = activeTransportRequest;
    if (request == null || request['status'] != 'in_transit') return;
    await _run(() async {
      final response = await api.updateTransportRequestStatus(
        request['id'].toString(),
        'arrived',
      );
      activeTransportRequest = _map(response['data']);
    });
  }

  Future<void> completeTransportRequest(String confirmation) async {
    final request = activeTransportRequest;
    if (request == null || request['status'] != 'arrived') return;
    await _run(() async {
      await api.updateTransportRequestStatus(
        request['id'].toString(),
        'completed',
        deliveryConfirmation: confirmation,
      );
      activeTransportRequest = null;
      await refreshTransportRequests();
      await loadDeliveryHistory();
    });
  }

  void _syncRequestPolling() {
    _requestPollingTimer?.cancel();
    _requestPollingTimer = null;
    if (!_appResumed ||
        page != DriverPage.home ||
        !isAvailable ||
        isOfflineDemo)
      return;
    unawaited(refreshTransportRequests());
    _requestPollingTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(refreshTransportRequests()),
    );
  }

  void handleLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (!_appResumed) {
      _requestPollingTimer?.cancel();
      _requestPollingTimer = null;
      _locationHeartbeat?.cancel();
      _locationHeartbeat = null;
      unawaited(_locationSubscription?.cancel());
      _locationSubscription = null;
    } else if (isAvailable && page == DriverPage.home) {
      _startLocationUpdates();
      _syncRequestPolling();
    }
  }

  void _startLocationUpdates() {
    unawaited(_locationSubscription?.cancel());
    _locationHeartbeat?.cancel();
    if (!_appResumed || !isAvailable) return;
    _locationHeartbeat = Timer.periodic(
      const Duration(minutes: 5),
      (_) => unawaited(_refreshOnlineLocation()),
    );
    _locationSubscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 50,
          ),
        ).listen(
          (position) async {
            try {
              final response = await api.updateLocation(
                latitude: position.latitude,
                longitude: position.longitude,
                available: true,
              );
              driver = {...driver, ..._map(response['driver'])};
              notifyListeners();
            } catch (exception) {
              error = exception.toString().replaceFirst('Exception: ', '');
              notifyListeners();
            }
          },
          onError: (Object exception) {
            error = 'Location updates stopped: $exception';
            notifyListeners();
          },
        );
  }

  Future<void> _refreshOnlineLocation() async {
    if (_refreshingLocation || !isAvailable) return;
    _refreshingLocation = true;
    try {
      final current = await _currentPosition();
      final response = await api.updateLocation(
        latitude: current.latitude,
        longitude: current.longitude,
        available: true,
      );
      driver = {...driver, ..._map(response['driver'])};
      notifyListeners();
    } catch (exception) {
      error = exception.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    } finally {
      _refreshingLocation = false;
    }
  }

  Future<void> _stopLocationUpdates() async {
    await _locationSubscription?.cancel();
    _locationSubscription = null;
    _locationHeartbeat?.cancel();
    _locationHeartbeat = null;
  }

  Future<Position> _currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const FormatException('Turn on location services to go online.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const FormatException(
        'Allow location access to appear on the driver map.',
      );
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
  }

  Future<void> logout() async {
    await _run(() async {
      try {
        await _stopLocationUpdates();
        if (!isOfflineDemo && isAvailable && hasActiveSubscription) {
          await api.updateLocation(
            latitude: position.latitude,
            longitude: position.longitude,
            available: false,
          );
        }
        if (!isOfflineDemo) await api.logout();
      } finally {
        api.setAccessToken(null);
        await _stopLocationUpdates();
        await _storage.delete(key: _accessKey);
        await _storage.delete(key: _refreshKey);
        driver = {};
        isOfflineDemo = false;
        page = DriverPage.login;
      }
    });
  }

  bool get hasActiveSubscription {
    final expiry = DateTime.tryParse(
      driver['subscription_expires_at']?.toString() ?? '',
    );
    return expiry != null && expiry.isAfter(DateTime.now());
  }

  Future<void> _loadProfile() async {
    driver = _map((await api.profile())['driver']);
    switch (driver['status']) {
      case 'pending':
        reference = driver['reference']?.toString();
        if (reference != null) {
          await _storage.write(key: _applicationKey, value: reference);
        }
        page = DriverPage.pending;
      case 'rejected':
        page = DriverPage.pending;
      case 'approved':
        await _storage.delete(key: _applicationKey);
        if (hasActiveSubscription) {
          page = DriverPage.home;
          if (isAvailable) _startLocationUpdates();
          _syncRequestPolling();
          unawaited(loadDeliveryHistory());
        } else {
          plans = await api.plans();
          page = DriverPage.plans;
          if (plans.isEmpty) {
            throw const FormatException(
              'No driver subscription plans are available. Please contact support.',
            );
          }
        }
      default:
        throw const FormatException(
          'The server returned an unknown driver account status.',
        );
    }
  }

  @override
  void dispose() {
    unawaited(_locationSubscription?.cancel());
    _locationHeartbeat?.cancel();
    _requestPollingTimer?.cancel();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } on FormatException catch (exception) {
      error = exception.message;
    } catch (exception) {
      error = exception.toString().replaceFirst('Exception: ', '');
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  static Map<String, dynamic> _map(dynamic value) {
    if (value is! Map) return <String, dynamic>{};
    return value.map((key, value) => MapEntry('$key', value));
  }

  static List<Map<String, dynamic>> _list(dynamic value) {
    if (value is! List) return <Map<String, dynamic>>[];
    return value.whereType<Map>().map(_map).toList();
  }
}

class FarmAppDriverApp extends StatefulWidget {
  const FarmAppDriverApp({super.key});

  @override
  State<FarmAppDriverApp> createState() => _FarmAppDriverAppState();
}

class _FarmAppDriverAppState extends State<FarmAppDriverApp>
    with WidgetsBindingObserver {
  late final DriverController controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    controller = DriverController();
    unawaited(controller.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    controller.handleLifecycleState(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) => MaterialApp(
      title: 'Driver',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: _brand),
        scaffoldBackgroundColor: const Color(0xFFF5F8F5),
      ),
      home: _buildPage(),
    ),
  );

  Widget _buildPage() {
    final page = switch (controller.page) {
      DriverPage.welcome => WelcomePage(controller: controller),
      DriverPage.register => RegistrationPage(controller: controller),
      DriverPage.pending => PendingPage(controller: controller),
      DriverPage.login => LoginPage(controller: controller),
      DriverPage.otp => OtpPage(controller: controller),
      DriverPage.plans => PlansPage(controller: controller),
      DriverPage.payment => PaymentPage(controller: controller),
      DriverPage.home => DriverShell(controller: controller),
    };
    return Stack(
      children: [
        page,
        if (controller.busy)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x44000000),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
        if (controller.requestRefreshWarning != null &&
            controller.page == DriverPage.home)
          Positioned(
            left: 16,
            right: 16,
            top: 12,
            child: Material(
              color: const Color(0xFFFFE8C2),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Transport requests may be outdated: ${controller.requestRefreshWarning!}',
                  style: const TextStyle(color: Color(0xFF744500)),
                ),
              ),
            ),
          ),
        if (controller.error case final message?)
          Positioned(
            left: 16,
            right: 16,
            bottom: 18,
            child: Material(
              color: const Color(0xFF9F312C),
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  message,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

const _brand = Color(0xFF2D648A);
const _ink = Color(0xFF18231C);
const _muted = Color(0xFF66746A);

class WelcomePage extends StatelessWidget {
  const WelcomePage({required this.controller, super.key});
  final DriverController controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F8F5),
    body: SafeArea(
      child: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.local_shipping_rounded,
                          color: _brand,
                          size: 23,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'FarmApp',
                        style: TextStyle(
                          color: _ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE7F0E8),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: const Text(
                          'DRIVER PARTNER',
                          style: TextStyle(
                            color: _brand,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: .5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Driver',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    height: 210,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE3F0E5), Color(0xFFD3E6D8)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned(
                          top: 28,
                          right: 30,
                          child: Icon(
                            Icons.route_rounded,
                            size: 48,
                            color: _brand.withValues(alpha: .22),
                          ),
                        ),
                        Positioned(
                          bottom: 26,
                          left: 28,
                          child: Icon(
                            Icons.location_on_rounded,
                            size: 38,
                            color: _brand.withValues(alpha: .28),
                          ),
                        ),
                        Container(
                          width: 150,
                          height: 150,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .72),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.local_shipping_rounded,
                            size: 92,
                            color: _brand,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),
                  const Text(
                    'Move farms forward.',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      height: 1.12,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Join the FarmApp driver network. Deliver livestock and farm supplies safely, track requests, and keep every delivery moving.',
                    style: TextStyle(color: _muted, fontSize: 14, height: 1.55),
                  ),
                  const SizedBox(height: 22),
                  const _DriverWelcomeFeature(
                    icon: Icons.verified_user_outlined,
                    title: 'Verified driver network',
                    detail: 'Register your vehicle and transport services',
                  ),
                  const SizedBox(height: 12),
                  const _DriverWelcomeFeature(
                    icon: Icons.map_outlined,
                    title: 'Live transport coordination',
                    detail: 'Receive requests and update delivery progress',
                  ),
                  const SizedBox(height: 26),
                  _PrimaryButton(
                    label: 'Register as a driver',
                    onPressed: () => controller.openPage(DriverPage.register),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => controller.openPage(DriverPage.login),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _brand,
                      minimumSize: const Size.fromHeight(52),
                      side: const BorderSide(color: Color(0xFFD5E1D7)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: const Text(
                      'Sign in',
                      style: TextStyle(fontWeight: FontWeight.w700),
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
}

class _DriverWelcomeFeature extends StatelessWidget {
  const _DriverWelcomeFeature({
    required this.icon,
    required this.title,
    required this.detail,
  });
  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: _brand, size: 21),
      ),
      const SizedBox(width: 11),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: _ink,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 3),
            Text(detail, style: const TextStyle(color: _muted, fontSize: 11)),
          ],
        ),
      ),
    ],
  );
}

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({required this.controller, super.key});
  final DriverController controller;

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final form = GlobalKey<FormState>();
  final fields = List.generate(9, (_) => TextEditingController());
  final services = <String>{'herd'};
  bool hidePassword = true;

  @override
  void dispose() {
    for (final field in fields) {
      field.dispose();
    }
    _capacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormScaffold(
    title: 'Driver registration',
    subtitle: 'Tell us about you, your vehicle, and what you can transport.',
    child: Form(
      key: form,
      child: Column(
        children: [
          _Input(fields[0], 'Full name'),
          _Input(
            fields[1],
            'Email address',
            keyboard: TextInputType.emailAddress,
          ),
          _Input(fields[2], 'Phone number', keyboard: TextInputType.phone),
          _Input(
            fields[3],
            'Password',
            obscure: hidePassword,
            suffix: IconButton(
              onPressed: () => setState(() => hidePassword = !hidePassword),
              icon: Icon(
                hidePassword ? Icons.visibility : Icons.visibility_off,
              ),
            ),
          ),
          _Input(fields[4], 'Confirm password', obscure: true),
          _Input(fields[5], 'Driver licence number'),
          _Input(fields[6], 'County'),
          _Input(fields[7], 'Vehicle type (e.g. pickup, lorry)'),
          _Input(fields[8], 'Vehicle registration number'),
          _Input(_capacity, 'Animal capacity / load details'),
          const Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Transport services',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Herd / livestock transport'),
              value: services.contains('herd'),
              onChanged: (value) => setState(() {
                if (value == true) {
                  services.add('herd');
                } else {
                  services.remove('herd');
                }
              }),
            ),
          ),
          Material(
            color: Colors.transparent,
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Animal supplies transport'),
              value: services.contains('supplies'),
              onChanged: (value) => setState(() {
                if (value == true) {
                  services.add('supplies');
                } else {
                  services.remove('supplies');
                }
              }),
            ),
          ),
          const SizedBox(height: 12),
          _PrimaryButton(
            label: 'Submit for verification',
            onPressed: () {
              if (services.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Choose at least one transport service.'),
                  ),
                );
                return;
              }
              if (!form.currentState!.validate()) return;
              if (fields[3].text != fields[4].text) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Passwords do not match.')),
                );
                return;
              }
              widget.controller.submitApplication({
                'name': fields[0].text.trim(),
                'email': fields[1].text.trim(),
                'phone': fields[2].text.trim(),
                'password': fields[3].text,
                'password_confirmation': fields[4].text,
                'driver_license_number': fields[5].text.trim(),
                'county': fields[6].text.trim(),
                'vehicle_type': fields[7].text.trim(),
                'vehicle_registration_number': fields[8].text.trim(),
                'capacity_description': _capacity.text.trim(),
                'service_types': services.toList(),
              });
            },
          ),
        ],
      ),
    ),
  );

  final _capacity = TextEditingController();
}

class PendingPage extends StatelessWidget {
  const PendingPage({required this.controller, super.key});
  final DriverController controller;

  @override
  Widget build(BuildContext context) => _StatusScaffold(
    icon: Icons.fact_check_outlined,
    title: 'Application under review',
    message:
        'Our team will verify your driver licence and vehicle details. You can check for an update here.',
    button: 'Check approval status',
    onPressed: controller.checkApproval,
  );
}

class LoginPage extends StatefulWidget {
  const LoginPage({required this.controller, super.key});
  final DriverController controller;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final identifier = TextEditingController();
  final password = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (_offlineDemoEnabled) {
      identifier.text = _offlineDemoEmail;
      password.text = _offlineDemoPassword;
    }
  }

  @override
  void dispose() {
    identifier.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormScaffold(
    title: 'Welcome back',
    subtitle: 'Sign in to open your driver map.',
    child: Column(
      children: [
        _Input(identifier, 'Email or phone'),
        _Input(password, 'Password', obscure: true),
        _PrimaryButton(
          label: 'Continue',
          onPressed: () =>
              widget.controller.beginLogin(identifier.text, password.text),
        ),
        if (_offlineDemoEnabled) ...[
          const SizedBox(height: 12),
          const Text(
            'Development demo · local access only',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
          _PrimaryButton(
            label: 'Continue with offline demo',
            onPressed: () =>
                widget.controller.beginLogin(identifier.text, password.text),
          ),
        ],
      ],
    ),
  );
}

class OtpPage extends StatefulWidget {
  const OtpPage({required this.controller, super.key});
  final DriverController controller;

  @override
  State<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends State<OtpPage> {
  final code = TextEditingController();

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormScaffold(
    title: 'Verify your sign-in',
    subtitle:
        'Enter the one-time code sent to ${widget.controller.otpDestination ?? 'your contact'}.',
    child: Column(
      children: [
        _Input(code, 'Verification code', keyboard: TextInputType.number),
        _PrimaryButton(
          label: 'Verify and sign in',
          onPressed: () => widget.controller.verifyOtp(code.text),
        ),
      ],
    ),
  );
}

class PlansPage extends StatefulWidget {
  const PlansPage({required this.controller, super.key});
  final DriverController controller;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  final phone = TextEditingController();
  String? selected;

  @override
  void dispose() {
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FormScaffold(
    title: 'Choose your driver plan',
    subtitle:
        'Activate your approved driver account with a secure M-Pesa payment. Your location becomes visible to customers after payment is confirmed.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF3EC),
            borderRadius: BorderRadius.circular(18),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified_user_outlined, color: _brand, size: 24),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Your driver application is approved. Select a plan below to activate your account.',
                  style: TextStyle(
                    color: _ink,
                    height: 1.45,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'AVAILABLE PLANS',
          style: TextStyle(
            color: _muted,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 10),
        ...widget.controller.plans.map((plan) {
          final code = plan['code'].toString();
          final isSelected = selected == code;
          final currency = plan['currency']?.toString() ?? 'KES';
          final amount = plan['amount']?.toString() ?? '—';
          final days = plan['duration_days']?.toString() ?? '—';
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: isSelected ? const Color(0xFFEAF3EC) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => setState(() => selected = code),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isSelected ? _brand : const Color(0xFFE1E9E2),
                      width: isSelected ? 1.7 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFFF1F5F1),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.workspace_premium_outlined,
                          color: isSelected ? _brand : _muted,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              plan['name']?.toString() ?? code,
                              style: const TextStyle(
                                color: _ink,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '$days days of driver access',
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Text(
                              '$currency $amount',
                              style: const TextStyle(
                                color: _brand,
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        isSelected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: isSelected ? _brand : _muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 14),
        const Text(
          'PAYMENT DETAILS',
          style: TextStyle(
            color: _muted,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 10),
        _Input(phone, 'M-Pesa phone number', keyboard: TextInputType.phone),
        const SizedBox(height: 4),
        _PrimaryButton(
          label: selected == null
              ? 'Select a plan to continue'
              : 'Continue with M-Pesa',
          onPressed: selected == null
              ? null
              : () => widget.controller.startPayment(selected!, phone.text),
        ),
        const SizedBox(height: 12),
        const Text(
          'You will receive an M-Pesa prompt on your phone. Your account activates only after the payment is confirmed by FarmApp.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _muted, fontSize: 11, height: 1.45),
        ),
      ],
    ),
  );
}

class PaymentPage extends StatelessWidget {
  const PaymentPage({required this.controller, super.key});
  final DriverController controller;

  @override
  Widget build(BuildContext context) => _FormScaffold(
    title: 'Complete your payment',
    subtitle:
        'An M-Pesa payment request has been sent to your phone. Follow the prompt and enter your M-Pesa PIN to approve it.',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 18),
          decoration: BoxDecoration(
            color: const Color(0xFFEAF3EC),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Column(
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: Colors.white,
                child: Icon(
                  Icons.phone_android_rounded,
                  color: _brand,
                  size: 32,
                ),
              ),
              SizedBox(height: 15),
              Text(
                'Check your phone',
                style: TextStyle(
                  color: _ink,
                  fontWeight: FontWeight.w900,
                  fontSize: 19,
                ),
              ),
              SizedBox(height: 7),
              Text(
                'Approve the payment request to activate your driver subscription.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted, fontSize: 13, height: 1.45),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (controller.paymentId != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2EAE3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.receipt_long_outlined, color: _muted),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Payment reference',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ),
                Flexible(
                  child: Text(
                    controller.paymentId!,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 20),
        _PrimaryButton(
          label: controller.busy
              ? 'Checking payment…'
              : 'I have paid — check status',
          onPressed: controller.busy ? null : controller.checkPayment,
        ),
        const SizedBox(height: 12),
        const Text(
          'If you have not received the prompt, wait a moment before checking again. FarmApp will activate your account only after confirmation from the payment service.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _muted, fontSize: 11, height: 1.5),
        ),
      ],
    ),
  );
}

class DriverShell extends StatefulWidget {
  const DriverShell({required this.controller, super.key});

  final DriverController controller;

  @override
  State<DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends State<DriverShell> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomePage(controller: widget.controller),
      DriverRequestsPage(controller: widget.controller),
      DriverTripsPage(controller: widget.controller),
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
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'Requests',
          ),
          NavigationDestination(
            icon: Icon(Icons.route_outlined),
            selectedIcon: Icon(Icons.route),
            label: 'Trips',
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

class DriverRequestsPage extends StatelessWidget {
  const DriverRequestsPage({required this.controller, super.key});

  final DriverController controller;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Transport requests')),
    body: RefreshIndicator(
      onRefresh: controller.refreshTransportRequests,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Text(
            controller.activeTransportRequest == null
                ? 'Nearby jobs'
                : 'You have an active trip',
            style: const TextStyle(
              color: _ink,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            controller.isAvailable
                ? 'Matching jobs appear when you are online.'
                : 'Go online on the Map tab to receive requests.',
            style: const TextStyle(color: _muted),
          ),
          const SizedBox(height: 18),
          if (controller.activeTransportRequest != null)
            _TransportRequestCard(
              request: controller.activeTransportRequest!,
              active: true,
              onArrive: controller.arriveAtDelivery,
              onStart: controller.startTransportRequest,
              onComplete: () =>
                  _confirmCompleteTransportRequest(context, controller),
            )
          else if (controller.transportRequests.isNotEmpty)
            ...controller.transportRequests.map(
              (request) => _TransportRequestCard(
                request: request,
                onAccept: () =>
                    controller.acceptTransportRequest(request['id'].toString()),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE4EAE5)),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.route_outlined,
                    size: 34,
                    color: Color(0xFF8A9A90),
                  ),
                  SizedBox(height: 9),
                  Text(
                    'No transport requests yet',
                    style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'New jobs will appear here when they are available.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class DriverTripsPage extends StatelessWidget {
  const DriverTripsPage({required this.controller, super.key});

  final DriverController controller;

  @override
  Widget build(BuildContext context) {
    final active = controller.activeTransportRequest;
    return Scaffold(
      appBar: AppBar(title: const Text('Trips')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          const Text(
            'Active trip',
            style: TextStyle(
              color: _ink,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          if (active != null)
            _TransportRequestCard(
              request: active,
              active: true,
              onArrive: controller.arriveAtDelivery,
              onStart: controller.startTransportRequest,
              onComplete: () =>
                  _confirmCompleteTransportRequest(context, controller),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE4EAE5)),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.route_outlined,
                    size: 34,
                    color: Color(0xFF8A9A90),
                  ),
                  SizedBox(height: 9),
                  Text(
                    'No active trip',
                    style: TextStyle(color: _ink, fontWeight: FontWeight.w700),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Accepted trips will appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Future<void> _confirmCompleteTransportRequest(
  BuildContext context,
  DriverController controller,
) async {
  final confirmationController = TextEditingController();
  final confirmation = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Confirm delivery'),
      content: TextField(
        controller: confirmationController,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(
          labelText: 'Delivery confirmation',
          hintText: 'Who received the order and where?',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.pop(dialogContext, confirmationController.text.trim()),
          child: const Text('Confirm'),
        ),
      ],
    ),
  );
  confirmationController.dispose();
  if (confirmation != null && confirmation.length >= 3) {
    await controller.completeTransportRequest(confirmation);
  }
}

class HomePage extends StatefulWidget {
  const HomePage({required this.controller, super.key});
  final DriverController controller;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final MapController _mapController = MapController();
  LatLng? _lastPosition;

  @override
  void didUpdateWidget(covariant HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final current = widget.controller.position;
    if (_lastPosition != current) {
      _lastPosition = current;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _mapController.move(current, 13);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final point = controller.position;
    final services = (controller.driver['service_types'] as List? ?? const [])
        .map(
          (service) => service.toString() == 'herd'
              ? 'Livestock transport'
              : 'Animal supplies',
        )
        .join(' · ');
    final name = controller.driver['name']?.toString() ?? 'Driver';

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: point,
              initialZoom: 13,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
            ),
            children: [
              if (!controller.isOfflineDemo)
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.drivers',
                ),
              MarkerLayer(
                markers: [
                  Marker(
                    point: point,
                    width: 58,
                    height: 58,
                    child: Container(
                      decoration: BoxDecoration(
                        color: controller.isAvailable
                            ? _brand
                            : Colors.blueGrey,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 10),
                        ],
                      ),
                      child: const Icon(
                        Icons.local_shipping_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x18000000),
                            blurRadius: 16,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEAF1F6),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.local_shipping_rounded,
                              color: _brand,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Welcome, $name',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _ink,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  services.isEmpty
                                      ? 'Driver workspace'
                                      : services,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    elevation: 3,
                    child: IconButton(
                      tooltip: 'Driver profile',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ProfilePage(controller: controller),
                        ),
                      ),
                      icon: const Icon(Icons.person_outline, color: _brand),
                    ),
                  ),
                ],
              ),
            ),
          ),
          DraggableScrollableSheet(
            initialChildSize: .39,
            minChildSize: .30,
            maxChildSize: .84,
            snap: true,
            snapSizes: const [.39, .68, .84],
            builder: (context, scrollController) => Container(
              decoration: const BoxDecoration(
                color: Color(0xFFF7F9F7),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x26000000),
                    blurRadius: 18,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 26),
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD3DCD5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Your availability',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: controller.isAvailable
                              ? const Color(0xFFE2F2E8)
                              : const Color(0xFFECEFED),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: controller.isAvailable
                                  ? const Color(0xFF23834D)
                                  : Colors.blueGrey,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              controller.isAvailable
                                  ? 'ONLINE'
                                  : 'You are offline',
                              style: TextStyle(
                                color: controller.isAvailable
                                    ? const Color(0xFF216B41)
                                    : _muted,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(15, 13, 10, 13),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE4EAE5)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: controller.isAvailable
                                ? const Color(0xFFE5F3E9)
                                : const Color(0xFFF0F2F1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            controller.isAvailable
                                ? Icons.radar_rounded
                                : Icons.location_off_outlined,
                            color: controller.isAvailable
                                ? const Color(0xFF27804B)
                                : _muted,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                controller.isAvailable
                                    ? 'Visible to nearby customers'
                                    : 'You are currently offline',
                                style: const TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                controller.isAvailable
                                    ? 'Matching transport requests can reach you.'
                                    : 'Go online when you are ready to accept jobs.',
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 11,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: controller.isAvailable,
                          activeThumbColor: const Color(0xFF27804B),
                          onChanged: (_) => controller.toggleAvailability(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _DriverMetricCard(
                          label: 'Completed',
                          value: '${controller.deliverySummary['completed_deliveries'] ?? 0}',
                          icon: Icons.task_alt_rounded,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: _DriverMetricCard(
                          label: 'Last 30 days',
                          value: '${controller.deliverySummary['completed_last_30_days'] ?? 0}',
                          icon: Icons.calendar_month_rounded,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: _DriverMetricCard(
                          label: 'Active',
                          value: '${controller.deliverySummary['active_deliveries'] ?? 0}',
                          icon: Icons.local_shipping_outlined,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await controller.loadDeliveryHistory();
                      if (!context.mounted) return;
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DriverDeliveryHistoryPage(controller: controller),
                        ),
                      );
                    },
                    icon: const Icon(Icons.history_rounded),
                    label: const Text('View completed delivery history'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await controller.loadEarnings();
                      if (!context.mounted) return;
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DriverEarningsPage(controller: controller),
                        ),
                      );
                    },
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    label: const Text('View earnings and payouts'),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Transport requests',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        controller.activeTransportRequest != null
                            ? '1 active'
                            : 'Nearby jobs',
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (controller.activeTransportRequest case final active?)
                    _TransportRequestCard(
                      request: active,
                      active: true,
                      onStart: controller.startTransportRequest,
                      onArrive: controller.arriveAtDelivery,
                      onComplete: () async {
                        final confirmationController = TextEditingController();
                        final confirmation = await showDialog<String>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Confirm delivery'),
                            content: TextField(
                              controller: confirmationController,
                              minLines: 2,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                labelText: 'Delivery confirmation',
                                hintText: 'Who received the order and where?',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialogContext),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(
                                  dialogContext,
                                  confirmationController.text.trim(),
                                ),
                                child: const Text('Confirm'),
                              ),
                            ],
                          ),
                        );
                        confirmationController.dispose();
                        if (confirmation != null && confirmation.length >= 3) {
                          await controller.completeTransportRequest(
                            confirmation,
                          );
                        }
                      },
                    )
                  else if (controller.transportRequests.isNotEmpty)
                    ...controller.transportRequests.map(
                      (request) => _TransportRequestCard(
                        request: request,
                        onAccept: () => controller.acceptTransportRequest(
                          request['id'].toString(),
                        ),
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE4EAE5)),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.route_outlined,
                            size: 34,
                            color: Color(0xFF8A9A90),
                          ),
                          SizedBox(height: 9),
                          Text(
                            'No transport requests yet',
                            style: TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'New jobs will appear here when they are available.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: _muted, fontSize: 12),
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


class _DriverMetricCard extends StatelessWidget {
  const _DriverMetricCard({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE4EAE5)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: _brand, size: 19),
        const SizedBox(height: 8),
        Text(value, style: const TextStyle(color: _ink, fontSize: 20, fontWeight: FontWeight.w900)),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _muted, fontSize: 10)),
      ],
    ),
  );
}

class DriverDeliveryHistoryPage extends StatelessWidget {
  const DriverDeliveryHistoryPage({required this.controller, super.key});
  final DriverController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F8F5),
      appBar: AppBar(
        title: const Text('Delivery history'),
        backgroundColor: Colors.white,
        foregroundColor: _ink,
      ),
      body: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final deliveries = controller.deliveryHistory;
          return RefreshIndicator(
        onRefresh: () => controller.loadDeliveryHistory(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (controller.deliveryHistoryWarning != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFFFE8C2), borderRadius: BorderRadius.circular(12)),
                child: Text(controller.deliveryHistoryWarning!, style: const TextStyle(color: Color(0xFF744500))),
              ),
            if (deliveries.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                child: const Column(
                  children: [
                    Icon(Icons.route_outlined, size: 38, color: _muted),
                    SizedBox(height: 10),
                    Text('No completed deliveries yet', style: TextStyle(fontWeight: FontWeight.w800, color: _ink)),
                    SizedBox(height: 5),
                    Text('Completed jobs will appear here with their delivery confirmation and completion date.', textAlign: TextAlign.center, style: TextStyle(color: _muted, fontSize: 12)),
                  ],
                ),
              )
            else
              ...deliveries.map((delivery) {
                final completed = DateTime.tryParse(delivery['completed_at']?.toString() ?? '');
                final date = completed == null ? 'Date unavailable' : MaterialLocalizations.of(context).formatMediumDate(completed.toLocal());
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE4EAE5))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.check_circle_rounded, color: Color(0xFF27804B), size: 19),
                          const SizedBox(width: 7),
                          Expanded(child: Text('Delivery #${delivery['id']}', style: const TextStyle(fontWeight: FontWeight.w800, color: _ink))),
                          Text(date, style: const TextStyle(fontSize: 11, color: _muted)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(delivery['pickup_address']?.toString() ?? 'Pickup unavailable', style: const TextStyle(color: _ink, fontSize: 12)),
                      const Padding(padding: EdgeInsets.symmetric(vertical: 4), child: Icon(Icons.south_rounded, size: 15, color: _muted)),
                      Text(delivery['destination_address']?.toString() ?? 'Destination unavailable', style: const TextStyle(color: _ink, fontSize: 12)),
                      if ((delivery['delivery_confirmation']?.toString() ?? '').isNotEmpty) ...[
                        const SizedBox(height: 9),
                        Text('Proof: ${delivery['delivery_confirmation']}', style: const TextStyle(color: _muted, fontSize: 12)),
                      ],
                      const SizedBox(height: 8),
                      Text(delivery['service_type']?.toString() == 'supplies' ? 'Farm supplies' : 'Livestock transport', style: const TextStyle(color: _brand, fontWeight: FontWeight.w700, fontSize: 11)),
                    ],
                  ),
                );
              }),
            if (controller.deliveryHistoryPage < controller.deliveryHistoryLastPage)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 18),
                child: OutlinedButton(
                  onPressed: controller.loadingMoreDeliveryHistory ? null : () => controller.loadDeliveryHistory(loadMore: true),
                  child: controller.loadingMoreDeliveryHistory
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Load more deliveries'),
                ),
              ),
          ],
        ),
      );
        },
      ),
    );
  }
}


class DriverEarningsPage extends StatelessWidget {
  const DriverEarningsPage({required this.controller, super.key});
  final DriverController controller;

  String _kes(dynamic value) {
    final amount = double.tryParse(value?.toString() ?? '') ?? 0;
    return 'KES ${amount.toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F8F5),
    appBar: AppBar(title: const Text('Earnings and payouts'), backgroundColor: Colors.white, foregroundColor: _ink),
    body: AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final summary = controller.earningsSummary;
        final records = controller.earningsRecords;
        return RefreshIndicator(
          onRefresh: controller.loadEarnings,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (controller.earningsWarning != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFFFE8C2), borderRadius: BorderRadius.circular(12)),
                  child: Text(controller.earningsWarning!, style: const TextStyle(color: Color(0xFF744500))),
                ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE4EAE5))),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Net earnings recorded', style: TextStyle(color: _muted, fontSize: 12)),
                    const SizedBox(height: 5),
                    Text(_kes(summary['net_total']), style: const TextStyle(color: _ink, fontSize: 27, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 6),
                    Text('Gross ${_kes(summary['gross_total'])} · Commission ${_kes(summary['commission_total'])}', style: const TextStyle(color: _muted, fontSize: 11)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _DriverMetricCard(label: 'Pending review', value: _kes(summary['pending_review']), icon: Icons.hourglass_top_rounded)),
                const SizedBox(width: 8),
                Expanded(child: _DriverMetricCard(label: 'Approved unpaid', value: _kes(summary['approved_unpaid']), icon: Icons.pending_actions_rounded)),
              ]),
              const SizedBox(height: 8),
              _DriverMetricCard(label: 'Paid out', value: _kes(summary['paid_total']), icon: Icons.check_circle_outline_rounded),
              const SizedBox(height: 18),
              const Text('Delivery earnings', style: TextStyle(color: _ink, fontWeight: FontWeight.w900, fontSize: 17)),
              const SizedBox(height: 10),
              if (records.isEmpty)
                Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: const Text('No delivery earnings have been recorded yet. Completed jobs appear here after Finance records and reviews the fare.', textAlign: TextAlign.center, style: TextStyle(color: _muted)),
                )
              else
                ...records.map((record) {
                  final status = record['status']?.toString() ?? 'pending_review';
                  final date = DateTime.tryParse(record['completed_at']?.toString() ?? '');
                  final label = status == 'paid' ? 'PAID' : status == 'approved' ? 'APPROVED · AWAITING PAYOUT' : 'PENDING FINANCE REVIEW';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE4EAE5))),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text('Delivery #${record['transport_request_id']}', style: const TextStyle(color: _ink, fontWeight: FontWeight.w800))),
                        Text(_kes(record['net_amount']), style: const TextStyle(color: _brand, fontWeight: FontWeight.w900)),
                      ]),
                      const SizedBox(height: 7),
                      Text('${record['service_type'] == 'supplies' ? 'Farm supplies' : 'Livestock transport'} · ${date == null ? 'Date unavailable' : MaterialLocalizations.of(context).formatMediumDate(date.toLocal())}', style: const TextStyle(color: _muted, fontSize: 11)),
                      const SizedBox(height: 8),
                      Text(label, style: TextStyle(color: status == 'paid' ? const Color(0xFF27804B) : _muted, fontSize: 10, fontWeight: FontWeight.w900)),
                      if (record['payout_reference'] != null) ...[
                        const SizedBox(height: 5),
                        Text('Payout reference: ${record['payout_reference']}', style: const TextStyle(color: _muted, fontSize: 11)),
                      ],
                      const SizedBox(height: 5),
                      Text('Gross ${_kes(record['gross_amount'])} · Commission ${_kes(record['commission_amount'])}', style: const TextStyle(color: _muted, fontSize: 11)),
                    ]),
                  );
                }),
            ],
          ),
        );
      },
    ),
  );
}

class _TransportRequestCard extends StatelessWidget {
  const _TransportRequestCard({
    required this.request,
    this.active = false,
    this.onAccept,
    this.onStart,
    this.onArrive,
    this.onComplete,
  });

  final Map<String, dynamic> request;
  final bool active;
  final VoidCallback? onAccept;
  final VoidCallback? onStart;
  final VoidCallback? onArrive;
  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context) {
    final status = request['status']?.toString() ?? 'open';
    final pickup = request['pickup_address']?.toString() ?? 'Pickup location';
    final destination =
        request['destination_address']?.toString() ?? 'Destination';
    final requester = request['requester_name']?.toString();
    final phone = request['requester_phone']?.toString();
    final load = request['load_description']?.toString();
    final distance = request['distance_km']?.toString();
    final service = request['service_type']?.toString() ?? 'Transport';
    final vehicle = request['vehicle_type']?.toString() ?? 'Vehicle';
    final statusLabel = status == 'in_transit'
        ? 'ON THE WAY'
        : status == 'arrived'
        ? 'ARRIVED'
        : status == 'accepted'
        ? 'ACCEPTED'
        : active
        ? 'ACTIVE JOB'
        : 'NEW REQUEST';
    final customerDetails = requester == null || requester.isEmpty
        ? ''
        : requester + (phone == null || phone.isEmpty ? '' : ' · $phone');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active ? const Color(0xFFBBD9C4) : const Color(0xFFE3EAE4),
          width: active ? 1.4 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0C172B1D),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2EC),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.local_shipping_rounded, color: _brand),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      service,
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      vehicle,
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? const Color(0xFFE3F2E8)
                      : const Color(0xFFF0F3F0),
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: active ? const Color(0xFF236B3D) : _muted,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: .45,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  const Icon(
                    Icons.radio_button_checked,
                    size: 16,
                    color: Color(0xFF2D8A55),
                  ),
                  Container(
                    width: 1.5,
                    height: 28,
                    color: const Color(0xFFD6E3D9),
                  ),
                  const Icon(
                    Icons.location_on_rounded,
                    size: 17,
                    color: Color(0xFFC07839),
                  ),
                ],
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PICKUP',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .7,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      pickup,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 11),
                    const Text(
                      'DESTINATION',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .7,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      destination,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if ((load != null && load.isNotEmpty) ||
              (distance != null && distance.isNotEmpty) ||
              customerDetails.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFF6F8F6),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (load != null && load.isNotEmpty)
                    _requestMeta(Icons.inventory_2_outlined, 'Load', load),
                  if (distance != null && distance.isNotEmpty)
                    _requestMeta(
                      Icons.near_me_outlined,
                      'Pickup distance',
                      '$distance km',
                    ),
                  if (customerDetails.isNotEmpty)
                    _requestMeta(
                      Icons.person_outline,
                      'Customer',
                      customerDetails,
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: active
                ? status == 'in_transit'
                      ? FilledButton.icon(
                          onPressed: onArrive,
                          icon: const Icon(Icons.place_outlined),
                          label: const Text('Mark arrival'),
                          style: _requestButtonStyle(),
                        )
                      : status == 'arrived'
                      ? FilledButton.icon(
                          onPressed: onComplete,
                          icon: const Icon(Icons.task_alt_rounded),
                          label: const Text('Confirm delivery'),
                          style: _requestButtonStyle(),
                        )
                      : FilledButton.icon(
                          onPressed: onStart,
                          icon: const Icon(Icons.navigation_rounded),
                          label: const Text('Start delivery'),
                          style: _requestButtonStyle(),
                        )
                : FilledButton.icon(
                    onPressed: onAccept,
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Accept transport request'),
                    style: _requestButtonStyle(),
                  ),
          ),
        ],
      ),
    );
  }

  static Widget _requestMeta(IconData icon, String label, String value) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 15, color: _muted),
            const SizedBox(width: 7),
            Text(
              '$label: ',
              style: const TextStyle(color: _muted, fontSize: 11),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );

  static ButtonStyle _requestButtonStyle() => FilledButton.styleFrom(
    backgroundColor: _brand,
    foregroundColor: Colors.white,
    minimumSize: const Size.fromHeight(47),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
  );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({required this.controller, super.key});
  final DriverController controller;

  @override
  Widget build(BuildContext context) {
    final driver = controller.driver;
    final services = (driver['service_types'] as List? ?? const [])
        .map(
          (service) => service.toString() == 'herd'
              ? 'Livestock transport'
              : 'Animal supplies transport',
        )
        .toList();
    final expiry = driver['subscription_expires_at']?.toString();
    final hasExpiry = expiry != null && expiry.isNotEmpty;
    return _FormScaffold(
      title: 'Your driver profile',
      subtitle: 'Manage your approved driver details and account access.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFE8F2E9), Color(0xFFF5F8F5)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFDDE9DE)),
            ),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    color: _brand,
                    size: 31,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        driver['name']?.toString() ?? 'Driver',
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        driver['phone']?.toString() ?? 'Phone not available',
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCEFE1),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Text(
                          (driver['status']?.toString() ?? 'approved')
                              .toUpperCase(),
                          style: const TextStyle(
                            color: Color(0xFF236B3D),
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: .6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'PERSONAL DETAILS',
            style: TextStyle(
              color: _muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          _InfoRow('Phone number', driver['phone'], icon: Icons.phone_outlined),
          _InfoRow(
            'County',
            driver['county'],
            icon: Icons.location_on_outlined,
          ),
          const SizedBox(height: 16),
          const Text(
            'TRANSPORT PROFILE',
            style: TextStyle(
              color: _muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          _InfoRow(
            'Services',
            services.isEmpty ? '—' : services.join(' · '),
            icon: Icons.local_shipping_outlined,
          ),
          _InfoRow(
            'Vehicle type',
            driver['vehicle_type'],
            icon: Icons.directions_car_outlined,
          ),
          _InfoRow(
            'Registration',
            driver['vehicle_registration_number'],
            icon: Icons.confirmation_number_outlined,
          ),
          _InfoRow(
            'Load capacity',
            driver['capacity_description'],
            icon: Icons.inventory_2_outlined,
          ),
          const SizedBox(height: 16),
          const Text(
            'SUBSCRIPTION',
            style: TextStyle(
              color: _muted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2EAE3)),
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF3EC),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.workspace_premium_outlined,
                    color: _brand,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Subscription expiry',
                        style: TextStyle(color: _muted, fontSize: 11),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        hasExpiry ? expiry : 'No active subscription recorded',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          OutlinedButton.icon(
            onPressed: () {
              controller.openPage(DriverPage.home);
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.map_outlined),
            label: const Text('Back to driver map'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await controller.logout();
              if (context.mounted) Navigator.of(context).pop();
            },
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign out'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF9B3D35),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, {required this.icon});
  final String label;
  final Object? value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xFFE7ECE7)),
    ),
    child: Row(
      children: [
        Icon(icon, color: _muted, size: 19),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value?.toString() ?? '—',
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: _ink,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

class _FormScaffold extends StatelessWidget {
  const _FormScaffold({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F8F5),
    appBar: AppBar(
      backgroundColor: const Color(0xFFF5F8F5),
      elevation: 0,
      title: const Text(
        'FarmApp Driver',
        style: TextStyle(
          color: _ink,
          fontWeight: FontWeight.w800,
          fontSize: 16,
        ),
      ),
      iconTheme: const IconThemeData(color: _ink),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(23),
                  border: Border.all(color: const Color(0xFFE2EAE3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7F0E8),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.local_shipping_outlined,
                        color: _brand,
                        size: 23,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: _ink,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: _muted,
                        height: 1.5,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 22),
                    child,
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  'FarmApp · Safe transport. Stronger farms.',
                  style: TextStyle(color: _muted, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StatusScaffold extends StatelessWidget {
  const _StatusScaffold({
    required this.icon,
    required this.title,
    required this.message,
    required this.button,
    required this.onPressed,
  });
  final IconData icon;
  final String title;
  final String message;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 64, color: _brand),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, height: 1.5),
              ),
              const SizedBox(height: 24),
              _PrimaryButton(label: button, onPressed: onPressed),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Input extends StatelessWidget {
  const _Input(
    this.controller,
    this.label, {
    this.keyboard,
    this.obscure = false,
    this.suffix,
  });
  final TextEditingController controller;
  final String label;
  final TextInputType? keyboard;
  final bool obscure;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      keyboardType: keyboard,
      obscureText: obscure,
      validator: (value) => value == null || value.trim().isEmpty
          ? 'This field is required.'
          : null,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: suffix,
        filled: true,
        fillColor: const Color(0xFFF8FAF8),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE0E8E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE0E8E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: _brand, width: 1.5),
        ),
      ),
    ),
  );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 52,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: _brand,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: onPressed,
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    ),
  );
}
