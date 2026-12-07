import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/routes/app_routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../auth/domain/entities/farm.dart';
import '../../../auth/domain/entities/session.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/presentation/providers/auth_providers.dart';

class PaymentMethodPage extends ConsumerStatefulWidget {
  const PaymentMethodPage({super.key, required this.selectedPlan});

  final Map<String, dynamic> selectedPlan;

  factory PaymentMethodPage.fromExtra(Object? extra) {
    final payload = extra is Map
        ? Map<String, dynamic>.from(extra)
        : <String, dynamic>{};
    return PaymentMethodPage(
      selectedPlan: Map<String, dynamic>.from(
        payload['selected_plan'] is Map
            ? payload['selected_plan'] as Map
            : <String, dynamic>{},
      ),
    );
  }

  @override
  ConsumerState<PaymentMethodPage> createState() => _PaymentMethodPageState();
}

class _PaymentMethodPageState extends ConsumerState<PaymentMethodPage> {
  String _selectedMethod = 'M-Pesa';
  bool _isSubmitting = false;
  Farm? _selectedFarm;
  late final TextEditingController _phoneController;

  @override
  void initState() {
    super.initState();
    final session = ref.read(authProvider).valueOrNull;
    final farms = session?.farms ?? const <Farm>[];
    _selectedFarm = session?.selectedFarm ?? (farms.isNotEmpty ? farms.first : null);
    _phoneController = TextEditingController(
      text: ref.read(authProvider).valueOrNull?.user.phone ?? '',
    );
  }

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  String? _normalizeKenyanPhone(String rawPhone) {
    final digits = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    final cleaned = digits.startsWith('+') ? digits.substring(1) : digits;

    if (cleaned.startsWith('0')) {
      return '254${cleaned.substring(1)}';
    }

    if (cleaned.startsWith('254')) {
      return cleaned;
    }

    return cleaned.isEmpty ? null : '254$cleaned';
  }

