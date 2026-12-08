import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proj/features/subscription/presentation/pages/payment_status_page.dart';

void main() {
  testWidgets('shows M-Pesa waiting and confirmation guidance', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: PaymentStatusPage(
            amount: 500,
            currency: 'KES',
            merchantRequestId: 'merchant-1',
            checkoutRequestId: 'checkout-1',
            farmId: '',
            paymentId: '',
          ),
        ),
      ),
    );

    expect(find.text('M-Pesa payment requested'), findsOneWidget);
    expect(find.text('Waiting for confirmation'), findsOneWidget);
    expect(
      find.text('Check your phone and enter your PIN to confirm the payment.'),
      findsOneWidget,
    );
    expect(find.text('What happens next?'), findsOneWidget);
    expect(find.text('Check your phone for the M-Pesa prompt'), findsOneWidget);
    expect(find.text('Enter your M-Pesa PIN to approve'), findsOneWidget);
  });
}
