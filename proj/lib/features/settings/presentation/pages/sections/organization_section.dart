import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../auth/presentation/providers/auth_providers.dart';
import '../../../data/organization_api.dart';

class OrganizationSection extends ConsumerStatefulWidget {
  const OrganizationSection({super.key});
  @override
  ConsumerState<OrganizationSection> createState() => _OrganizationSectionState();
}

class _OrganizationSectionState extends ConsumerState<OrganizationSection> {
  late final OrganizationApi _api;
  late Future<List<Map<String, dynamic>>> _organizations;

  @override
  void initState() {
    super.initState();
    _api = OrganizationApi(ref.read(dioProvider));
    _organizations = _api.fetchOrganizations();
  }

  void _reload() => setState(() => _organizations = _api.fetchOrganizations());

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
    future: _organizations,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(child: OutlinedButton(onPressed: _reload, child: const Text('Could not load organizations. Try again')));
      }
      final organizations = snapshot.data ?? const [];
      if (organizations.isEmpty) {
        return ListView(padding: const EdgeInsets.all(24), children: const [
          Icon(Icons.business_outlined, size: 52),
          SizedBox(height: 12),
          Text('No corporate organization linked', textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          SizedBox(height: 8),
          Text('This workspace is available to Corporate Farm accounts. Individual farms can continue using existing farm and team settings.', textAlign: TextAlign.center),
        ]);
      }
      return ListView(padding: const EdgeInsets.all(16), children: [
        Text('Organization workspaces', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 6),
        const Text('Manage company farms, sites and team access.'),
        const SizedBox(height: 12),
        for (final organization in organizations)
          _OrganizationCard(key: ValueKey(organization['id']), api: _api, organization: organization, onChanged: _reload),
      ]);
    },
  );
}

class _OrganizationCard extends StatefulWidget {
  const _OrganizationCard({super.key, required this.api, required this.organization, required this.onChanged});
  final OrganizationApi api;
  final Map<String, dynamic> organization;
  final VoidCallback onChanged;
  @override
  State<_OrganizationCard> createState() => _OrganizationCardState();
}

class _OrganizationCardState extends State<_OrganizationCard> {
  Future<Map<String, dynamic>>? _details;
  bool _busy = false;
  String get _id => '\${widget.organization['id']}';
  String get _role => '\${widget.organization['role'] ?? 'member'}';
  bool get _canManage => ['owner', 'admin', 'manager'].contains(_role);
  bool get _isOwner => _role == 'owner';

  void _load() { _details ??= widget.api.fetchOrganization(_id); }
  Future<void> _refresh() async {
    setState(() => _details = widget.api.fetchOrganization(_id));
    await _details;
    widget.onChanged();
  }

  Future<void> _createFarm() async {
    final values = await _pairDialog(context, 'Add farm location', 'Farm / site name', 'Location (optional)');
    if (values == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.createFarm(organizationId: _id, name: values.$1, location: values.$2);
      await _refresh();
      if (mounted) _message('Farm location added.');
    } catch (error) { if (mounted) _message(error.toString(), isError: true); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _addMember() async {
    final values = await _memberDialog(context);
    if (values == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.addMember(organizationId: _id, email: values.$1, role: values.$2);
      await _refresh();
      if (mounted) _message('Team member added.');
    } catch (error) { if (mounted) _message(error.toString(), isError: true); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _changeRole(Map<String, dynamic> member, String role) async {
    setState(() => _busy = true);
    try {
      await widget.api.updateMember(organizationId: _id, userId: '\${member['id']}', role: role);
      await _refresh();
      if (mounted) _message('Member role updated.');
    } catch (error) { if (mounted) _message(error.toString(), isError: true); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _removeMember(Map<String, dynamic> member) async {
    final yes = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Remove organization member?'),
      content: Text('This removes \${member['name']} from the organization and its farm locations.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Remove')),
      ],
    ));
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.api.removeMember(organizationId: _id, userId: '\${member['id']}');
      await _refresh();
      if (mounted) _message('Member removed.');
    } catch (error) { if (mounted) _message(error.toString(), isError: true); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  void _message(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message),
      backgroundColor: isError ? Theme.of(context).colorScheme.error : null));
  }