  Future<void> _handleProceed() async {
    final amount = widget.selectedPlan['amount'];
    final currency = widget.selectedPlan['currency'] ?? 'KES';
    final planCode = widget.selectedPlan['code'] ?? widget.selectedPlan['name'];
    final session = ref.read(authProvider).valueOrNull;
    final selectedFarm =
        _selectedFarm ??
        session?.selectedFarm ??
        (session?.farms.isNotEmpty ?? false ? session!.farms.first : null);
    final phone = _normalizeKenyanPhone(_phoneController.text);

    if (_selectedMethod != 'M-Pesa') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$_selectedMethod is not available for this payment flow yet.',
          ),
        ),
      );
      return;
    }

    if (phone == null || !RegExp(r'^254[17]\d{8}$').hasMatch(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid Kenyan M-Pesa number.')),
      );
      return;
    }

    if (selectedFarm == null || selectedFarm.id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select a farm before starting the payment.'),
        ),
      );
      return;
    }

    if (planCode == null || planCode.toString().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This plan is missing its payment code.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final response = await ref
          .read(dioProvider)
          .post(
            '/farms/${selectedFarm.id}/subscription/payment',
            data: {'plan': planCode.toString(), 'phone': phone},
          );

      final payment = response.data['payment'] is Map
          ? Map<String, dynamic>.from(response.data['payment'] as Map)
          : <String, dynamic>{};

      if (!mounted) return;

      final resultDescription =
          (payment['result_description'] ??
                  'M-Pesa prompt sent. Check your phone and enter your PIN.')
              .toString();

      context.go(
        AppRoutes.paymentStatus,
        extra: {
          'amount': payment['amount'] ?? amount,
          'currency': payment['currency'] ?? currency,
          'payment_method': _selectedMethod,
          'farm_id': selectedFarm.id,
          'payment_id': payment['id'] ?? '',
          'merchant_request_id': payment['merchant_request_id'] ?? '',
          'checkout_request_id': payment['checkout_request_id'] ?? '',
          'result_description': resultDescription,
        },
      );
    } on DioException catch (error) {
      if (!mounted) return;
      final data = error.response?.data is Map
          ? Map<String, dynamic>.from(error.response!.data as Map)
          : <String, dynamic>{};
      final message = (data['message'] ?? data['error'] ??
              'Unable to start the M-Pesa payment.')
          .toString();
      final details = [
        if (data['provider_code'] != null) 'Code ${data['provider_code']}',
        if (data['reference'] != null) 'Reference ${data['reference']}',
      ];
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(
        SnackBar(content: Text(details.isEmpty ? message : '$message (${details.join(', ')})')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to start the M-Pesa payment: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  String _displayAmount() {
    final raw = widget.selectedPlan['amount'];
    final currency = (widget.selectedPlan['currency'] ?? 'KES').toString();
    if (raw == null) return '$currency —';
    final amount = raw is num ? raw : num.tryParse(raw.toString());
    if (amount == null) return '$currency $raw';
    return '$currency ${amount == amount.roundToDouble() ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2)}';
  }

  Widget _glass({required Widget child, EdgeInsets padding = const EdgeInsets.all(15)}) =>
      Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: const Color(0xEAF7FBEF),
          borderRadius: BorderRadius.circular(21),
          border: Border.all(color: Colors.white.withValues(alpha: 0.8)),
          boxShadow: const [BoxShadow(color: Color(0x26052D17), blurRadius: 16, offset: Offset(0, 6))],
        ),
        child: child,
      );

  Widget _heading(String title, IconData icon) => Row(children: [
    Icon(icon, color: const Color(0xFF075526), size: 24),
    const SizedBox(width: 9),
    Text(title, style: const TextStyle(color: Color(0xFF075526), fontSize: 19, fontWeight: FontWeight.w800)),
  ]);

  Widget _summaryRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(children: [
      Expanded(child: Text(label, style: const TextStyle(color: Colors.black87, fontSize: 14))),
      Flexible(child: Text(value, textAlign: TextAlign.end,
        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w700, fontSize: 14))),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final amount = _displayAmount();
    final planName = (widget.selectedPlan['name'] ?? widget.selectedPlan['code'] ?? 'Selected plan').toString();
    final description = (widget.selectedPlan['description'] ?? 'Your selected Agricore subscription').toString();
    final period = (widget.selectedPlan['billing_period'] ?? widget.selectedPlan['interval'] ?? widget.selectedPlan['billing_cycle'] ?? 'Subscription period').toString();
    final farms = ref.watch(authProvider).valueOrNull?.farms ?? const <Farm>[];

    return Scaffold(
      backgroundColor: const Color(0xFF075526),
      body: Stack(fit: StackFit.expand, children: [
        ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7),
          child: Image.asset('assets/images/home_farm_background.png', fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const DecoratedBox(decoration: BoxDecoration(
              gradient: LinearGradient(colors: [Color(0xFFB9D9A6), Color(0xFF39794B), Color(0xFF17452F)],
                begin: Alignment.topCenter, end: Alignment.bottomCenter)))),
        ),
        ColoredBox(color: const Color(0xFF0B3B22).withValues(alpha: 0.22)),
        SafeArea(child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 20, 10),
            child: Row(children: [
              IconButton(
                onPressed: () => context.pop(),
                style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.35), foregroundColor: const Color(0xFF075526)),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const Spacer(),
              const Column(children: [
                Text('Agricore', style: TextStyle(color: Color(0xFF075526), fontSize: 28, fontWeight: FontWeight.w900)),
                Text('Grow • Farm • Prosper', style: TextStyle(color: Colors.black87, fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
              const Spacer(),
              const SizedBox(width: 48),
            ]),
          ),
          Expanded(child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(15, 6, 15, 22),
            child: _glass(padding: const EdgeInsets.fromLTRB(15, 19, 15, 17), child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(child: Column(children: [
                  Text('Complete Your Subscription', textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF075526), fontSize: 22, fontWeight: FontWeight.w900)),
                  SizedBox(height: 5),
                  Text('Secure and easy payment via M-Pesa', textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black87, fontSize: 14)),
                ])),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFEAF7D9), borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFF9BD66E), width: 1.5)),
                  child: Row(children: [
                    const Icon(Icons.workspace_premium_rounded, color: Color(0xFF07852F), size: 40),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Selected Plan', style: TextStyle(color: Color(0xFF07852F), fontWeight: FontWeight.w800)),
                      Text(planName, style: const TextStyle(color: Color(0xFF102D1A), fontSize: 19, fontWeight: FontWeight.w900)),
                      Text(description, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.black87, fontSize: 12)),
                    ])),
                    Container(width: 1.5, height: 62, color: const Color(0xFF8BCB62)),
                    const SizedBox(width: 10),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(amount, style: const TextStyle(color: Color(0xFF102D1A), fontSize: 17, fontWeight: FontWeight.w900)),
                      Text(period, style: const TextStyle(color: Colors.black87, fontSize: 11)),
                    ]),
                  ]),
                ),
                const SizedBox(height: 19),
                _heading('Payment Method', Icons.account_balance_wallet_outlined),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF07852F), width: 1.8)),
                  child: Column(children: [
                    const Row(children: [
                      Icon(Icons.radio_button_checked, color: Color(0xFF07852F), size: 24),
                      SizedBox(width: 10),
                      Icon(Icons.phone_android_rounded, color: Color(0xFF07852F), size: 36),
                      SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('M-PESA', style: TextStyle(color: Color(0xFF07852F), fontSize: 19, fontWeight: FontWeight.w900)),
                        Text('Pay with M-Pesa', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w700)),
                        Text('Fast, secure and reliable', style: TextStyle(color: Colors.black54, fontSize: 11)),
                      ])),
                      Icon(Icons.verified_user_rounded, color: Color(0xFF07852F), size: 28),
                    ]),
                    const SizedBox(height: 13),
                    if (farms.length > 1) ...[
                      DropdownButtonFormField<Farm>(
                        initialValue: _selectedFarm, isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Farm to subscribe', prefixIcon: Icon(Icons.agriculture_outlined)),
                        items: farms.map((farm) => DropdownMenuItem(value: farm, child: Text(farm.name, overflow: TextOverflow.ellipsis))).toList(),
                        onChanged: (farm) { if (farm != null) setState(() => _selectedFarm = farm); },
                      ),
                      const SizedBox(height: 11),
                    ],
                    TextField(
                      controller: _phoneController, keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'M-Pesa phone number', hintText: '0712 345 678',
                        prefixIcon: Icon(Icons.phone_iphone_rounded), border: OutlineInputBorder()),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
                _glass(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.info_rounded, color: Color(0xFF1457A5)),
                    SizedBox(width: 8),
                    Text('How to Pay', style: TextStyle(color: Color(0xFF124B91), fontSize: 18, fontWeight: FontWeight.w800)),
                  ]),
                  const SizedBox(height: 9),
                  _instruction('1', 'Tap the Pay Now button below'),
                  _instruction('2', 'Enter your M-Pesa PIN when prompted'),
                  _instruction('3', 'Wait for the M-Pesa confirmation message'),
                ])),
                const SizedBox(height: 16),
                _glass(child: Column(children: [
                  _heading('Subscription Summary', Icons.receipt_long_rounded),
                  const SizedBox(height: 8),
                  _summaryRow('Plan', planName),
                  const Divider(height: 1),
                  _summaryRow('Amount', amount),
                  const Divider(height: 1),
                  _summaryRow('Billing period', period),
                ])),
                const SizedBox(height: 17),
                SizedBox(width: double.infinity, child: FilledButton.icon(
                  onPressed: _isSubmitting ? null : _handleProceed,
                  icon: _isSubmitting
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.credit_card_rounded),
                  label: Text(_isSubmitting ? 'Starting payment…' : 'Pay Now',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF07852F), foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(55), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))),
                )),
                const SizedBox(height: 9),
                SizedBox(width: double.infinity, child: OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : () => context.pop(),
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Back to Subscription Plans'),
                  style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFF075526),
                    side: const BorderSide(color: Color(0xFF07852F), width: 1.5),
                    minimumSize: const Size.fromHeight(47), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
                )),
              ],
            )),
          )),
        ])),
      ]),
    );
  }

  Widget _instruction(String number, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      CircleAvatar(radius: 12, backgroundColor: const Color(0xFF07852F),
        child: Text(number, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12))),
      const SizedBox(width: 10),
      Expanded(child: Text(label, style: const TextStyle(color: Colors.black87, fontSize: 13))),
    ]),
  );

}

class _PaymentOption extends StatelessWidget {
  const _PaymentOption({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.selected,
    required this.onSelected,
  });

  final String title;
  final String subtitle;
  final String value;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final isSelected = selected == value;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => onSelected(value),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryContainer : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primaryGreen : AppColors.outline,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              value == 'M-Pesa'
                  ? Icons.phone_android_outlined
                  : value == 'Airtel Money'
                  ? Icons.account_balance_wallet_outlined
                  : Icons.account_balance_outlined,
              color: isSelected ? AppColors.primaryGreen : AppColors.text,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            RadioGroup<String>(
              groupValue: selected,
              onChanged: (choice) => onSelected(choice ?? value),
              child: Radio<String>(value: value),
            ),
          ],
        ),
      ),
    );
  }
}
