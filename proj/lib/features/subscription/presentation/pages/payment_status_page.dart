import 'dart:async';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../auth/presentation/providers/auth_providers.dart';

class PaymentStatusPage extends ConsumerStatefulWidget {
  const PaymentStatusPage({
    super.key,
    required this.amount,
    required this.currency,
    required this.merchantRequestId,
    required this.checkoutRequestId,
    required this.farmId,
    required this.paymentId,
    this.resultDescription,
    this.paymentMethod = 'M-Pesa',
  });

  final num amount;
  final String currency;
  final String merchantRequestId;
  final String checkoutRequestId;
  final String farmId;
  final String paymentId;
  final String? resultDescription;
  final String paymentMethod;

  factory PaymentStatusPage.fromExtra(Object? extra) {
    final payload = extra is Map
        ? Map<String, dynamic>.from(extra)
        : <String, dynamic>{};
    return PaymentStatusPage(
      amount: payload['amount'] is num
          ? payload['amount'] as num
          : num.tryParse(payload['amount']?.toString() ?? '0') ?? 0,
      currency: (payload['currency'] ?? 'KES').toString(),
      merchantRequestId:
          (payload['merchant_request_id'] ?? payload['merchantRequestId'] ?? '')
              .toString(),
      checkoutRequestId:
          (payload['checkout_request_id'] ?? payload['checkoutRequestId'] ?? '')
              .toString(),
      farmId: (payload['farm_id'] ?? '').toString(),
      paymentId: (payload['payment_id'] ?? '').toString(),
      resultDescription: payload['result_description']?.toString(),
      paymentMethod: (payload['payment_method'] ?? 'M-Pesa').toString(),
    );
  }

  @override
  ConsumerState<PaymentStatusPage> createState() => _PaymentStatusPageState();
}

class _PaymentStatusPageState extends ConsumerState<PaymentStatusPage> {
  Timer? _pollTimer;
  String _status = 'pending';
  String? _description;
  String? _receipt;
  bool _isRefreshing = false;
  bool _pollingExpired = false;
  int _pollCount = 0;

