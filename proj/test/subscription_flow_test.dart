import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:proj/features/auth/domain/entities/farm.dart';
import 'package:proj/features/auth/domain/entities/session.dart';
import 'package:proj/features/auth/domain/entities/user.dart';
import 'package:proj/features/auth/presentation/providers/auth_provider.dart';
import 'package:proj/features/auth/presentation/providers/auth_providers.dart';
import 'package:proj/features/onboarding/presentation/pages/payment_method_page.dart';
import 'package:proj/features/onboarding/presentation/pages/subscription_page.dart';
import 'package:proj/features/subscription/presentation/pages/payment_status_page.dart';
import 'package:proj/security/authorization/roles.dart';

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier(this._session);

  final Session _session;

  @override
  AsyncValue<Session?> build() => AsyncData(_session);
}

void main() {
  testWidgets('shows a retryable inline error when plans cannot be loaded', (
    tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.connectionError,
              message: 'offline',
            ),
          );
        },
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dioProvider.overrideWithValue(dio)],
        child: const MaterialApp(home: SubscriptionPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('Could not load subscription plans'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders selectable subscription plans from the API', (tester) async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {
                'data': [
                  {
                    'code': 'basic',
                    'name': 'Basic',
                    'description': 'For individual farms.',
                    'amount': '99.00',
                    'currency': 'KES',
                    'pig_limit': 10,
                  },
                  {
                    'code': 'pro',
                    'name': 'Pro',
                    'description': 'For growing farms.',
                    'amount': '299.00',
                    'currency': 'KES',
                    'pig_limit': 50,
                  },
                  {
                    'code': 'enterprise',
                    'name': 'Enterprise',
                    'description': 'For large operations.',
                    'amount': '799.00',
                    'currency': 'KES',
                    'pig_limit': null,
                  },
                ],
              },
            ),
          );
        },
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [dioProvider.overrideWithValue(dio)],
        child: const MaterialApp(home: SubscriptionPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Basic'), findsOneWidget);
    expect(find.text('Pro'), findsOneWidget);
    expect(find.text('Enterprise'), findsOneWidget);
    expect(find.text('KES 99'), findsOneWidget);
    expect(find.text('KES 299'), findsOneWidget);
    expect(find.text('KES 799'), findsOneWidget);
    expect(find.text('Continue with Selected Plan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the supported M-Pesa payment method and phone field', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: PaymentMethodPage(
            selectedPlan: {
              'name': 'Growth',
              'amount': 2500,
              'currency': 'KES',
              'description': 'For growing teams and herds.',
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Payment Method'), findsOneWidget);
    expect(find.text('M-PESA'), findsOneWidget);
    expect(find.text('M-Pesa phone number'), findsOneWidget);
    expect(find.text('Pay Now'), findsOneWidget);
  });

  testWidgets('calls the M-Pesa subscription endpoint before continuing', (
    tester,
  ) async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.com'));
    var called = false;
    var lastPath = '';
    var lastData = <String, dynamic>{};

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'POST' &&
              options.path.endsWith('/subscription/payment')) {
            called = true;
            lastPath = options.path;
            if (options.data is Map) {
              lastData = Map<String, dynamic>.from(options.data as Map);
            }
          }
          handler.resolve(
            Response(
              data: {
                'payment': {
                  'id': 'payment-1',
                  'merchant_request_id': 'MR123',
                  'checkout_request_id': 'QC123',
                  'result_description':
                      'M-Pesa prompt sent. Check your phone and enter your PIN.',
                },
              },
              statusCode: 201,
              requestOptions: options,
            ),
          );
        },
      ),
    );

    final session = Session(
      accessToken: 'token',
      refreshToken: 'refresh',
      user: const User(
        id: 'user-1',
        name: 'Test User',
        email: 'user@example.com',
        phone: '0746933820',
        role: UserRole.farmOwner,
      ),
      farms: const [Farm(id: 'farm-1', name: 'Demo Farm', motherPigCount: 12)],
      selectedFarm: null,
    );

    final router = GoRouter(
      initialLocation: '/payment-method',
      routes: [
        GoRoute(
          path: '/payment-method',
          builder: (_, _) => const PaymentMethodPage(
            selectedPlan: {
              'code': 'starter',
              'name': 'Starter',
              'amount': 500,
              'currency': 'KES',
            },
          ),
        ),
        GoRoute(
          path: '/payment-status',
          builder: (_, state) => PaymentStatusPage.fromExtra(state.extra),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioProvider.overrideWithValue(dio),
          authProvider.overrideWith(() => _TestAuthNotifier(session)),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    await tester.enterText(find.byType(TextField), '0746933820');
    final payNowButton = find.text('Pay Now');
    await tester.ensureVisible(payNowButton);
    await tester.pumpAndSettle();
    await tester.tap(payNowButton);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(called, isTrue);
    expect(lastPath, '/farms/farm-1/subscription/payment');
    expect(lastData, {'plan': 'starter', 'phone': '254746933820'});
    expect(find.text('M-Pesa payment requested'), findsOneWidget);
    router.dispose();
  });
}