  @override
  Widget build(BuildContext context) {
    _load();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: const CircleAvatar(child: Icon(Icons.business_outlined)),
        title: Text('\${widget.organization['name'] ?? 'Organization'}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('\${widget.organization['organization_type'] ?? 'Organization'} · \${widget.organization['farms_count'] ?? 0} farm locations · \${_role.toUpperCase()}'),
        children: [
          if (_busy) const LinearProgressIndicator(),
          FutureBuilder<Map<String, dynamic>>(future: _details, builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return ListTile(title: const Text('Unable to load organization details.'),
                trailing: IconButton(onPressed: () => setState(() => _details = widget.api.fetchOrganization(_id)), icon: const Icon(Icons.refresh)));
            }
            final data = snapshot.data ?? const {};
            final farms = data['farms'] as List<dynamic>? ?? const [];
            final members = data['members'] as List<dynamic>? ?? const [];
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Divider(),
                Row(children: [
                  Expanded(child: Text('Farm locations', style: Theme.of(context).textTheme.titleMedium)),
                  if (_canManage) TextButton.icon(onPressed: _busy ? null : _createFarm, icon: const Icon(Icons.add), label: const Text('Add site')),
                ]),
                if (farms.isEmpty) const Text('No farm locations have been added.')
                else for (final farm in farms)
                  ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.agriculture_outlined),
                    title: Text('\${farm['name']}'), subtitle: Text('\${farm['location'] ?? 'Location not set'}'), dense: true),
                const Divider(),
                Row(children: [
                  Expanded(child: Text('Organization team', style: Theme.of(context).textTheme.titleMedium)),
                  if (_canManage) TextButton.icon(onPressed: _busy ? null : _addMember, icon: const Icon(Icons.person_add_alt_1), label: const Text('Add member')),
                ]),
                if (members.isEmpty) const Text('No other team members yet.')
                else for (final raw in members)
                  _MemberTile(
                    member: Map<String, dynamic>.from(raw as Map),
                    canEdit: _isOwner && '\${raw['role']}' != 'owner',
                    onRoleChanged: (role) => _changeRole(Map<String, dynamic>.from(raw as Map), role),
                    onRemove: () => _removeMember(Map<String, dynamic>.from(raw as Map)),
                  ),
                if (!_canManage) const Padding(padding: EdgeInsets.only(top: 8),
                  child: Text('You have organization member access. Contact an administrator to change settings.')),
              ]),
            );
          }),
        ],
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({required this.member, required this.canEdit, required this.onRoleChanged, required this.onRemove});
  final Map<String, dynamic> member;
  final bool canEdit;
  final ValueChanged<String> onRoleChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final role = '\${member['role'] ?? 'member'}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(child: Text('\${member['name'] ?? '?'}'.trim().isEmpty ? '?' : '\${member['name']}'.trim()[0].toUpperCase())),
      title: Text('\${member['name'] ?? 'Member'}'),
      subtitle: Text('\${member['email'] ?? ''}'),
      trailing: canEdit ? SizedBox(width: 128, child: Row(children: [
        Expanded(child: DropdownButton<String>(isExpanded: true, value: role,
          items: const [
            DropdownMenuItem(value: 'admin', child: Text('Admin')),
            DropdownMenuItem(value: 'manager', child: Text('Manager')),
            DropdownMenuItem(value: 'member', child: Text('Member')),
          ],
          onChanged: (value) { if (value != null && value != role) onRoleChanged(value); })),
        IconButton(tooltip: 'Remove member', onPressed: onRemove, icon: const Icon(Icons.person_remove_outlined)),
      ])) : Text(role.toUpperCase(), style: Theme.of(context).textTheme.labelSmall),
    );
  }
}

Future<(String, String)?> _pairDialog(BuildContext context, String title, String firstLabel, String secondLabel) async {
  final first = TextEditingController();
  final second = TextEditingController();
  try {
    return await showDialog<(String, String)>(context: context, builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: first, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: firstLabel)),
        TextField(controller: second, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: secondLabel)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (first.text.trim().isNotEmpty) Navigator.pop(dialogContext, (first.text.trim(), second.text.trim())); }, child: const Text('Save')),
      ],
    ));
  } finally { first.dispose(); second.dispose(); }
}

Future<(String, String)?> _memberDialog(BuildContext context) async {
  final email = TextEditingController();
  var role = 'member';
  try {
    return await showDialog<(String, String)>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Add organization member'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: email, keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Existing user email', helperText: 'The person must already have an Agricore account.')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(value: role, decoration: const InputDecoration(labelText: 'Access level'),
            items: const [
              DropdownMenuItem(value: 'admin', child: Text('Admin')),
              DropdownMenuItem(value: 'manager', child: Text('Manager')),
              DropdownMenuItem(value: 'member', child: Text('Member')),
            ],
            onChanged: (value) { if (value != null) setDialogState(() => role = value); }),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (email.text.trim().contains('@')) Navigator.pop(dialogContext, (email.text.trim(), role)); }, child: const Text('Add member')),
        ],
      ),
    ));
  } finally { email.dispose(); }
}