  @override
  void initState() {
    super.initState();
    _description = widget.resultDescription;
    if (widget.farmId.isNotEmpty && widget.paymentId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
          if (!mounted || _status != 'pending') return;
          if (_pollCount >= 36) {
            _pollTimer?.cancel();
            setState(() => _pollingExpired = true);
            return;
          }
          _pollCount++;
          _refreshStatus();
        });
        _refreshStatus();
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshStatus() async {
    if (_isRefreshing || !mounted) return;
    setState(() => _isRefreshing = true);
    try {
      final response = await ref.read(dioProvider).get(
        '/farms/${widget.farmId}/payments/${widget.paymentId}',
      );
      final payload = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      final payment = payload['payment'] is Map
          ? Map<String, dynamic>.from(payload['payment'] as Map)
          : <String, dynamic>{};
      final nextStatus = (payment['status'] ?? 'pending').toString().toLowerCase();
      if (!mounted) return;
      setState(() {
        if (nextStatus == 'paid' || nextStatus == 'failed' || nextStatus == 'pending') {
          _status = nextStatus;
        }
        _description = payment['description']?.toString() ?? _description;
        _receipt = payment['receipt']?.toString() ?? _receipt;
        _pollingExpired = false;
      });
      if (_status != 'pending') _pollTimer?.cancel();
    } on DioException {
      // A transient network failure must not be mistaken for a failed payment.
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  String get _statusLabel => switch (_status) {
    'paid' => 'Payment confirmed',
    'failed' => 'Payment failed',
    _ => 'Awaiting confirmation',
  };

  Color get _statusColor => switch (_status) {
    'paid' => AppColors.success,
    'failed' => AppColors.danger,
    _ => AppColors.warning,
  };

  @override
  Widget build(BuildContext context) {
    final normalizedMethod = widget.paymentMethod.isEmpty ? 'M-Pesa' : widget.paymentMethod;
    final heading = switch (normalizedMethod) {
      'Airtel Money' => 'Airtel Money payment',
      'Bank transfer' => 'Bank transfer',
      _ => _status == 'pending' ? 'M-Pesa payment requested' : 'M-Pesa payment',
    };
    final message = _description ?? 'Check your phone and enter your PIN to confirm the payment.';
    final statusColor = _statusColor;
    final amountText = '${widget.currency} ${widget.amount.toStringAsFixed(widget.amount.truncateToDouble() == widget.amount ? 0 : 2)}';
    final statusIcon = _status == 'paid'
        ? Icons.check_circle_rounded
        : _status == 'failed' ? Icons.error_rounded : Icons.hourglass_top_rounded;
    final statusTitle = _status == 'paid'
        ? 'Payment successful!'
        : _status == 'failed' ? 'Payment not completed' : 'Waiting for confirmation';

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
        ColoredBox(color: const Color(0xFF0B3B22).withValues(alpha: 0.24)),
        SafeArea(child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 7, 20, 12),
            child: Row(children: [
              IconButton(
                onPressed: () => context.go('/subscription'),
                style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.35),
                  foregroundColor: const Color(0xFF075526)),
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
          Expanded(child: Center(child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 5, 16, 24),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 470),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                decoration: BoxDecoration(
                  color: const Color(0xEAF7FBEF),
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.85)),
                  boxShadow: const [BoxShadow(color: Color(0x30052D17), blurRadius: 22, offset: Offset(0, 8))],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Container(width: 92, height: 92,
                    decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.13), shape: BoxShape.circle),
                    child: _status == 'pending' && _isRefreshing
                      ? Padding(padding: const EdgeInsets.all(25), child: CircularProgressIndicator(color: statusColor, strokeWidth: 3))
                      : Icon(statusIcon, color: statusColor, size: 58)),
                  const SizedBox(height: 16),
                  Text(statusTitle, textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF075526), fontSize: 24, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 7),
                  Text(heading, textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 15),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
                    decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(30)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(statusIcon, color: statusColor, size: 18),
                      const SizedBox(width: 8),
                      Text(_statusLabel, style: TextStyle(color: statusColor, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    width: double.infinity, padding: const EdgeInsets.all(17),
                    decoration: BoxDecoration(color: const Color(0xFFEAF7D9), borderRadius: BorderRadius.circular(19),
                      border: Border.all(color: const Color(0xFF9BD66E))),
                    child: Column(children: [
                      const Text('PAYMENT AMOUNT', style: TextStyle(color: Color(0xFF39714A), fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 5),
                      Text(amountText, style: const TextStyle(color: Color(0xFF102D1A), fontSize: 30, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 3),
                      Text(normalizedMethod, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  Align(alignment: Alignment.centerLeft, child: Text(
                    _status == 'paid'
                      ? 'Your payment has been verified. Your subscription is active.'
                      : _status == 'failed'
                        ? (message.isEmpty ? 'The payment was not completed. You can try again.' : message)
                        : message,
                    textAlign: TextAlign.left,
                    style: const TextStyle(color: Color(0xFF26352A), fontSize: 14, height: 1.45),
                  )),
                  if (_status == 'pending') ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity, padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.82), borderRadius: BorderRadius.circular(16)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('What happens next?', style: TextStyle(color: Color(0xFF075526), fontWeight: FontWeight.w900, fontSize: 15)),
                        const SizedBox(height: 8),
                        _instruction(Icons.phone_android_rounded, 'Check your phone for the M-Pesa prompt'),
                        _instruction(Icons.lock_outline_rounded, 'Enter your M-Pesa PIN to approve'),
                        _instruction(Icons.verified_outlined, 'Wait for Agricore to confirm your payment'),
                        const SizedBox(height: 7),
                        const Text('Keep this screen open. Do not initiate another payment while this request is pending.',
                          style: TextStyle(color: Colors.black54, fontSize: 11, height: 1.4)),
                      ]),
                    ),
                  ],
                  if (_pollingExpired && _status == 'pending') ...[
                    const SizedBox(height: 12),
                    const Text('Confirmation is taking longer than expected. Check again; do not start a second payment unless this one is confirmed as failed.',
                      style: TextStyle(color: Color(0xFF8A5A00), fontSize: 12, height: 1.4)),
                  ],
                  if (_status == 'paid' && (_receipt?.isNotEmpty ?? false)) ...[
                    const SizedBox(height: 14),
                    Container(width: double.infinity, padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13)),
                      child: Row(children: [
                        const Icon(Icons.receipt_long_rounded, color: Color(0xFF07852F)),
                        const SizedBox(width: 9),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          const Text('M-Pesa receipt', style: TextStyle(color: Colors.black54, fontSize: 11)),
                          Text(_receipt!, style: const TextStyle(color: Color(0xFF102D1A), fontWeight: FontWeight.w900)),
                        ])),
                      ]),
                    ),
                  ],
                  if (widget.merchantRequestId.isNotEmpty || widget.checkoutRequestId.isNotEmpty) ...[
                    const SizedBox(height: 13),
                    Text(
                      widget.merchantRequestId.isNotEmpty
                        ? 'Merchant request: ${widget.merchantRequestId}'
                        : 'Checkout request: ${widget.checkoutRequestId}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.black45, fontSize: 10),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (_status == 'pending')
                    SizedBox(width: double.infinity, child: FilledButton.icon(
                      onPressed: _isRefreshing ? null : _refreshStatus,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Check Payment Status'),
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF07852F), foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
                    )),
                  if (_status == 'failed')
                    SizedBox(width: double.infinity, child: FilledButton(
                      onPressed: () => context.go('/subscription'),
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF07852F), foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
                      child: const Text('Try Payment Again', style: TextStyle(fontWeight: FontWeight.w800)),
                    )),
                  if (_status == 'paid')
                    SizedBox(width: double.infinity, child: FilledButton.icon(
                      onPressed: () => context.go('/'),
                      icon: const Icon(Icons.home_rounded),
                      label: const Text('Continue to Agricore'),
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF07852F), foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
                    )),
                  if (_status != 'paid') ...[
                    const SizedBox(height: 8),
                    TextButton(onPressed: () => context.go('/'), child: const Text('Back to home', style: TextStyle(color: Color(0xFF075526)))),
                  ],
                ]),
              ),
            ),
          ))),
        ])),
      ]),
    );
  }

  Widget _instruction(IconData icon, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      Icon(icon, color: const Color(0xFF07852F), size: 19),
      const SizedBox(width: 10),
      Expanded(child: Text(text, style: const TextStyle(color: Colors.black87, fontSize: 12))),
    ]),
  );

}
