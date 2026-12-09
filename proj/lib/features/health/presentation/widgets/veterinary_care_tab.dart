import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import 'veterinary_requests_tab.dart';

class VeterinaryCareTab extends StatefulWidget {
  const VeterinaryCareTab({
    required this.dio,
    required this.farmId,
    required this.county,
    required this.canBook,
    super.key,
  });

  final Dio dio;
  final String? farmId;
  final String? county;
  final bool canBook;

  @override
  State<VeterinaryCareTab> createState() => _VeterinaryCareTabState();
}

class _VeterinaryCareTabState extends State<VeterinaryCareTab> {
  int _section = 0;
  List<Map<String, dynamic>> _providers = [];
  List<Map<String, dynamic>> _appointments = [];
  bool _loading = false;
  String? _error;
  String _county = '';
  String _specialization = '';

  @override
  void initState() {
    super.initState();
    _county = widget.county ?? '';
    _load();
  }

  @override
  void didUpdateWidget(covariant VeterinaryCareTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.farmId != widget.farmId || oldWidget.county != widget.county) {
      _county = widget.county ?? '';
      _load();
    }
  }

  Future<void> _load() async {
    if (widget.farmId == null) return;
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        widget.dio.get<Map<String, dynamic>>('/veterinarians/directory', queryParameters: {
          if (_county.trim().isNotEmpty) 'county': _county.trim(),
          if (_specialization.trim().isNotEmpty) 'specialization': _specialization.trim(),
        }),
        widget.dio.get<Map<String, dynamic>>('/farms/${widget.farmId}/veterinary-appointments'),
      ]);
      if (!mounted) return;
      setState(() {
        _providers = _list(results[0].data?['data']);
        _appointments = _list(results[1].data?['data']);
        _error = null;
      });
    } on DioException catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _filter() async {
    final county = TextEditingController(text: _county);
    final specialization = TextEditingController(text: _specialization);
    final applied = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Find a veterinarian'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: county, decoration: const InputDecoration(labelText: 'County')),
          TextField(controller: specialization, decoration: const InputDecoration(labelText: 'Specialization')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Apply')),
        ],
      ),
    );
    if (applied == true && mounted) {
      setState(() { _county = county.text.trim(); _specialization = specialization.text.trim(); });
      await _load();
    }
    county.dispose();
    specialization.dispose();
  }

  Future<void> _book(Map<String, dynamic> provider, Map<String, dynamic> service) async {
    if (!widget.canBook || widget.farmId == null) return;
    final animalType = TextEditingController();
    final animalName = TextEditingController();
    final reason = TextEditingController();
    final location = TextEditingController();
    DateTime date = DateTime.now().add(const Duration(days: 1));
    String? selectedSlot;
    List<String> slots = [];
    bool loadingSlots = false;
    String? slotError;

    Future<void> loadSlots(StateSetter update) async {
      update(() { loadingSlots = true; slotError = null; selectedSlot = null; });
      try {
        final response = await widget.dio.get<Map<String, dynamic>>(
          '/veterinarians/${provider['id']}/available-slots',
          queryParameters: {
            'date': _date(date),
            'service_id': service['id'],
          },
        );
        slots = _list(response.data?['data']).map((item) => item.toString()).toList();
      } on DioException catch (error) {
        slotError = _message(error);
      } finally {
        update(() => loadingSlots = false);
      }
    }

    final formKey = GlobalKey<FormState>();
    final booked = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text('Book ${service['name']}'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('${provider['clinic_name']} · ${service['currency'] ?? 'KES'} ${service['price']} · ${service['duration_minutes']} min'),
                  const SizedBox(height: 12),
                  TextFormField(controller: animalType, decoration: const InputDecoration(labelText: 'Animal type'), validator: _required),
                  TextFormField(controller: animalName, decoration: const InputDecoration(labelText: 'Registered animal name or tag (optional)', helperText: 'Use the exact name/tag from your Herd records to link the completed visit to that animal’s medical history.')),
                  TextFormField(controller: reason, maxLines: 3, decoration: const InputDecoration(labelText: 'Reason for visit'), validator: _required),
                  TextFormField(controller: location, decoration: const InputDecoration(labelText: 'Farm/visit location'), validator: _required),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final chosen = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 90)),
                      );
                      if (chosen != null) {
                        date = chosen;
                        await loadSlots(update);
                      }
                    },
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text('Date: ${_date(date)}'),
                  ),
                  if (loadingSlots) const LinearProgressIndicator(),
                  if (slotError != null) Text(slotError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  if (!loadingSlots && slots.isEmpty)
                    const Text('No available times for this date. Choose another date.'),
                  if (slots.isNotEmpty)
                    Wrap(spacing: 8, runSpacing: 8, children: slots.map((slot) {
                      final time = DateTime.tryParse(slot)?.toLocal();
                      final label = time == null ? slot : TimeOfDay.fromDateTime(time).format(context);
                      return ChoiceChip(
                        label: Text(label),
                        selected: selectedSlot == slot,
                        onSelected: (_) => update(() => selectedSlot = slot),
                      );
                    }).toList()),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: selectedSlot == null || loadingSlots ? null : () {
                if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
              },
              child: const Text('Confirm booking'),
            ),
          ],
        ),
      ),
    );

    if (booked == true && selectedSlot != null && mounted) {
      try {
        await widget.dio.post<Map<String, dynamic>>('/farms/${widget.farmId}/veterinary-appointments', data: {
          'veterinarian_profile_id': provider['id'],
          'veterinary_service_id': service['id'],
          'animal_type': animalType.text.trim(),
          if (animalName.text.trim().isNotEmpty) 'animal_name': animalName.text.trim(),
          'reason': reason.text.trim(),
          'location': location.text.trim(),
          'scheduled_at': selectedSlot,
        });
        await _load();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Appointment request sent to the veterinarian.')));
      } on DioException catch (error) {
        if (mounted) setState(() => _error = _message(error));
      }
    }
    animalType.dispose();
    animalName.dispose();
    reason.dispose();
    location.dispose();
  }


  Future<void> _payAppointment(Map<String, dynamic> appointment) async {
    final phone = TextEditingController();
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pay consultation'),
        content: TextField(
          controller: phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'M-Pesa phone number',
            hintText: '07XXXXXXXX or 2547XXXXXXXX',
            helperText: 'The displayed consultation fee is the whole-KES M-Pesa charge.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Send STK prompt')),
        ],
      ),
    );
    if (proceed != true || !mounted) { phone.dispose(); return; }
    try {
      final response = await widget.dio.post<Map<String, dynamic>>(
        '/veterinary-appointments/${appointment['id']}/payments',
        data: {'phone': phone.text.trim()},
      );
      final payment = response.data?['payment'];
      final status = payment is Map ? payment['status']?.toString() : null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(status == 'initiated'
              ? 'M-Pesa prompt sent. Complete payment on your phone.'
              : 'Payment is being reconciled. Refresh the appointment before trying again.'),
        ));
      }
      await _load();
    } on DioException catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      phone.dispose();
    }
  }

  Future<void> _showInvoice(String paymentId) async {
    try {
      final response = await widget.dio.get<Map<String, dynamic>>('/veterinary-appointment-payments/$paymentId/invoice');
      final invoice = response.data?['invoice'];
      if (!mounted || invoice is! Map) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Invoice ${invoice['invoice_number'] ?? ''}'),
          content: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('${invoice['clinic'] ?? 'Veterinary clinic'}'),
              Text('Veterinarian: ${invoice['veterinarian'] ?? '—'}'),
              Text('Farm: ${invoice['farm'] ?? '—'}'),
              Text('Service: ${invoice['service'] ?? 'Consultation'}'),
              Text('Amount: ${invoice['currency'] ?? 'KES'} ${invoice['amount'] ?? ''}'),
              Text('M-Pesa receipt: ${invoice['mpesa_receipt'] ?? '—'}'),
              Text('Paid: ${invoice['paid_at'] ?? '—'}'),
              if (invoice['refund_status'] != 'none')
                Text('Refund status: ${invoice['refund_status']}'),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close'))],
        ),
      );
    } on DioException catch (error) {
      if (mounted) setState(() => _error = _message(error));
    }
  }

  Future<void> _requestRefund(String paymentId) async {
    final reason = TextEditingController();
    final submit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Request consultation refund'),
        content: TextField(
          controller: reason,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Reason for refund', hintText: 'Explain why you are requesting a refund.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Submit request')),
        ],
      ),
    );
    if (submit != true || !mounted) { reason.dispose(); return; }
    try {
      await widget.dio.post('/veterinary-appointment-payments/$paymentId/refund-requests', data: {'reason': reason.text.trim()});
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Refund request submitted for veterinary review.')));
    } on DioException catch (error) {
      if (mounted) setState(() => _error = _message(error));
    } finally {
      reason.dispose();
    }
  }

  Future<void> _cancel(String id) async {
    try {
      await widget.dio.post('/veterinary-appointments/$id/cancel');
      await _load();
    } on DioException catch (error) {
      if (mounted) setState(() => _error = _message(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.farmId == null) return const Center(child: Text('Select a farm to manage veterinary care.'));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Appointments'), icon: Icon(Icons.event_available_outlined)),
            ButtonSegment(value: 1, label: Text('Urgent requests'), icon: Icon(Icons.emergency_outlined)),
          ],
          selected: {_section},
          onSelectionChanged: (value) => setState(() => _section = value.first),
        ),
      ),
      if (_section == 1)
        Expanded(child: VeterinaryRequestsTab(dio: widget.dio, farmId: widget.farmId, county: widget.county, canRequest: widget.canBook))
      else
        Expanded(child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              Expanded(child: Text('Veterinary appointments', style: Theme.of(context).textTheme.titleLarge)),
              IconButton(tooltip: 'Filter providers', onPressed: _filter, icon: const Icon(Icons.tune)),
              IconButton(tooltip: 'Refresh', onPressed: _load, icon: const Icon(Icons.refresh)),
            ]),
            if (_county.isNotEmpty || _specialization.isNotEmpty)
              Text('Showing ${_county.isEmpty ? 'all counties' : _county}${_specialization.isEmpty ? '' : ' · $_specialization'}'),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null) Card(color: Theme.of(context).colorScheme.errorContainer, child: Padding(padding: const EdgeInsets.all(12), child: Text(_error!))),
            Text('Your bookings', style: Theme.of(context).textTheme.titleMedium),
            if (_appointments.isEmpty && !_loading) const Padding(padding: EdgeInsets.all(12), child: Text('No appointments booked yet.')),
            ..._appointments.map((item) {
              final status = item['status']?.toString() ?? 'pending';
              final scheduled = DateTime.tryParse(item['scheduled_at']?.toString() ?? '')?.toLocal();
              final payment = item['latest_payment'] is Map
                  ? Map<String, dynamic>.from(item['latest_payment'] as Map)
                  : <String, dynamic>{};
              final paymentStatus = payment['status']?.toString() ?? '';
              final refundStatus = payment['refund_status']?.toString() ?? 'none';
              final paymentId = payment['id']?.toString() ?? '';
              final canPay = status == 'confirmed' && (payment.isEmpty || paymentStatus == 'failed');
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_note_outlined),
                      title: Text('${item['service_type'] ?? 'Veterinary visit'} · ${status.replaceAll('_', ' ')}'),
                      subtitle: Text('${item['veterinarian_name'] ?? 'Veterinarian'} · ${scheduled == null ? 'Time pending' : scheduled.toString().substring(0, 16)}\n${item['animal_type'] ?? ''} · ${item['location'] ?? ''}'),
                      isThreeLine: true,
                      trailing: ['pending', 'confirmed'].contains(status) && (scheduled?.isAfter(DateTime.now()) ?? false)
                          ? IconButton(tooltip: 'Cancel appointment', onPressed: () => _cancel(item['id'].toString()), icon: const Icon(Icons.cancel_outlined))
                          : null,
                    ),
                    if (item['service_price'] != null)
                      Text('Consultation fee: ${item['service_currency'] ?? 'KES'} ${item['service_price']}'),
                    if (payment.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('Payment: ${paymentStatus.replaceAll('_', ' ')}${payment['invoice_number'] == null ? '' : ' · Invoice ${payment['invoice_number']}'}'),
                      ),
                    if (refundStatus != 'none')
                      Text('Refund: ${refundStatus.replaceAll('_', ' ')}'),
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (canPay)
                        FilledButton.icon(
                          onPressed: () => _payAppointment(item),
                          icon: const Icon(Icons.payments_outlined),
                          label: const Text('Pay consultation'),
                        ),
                      if (paymentStatus == 'pending' || paymentStatus == 'initiated')
                        OutlinedButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Refresh payment'),
                        ),
                      if (paymentStatus == 'paid' || paymentStatus == 'partially_refunded' || paymentStatus == 'refunded')
                        OutlinedButton.icon(
                          onPressed: paymentId.isEmpty ? null : () => _showInvoice(paymentId),
                          icon: const Icon(Icons.receipt_long_outlined),
                          label: const Text('View invoice'),
                        ),
                      if (paymentStatus == 'paid' && refundStatus == 'none')
                        TextButton.icon(
                          onPressed: paymentId.isEmpty ? null : () => _requestRefund(paymentId),
                          icon: const Icon(Icons.assignment_return_outlined),
                          label: const Text('Request refund'),
                        ),
                    ]),
                  ]),
                ),
              );
            }),
            const Divider(height: 28),
            Text('Available veterinarians', style: Theme.of(context).textTheme.titleMedium),
            if (_providers.isEmpty && !_loading) const Padding(padding: EdgeInsets.all(12), child: Text('No approved veterinarians with active subscriptions were found for these filters.')),
            ..._providers.map((provider) => Card(
              child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(provider['clinic_name']?.toString() ?? 'Veterinary clinic', style: Theme.of(context).textTheme.titleMedium),
                Text('${provider['name'] ?? 'Veterinarian'} · ${provider['county'] ?? ''}'),
                if ((provider['specialization']?.toString() ?? '').isNotEmpty) Text('Specialization: ${provider['specialization']}'),
                if (provider['years_experience'] != null) Text('${provider['years_experience']} years experience'),
                const SizedBox(height: 8),
                ..._list(provider['services']).map((service) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(service['name']?.toString() ?? 'Veterinary service'),
                  subtitle: Text('${service['currency'] ?? 'KES'} ${service['price']} · ${service['duration_minutes']} min${(service['description']?.toString() ?? '').isEmpty ? '' : '\n${service['description']}'}'),
                  isThreeLine: (service['description']?.toString() ?? '').isNotEmpty,
                  trailing: widget.canBook ? FilledButton(onPressed: () => _book(provider, service), child: const Text('Book')) : const Text('View only'),
                )),
                if (_list(provider['services']).isEmpty) const Text('No bookable services listed yet.'),
              ])),
            )),
          ]),
        )),
    ]);
  }

  static List<Map<String, dynamic>> _collection(dynamic value) {
    final rows = value is Map ? value['data'] : value;
    return rows is List
        ? rows.whereType<Map>().map((item) => item.map((key, value) => MapEntry('$key', value))).toList()
        : [];
  }
  static List<Map<String, dynamic>> _list(dynamic value) => _collection(value);
  static String _date(DateTime date) => '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  static String? _required(String? value) => value == null || value.trim().isEmpty ? 'Required' : null;
  static String _message(DioException error) {
    final data = error.response?.data;
    if (data is Map && data['message'] is String) return data['message'] as String;
    if (data is Map && data['errors'] is Map) {
      for (final messages in (data['errors'] as Map).values) {
        if (messages is List && messages.isNotEmpty) return messages.first.toString();
      }
    }
    return 'Could not load veterinary services. Please try again.';
  }
}
