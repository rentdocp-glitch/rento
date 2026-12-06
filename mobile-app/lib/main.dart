import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const supabaseUrl = 'https://xqvkjzzcvajundvnwalb.supabase.co';
const supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InhxdmtqenpjdmFqdW5kdm53YWxiIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTMxMjU0MTMsImV4cCI6MjEwODcwMTQxM30.nLfs0WBHeiLK5D-pZiCoRx9gGtGvwhva477hm7C_eTo';

SupabaseClient get supabase => Supabase.instance.client;
SupabaseQuerySchema get crm => supabase.schema('rent_crm');
final currency = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final dfmt = DateFormat('dd MMM yyyy');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
  runApp(const RentoApp());
}

const brandBlue = Color(0xFF2452E8);

class RentoApp extends StatelessWidget {
  const RentoApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RENTO CRM',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: brandBlue,
        appBarTheme: const AppBarTheme(
          backgroundColor: brandBlue,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Stream<AuthState> _authStream;
  @override
  void initState() {
    super.initState();
    _authStream = supabase.auth.onAuthStateChange;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: _authStream,
      initialData: AuthState(AuthChangeEvent.initialSession, supabase.auth.currentSession),
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? supabase.auth.currentSession;
        if (session == null) return const LoginScreen();
        return const HomeShell();
      },
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await supabase.auth.signInWithPassword(email: _emailCtrl.text.trim(), password: _passCtrl.text);
    } on AuthException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Login failed. Please check your connection.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(color: brandBlue, borderRadius: BorderRadius.circular(16)),
                  alignment: Alignment.center,
                  child: const Text('R', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 16),
                const Text('RENTO CRM', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const Text('Doorstep Rent Agreement Service', style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 32),
                TextField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                  onSubmitted: (_) => _signIn(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _loading ? null : _signIn,
                    style: FilledButton.styleFrom(backgroundColor: brandBlue, padding: const EdgeInsets.all(14)),
                    child: _loading
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Text('Log In'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  final _screens = const [
    DashboardScreen(),
    CustomersScreen(),
    LeadsScreen(),
    AgreementsScreen(),
    MoreScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: _screens[_index]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Customers'),
          NavigationDestination(icon: Icon(Icons.call_outlined), selectedIcon: Icon(Icons.call), label: 'Leads'),
          NavigationDestination(icon: Icon(Icons.description_outlined), selectedIcon: Icon(Icons.description), label: 'Agreements'),
          NavigationDestination(icon: Icon(Icons.more_horiz), selectedIcon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    );
  }
}

AppBar topBar(String title, {List<Widget>? actions}) {
  return AppBar(
    title: Text(title),
    actions: [...?actions, IconButton(icon: const Icon(Icons.logout), onPressed: () => supabase.auth.signOut())],
  );
}

class _EmptyState extends StatelessWidget {
  final String text;
  const _EmptyState({required this.text});
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(height: c.maxHeight, child: Center(child: Text(text, style: const TextStyle(color: Colors.grey)))),
      ),
    );
  }
}

Future<void> _showError(BuildContext context, Object e) async {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
}

Future<bool> confirmDelete(BuildContext context, String what) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete?'),
      content: Text('This will permanently delete this $what. This cannot be undone.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
      ],
    ),
  );
  return ok == true;
}

class RecordMenu extends StatelessWidget {
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const RecordMenu({super.key, required this.onEdit, required this.onDelete});
  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 20),
      onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
      itemBuilder: (ctx) => const [
        PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit, size: 18), SizedBox(width: 8), Text('Edit')])),
        PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, size: 18, color: Colors.red), SizedBox(width: 8), Text('Delete', style: TextStyle(color: Colors.red))])),
      ],
    );
  }
}

// ---------------- DASHBOARD ----------------

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, int> _counts = {};
  Map<String, double> _money = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final todayStr = DateTime.now().toIso8601String().substring(0, 10);
      final monthStart = DateTime(DateTime.now().year, DateTime.now().month, 1).toIso8601String().substring(0, 10);

      final newLeads = await crm.from('leads').select('id').eq('status', 'New').count(CountOption.exact);
      final followupsToday = await crm.from('leads').select('id').eq('followup_date', todayStr).count(CountOption.exact);
      final overdueTasks = await crm.from('tasks').select('id').eq('status', 'open').lte('due_date', todayStr).count(CountOption.exact);
      final customers = await crm.from('customers').select('id').count(CountOption.exact);
      final totalAgreements = await crm.from('agreements').select('id').count(CountOption.exact);
      final activeAgreements = await crm.from('agreements').select('id').neq('status', 'Cancelled').count(CountOption.exact);
      final expiringSoon = await crm
          .from('agreements')
          .select('id')
          .neq('status', 'Cancelled')
          .lte('end_date', DateTime.now().add(const Duration(days: 30)).toIso8601String().substring(0, 10))
          .gte('end_date', todayStr)
          .count(CountOption.exact);

      final paymentsRows = await crm.from('payments').select('amount, payment_status, payment_date');
      final expensesRows = await crm.from('expenses').select('amount, expense_date');

      double received = 0, pending = 0, totalExpenses = 0, monthReceived = 0, monthExpenses = 0;
      for (final r in List<Map<String, dynamic>>.from(paymentsRows)) {
        final amt = (r['amount'] as num?)?.toDouble() ?? 0;
        if (r['payment_status'] == 'paid') {
          received += amt;
          if ((r['payment_date']?.toString() ?? '').compareTo(monthStart) >= 0) monthReceived += amt;
        } else {
          pending += amt;
        }
      }
      for (final r in List<Map<String, dynamic>>.from(expensesRows)) {
        final amt = (r['amount'] as num?)?.toDouble() ?? 0;
        totalExpenses += amt;
        if ((r['expense_date']?.toString() ?? '').compareTo(monthStart) >= 0) monthExpenses += amt;
      }

      setState(() {
        _counts = {
          'New Leads': newLeads.count,
          'Follow-ups Today': followupsToday.count,
          'Overdue Tasks': overdueTasks.count,
          'Customers': customers.count,
          'Total Agreements': totalAgreements.count,
          'Active Agreements': activeAgreements.count,
          'Expiring in 30 Days': expiringSoon.count,
        };
        _money = {
          'Payments Received': received,
          'Pending Payments': pending,
          'Total Expenses': totalExpenses,
          'Profit This Month': monthReceived - monthExpenses,
        };
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Dashboard'),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.3,
                    children: _counts.entries.map((e) => _StatCard(label: e.key, value: '${e.value}')).toList(),
                  ),
                  const SizedBox(height: 16),
                  const Text('Money', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 8),
                  GridView.count(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.5,
                    children: _money.entries
                        .map((e) => _StatCard(label: e.key, value: currency.format(e.value), color: e.key == 'Pending Payments' || (e.key == 'Profit This Month' && e.value < 0) ? Colors.red : null))
                        .toList(),
                  ),
                ],
              ),
            ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _StatCard({required this.label, required this.value, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? brandBlue;
    return Card(
      elevation: 0,
      color: c.withOpacity(0.08),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: c)),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: Colors.black54, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

// ---------------- CUSTOMERS ----------------

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});
  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('customers').select().order('created_at', ascending: false).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _customerSheet({Map<String, dynamic>? existing}) async {
    final name = TextEditingController(text: existing?['full_name']?.toString() ?? '');
    final mobile = TextEditingController(text: existing?['mobile']?.toString() ?? '');
    final locality = TextEditingController(text: existing?['locality']?.toString() ?? '');
    final address = TextEditingController(text: existing?['address']?.toString() ?? '');
    String type = existing?['customer_type']?.toString() ?? 'tenant';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Customer' : 'Edit Customer', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Full name *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: mobile, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: locality, decoration: const InputDecoration(labelText: 'Locality', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: address, decoration: const InputDecoration(labelText: 'Address', border: OutlineInputBorder()), maxLines: 2),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(labelText: 'Type', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'owner', child: Text('Owner')),
                    DropdownMenuItem(value: 'tenant', child: Text('Tenant')),
                    DropdownMenuItem(value: 'both', child: Text('Both')),
                  ],
                  onChanged: (v) => setSheet(() => type = v ?? 'tenant'),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      if (name.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Name is required')));
                        return;
                      }
                      if (mobile.text.trim().isNotEmpty && mobile.text.trim().length < 10) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a valid mobile number')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {
        'full_name': name.text.trim(),
        'mobile': mobile.text.trim(),
        'locality': locality.text.trim(),
        'address': address.text.trim(),
        'customer_type': type,
      };
      try {
        if (existing == null) {
          await crm.from('customers').insert(payload);
        } else {
          await crm.from('customers').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  Future<void> _deleteCustomer(Map<String, dynamic> c) async {
    if (!await confirmDelete(context, 'customer')) return;
    try {
      await crm.from('customers').delete().eq('id', c['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Customers'),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _customerSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? const _EmptyState(text: 'No customers yet. Tap + to add one.')
                  : ListView.separated(
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final c = _rows[i];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: brandBlue.withOpacity(0.15),
                            child: Text((c['full_name'] ?? '?').toString().substring(0, 1).toUpperCase(), style: const TextStyle(color: brandBlue)),
                          ),
                          title: Text(c['full_name']?.toString() ?? ''),
                          subtitle: Text('${c['mobile'] ?? ''} · ${c['locality'] ?? ''}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(c['customer_type']?.toString() ?? ''),
                              RecordMenu(onEdit: () => _customerSheet(existing: c), onDelete: () => _deleteCustomer(c)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

// ---------------- LEADS ----------------

const leadStatuses = ['New', 'Contacted', 'Interested', 'Follow-up', 'Booking Confirmed', 'Not Interested', 'Not Reachable', 'Converted', 'Closed'];

class LeadsScreen extends StatefulWidget {
  const LeadsScreen({super.key});
  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends State<LeadsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('leads').select().order('created_at', ascending: false).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _leadSheet({Map<String, dynamic>? existing}) async {
    String leadType = existing?['lead_type']?.toString() ?? 'tenant';
    final remarks = TextEditingController(text: existing?['remarks']?.toString() ?? '');
    final source = TextEditingController(text: existing?['source']?.toString() ?? '');
    DateTime? followup = existing?['followup_date'] != null ? DateTime.tryParse(existing!['followup_date'].toString()) : null;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Lead' : 'Edit Lead', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: leadType,
                  decoration: const InputDecoration(labelText: 'Lead type', border: OutlineInputBorder()),
                  items: const [DropdownMenuItem(value: 'owner', child: Text('Owner')), DropdownMenuItem(value: 'tenant', child: Text('Tenant'))],
                  onChanged: (v) => setSheet(() => leadType = v ?? 'tenant'),
                ),
                const SizedBox(height: 10),
                TextField(controller: source, decoration: const InputDecoration(labelText: 'Source (e.g. WhatsApp, Referral)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: remarks, decoration: const InputDecoration(labelText: 'Remarks', border: OutlineInputBorder()), maxLines: 2),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event, size: 16),
                  label: Text(followup == null ? 'Pick follow-up date' : dfmt.format(followup!)),
                  onPressed: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: followup ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (picked != null) setSheet(() => followup = picked);
                  },
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(style: FilledButton.styleFrom(backgroundColor: brandBlue), onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {
        'lead_type': leadType,
        'source': source.text.trim(),
        'remarks': remarks.text.trim(),
        'followup_date': followup?.toIso8601String().substring(0, 10),
      };
      try {
        if (existing == null) {
          await crm.from('leads').insert({...payload, 'status': 'New'});
        } else {
          await crm.from('leads').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  Future<void> _deleteLead(Map<String, dynamic> l) async {
    if (!await confirmDelete(context, 'lead')) return;
    try {
      await crm.from('leads').delete().eq('id', l['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _changeStatus(Map<String, dynamic> lead) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: leadStatuses
              .map((s) => ListTile(title: Text(s), trailing: lead['status'] == s ? const Icon(Icons.check, color: brandBlue) : null, onTap: () => Navigator.pop(ctx, s)))
              .toList(),
        ),
      ),
    );
    if (chosen != null && chosen != lead['status']) {
      try {
        await crm.from('leads').update({'status': chosen}).eq('id', lead['id']);
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Leads'),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _leadSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? const _EmptyState(text: 'No leads yet. Tap + to add one.')
                  : ListView.separated(
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final l = _rows[i];
                        return ListTile(
                          title: Text('${l['lead_type'] ?? ''} · ${l['source'] ?? ''}'),
                          subtitle: Text(l['remarks']?.toString() ?? ''),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onTap: () => _changeStatus(l),
                                child: Chip(label: Text(l['status']?.toString() ?? '', style: const TextStyle(fontSize: 11)), backgroundColor: brandBlue.withOpacity(0.1)),
                              ),
                              RecordMenu(onEdit: () => _leadSheet(existing: l), onDelete: () => _deleteLead(l)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

// ---------------- AGREEMENTS ----------------

const agreementStatuses = [
  'New Enquiry', 'Customer Contacted', 'Booking Confirmed', 'Documents Pending', 'Documents Verified',
  'Draft Prepared', 'Appointment Scheduled', 'Registration In Process', 'Agreement Completed', 'Document Delivered', 'Cancelled',
];

class AgreementsScreen extends StatefulWidget {
  const AgreementsScreen({super.key});
  @override
  State<AgreementsScreen> createState() => _AgreementsScreenState();
}

class _AgreementsScreenState extends State<AgreementsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('agreements').select().order('created_at', ascending: false).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _agreementSheet({Map<String, dynamic>? existing}) async {
    final number = TextEditingController(text: existing?['agreement_number']?.toString() ?? '');
    final rent = TextEditingController(text: existing?['monthly_rent']?.toString() ?? '');
    final deposit = TextEditingController(text: existing?['security_deposit']?.toString() ?? '');
    final duration = TextEditingController(text: existing?['duration_months']?.toString() ?? '11');
    DateTime? startDate = existing?['start_date'] != null ? DateTime.tryParse(existing!['start_date'].toString()) : null;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Agreement' : 'Edit Agreement', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: number, decoration: const InputDecoration(labelText: 'Agreement number', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: rent, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly rent', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: deposit, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Security deposit', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                TextField(controller: duration, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration (months)', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event, size: 16),
                  label: Text(startDate == null ? 'Pick start date' : dfmt.format(startDate!)),
                  onPressed: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: startDate ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (picked != null) setSheet(() => startDate = picked);
                  },
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      final months = int.tryParse(duration.text.trim());
                      if (months == null || months <= 0) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a valid duration in months')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      final months = int.tryParse(duration.text.trim()) ?? 11;
      final endDate = startDate != null ? DateTime(startDate!.year, startDate!.month + months, startDate!.day) : null;
      final payload = {
        'agreement_number': number.text.trim().isEmpty ? null : number.text.trim(),
        'monthly_rent': double.tryParse(rent.text.trim()),
        'security_deposit': double.tryParse(deposit.text.trim()),
        'duration_months': months,
        'start_date': startDate?.toIso8601String().substring(0, 10),
        'end_date': endDate?.toIso8601String().substring(0, 10),
      };
      try {
        if (existing == null) {
          await crm.from('agreements').insert({...payload, 'status': 'New Enquiry'});
        } else {
          await crm.from('agreements').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  Future<void> _deleteAgreement(Map<String, dynamic> a) async {
    if (!await confirmDelete(context, 'agreement')) return;
    try {
      await crm.from('agreements').delete().eq('id', a['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Widget? _expiryChip(Map<String, dynamic> a) {
    if (a['status'] == 'Cancelled' || a['end_date'] == null) return null;
    final end = DateTime.tryParse(a['end_date'].toString());
    if (end == null) return null;
    final days = end.difference(DateTime.now()).inDays;
    String label;
    Color color;
    if (days < 0) {
      label = 'Expired';
      color = Colors.red;
    } else if (days <= 7) {
      label = 'Expires in $days d';
      color = Colors.red;
    } else if (days <= 15) {
      label = 'Expires in $days d';
      color = Colors.orange;
    } else if (days <= 30) {
      label = 'Expires in $days d';
      color = Colors.amber.shade800;
    } else {
      return null;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }

  Future<void> _changeStatus(Map<String, dynamic> a) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: agreementStatuses
              .map((s) => ListTile(title: Text(s), trailing: a['status'] == s ? const Icon(Icons.check, color: brandBlue) : null, onTap: () => Navigator.pop(ctx, s)))
              .toList(),
        ),
      ),
    );
    if (chosen != null && chosen != a['status']) {
      try {
        await crm.from('agreements').update({'status': chosen}).eq('id', a['id']);
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Agreements'),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _agreementSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? const _EmptyState(text: 'No agreements yet. Tap + to add one.')
                  : ListView.separated(
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final a = _rows[i];
                        final rent = (a['monthly_rent'] as num?)?.toDouble() ?? 0;
                        final chip = _expiryChip(a);
                        return ListTile(
                          title: Text(a['agreement_number']?.toString() ?? 'Agreement'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(rent > 0 ? '${currency.format(rent)}/month' : ''),
                              if (chip != null) chip,
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onTap: () => _changeStatus(a),
                                child: Chip(label: Text(a['status']?.toString() ?? '', style: const TextStyle(fontSize: 10)), backgroundColor: brandBlue.withOpacity(0.1)),
                              ),
                              RecordMenu(onEdit: () => _agreementSheet(existing: a), onDelete: () => _deleteAgreement(a)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

// ---------------- TASKS ----------------

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('tasks').select().order('due_date', ascending: true).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _taskSheet({Map<String, dynamic>? existing}) async {
    final title = TextEditingController(text: existing?['title']?.toString() ?? '');
    DateTime? due = existing?['due_date'] != null ? DateTime.tryParse(existing!['due_date'].toString()) : null;
    String priority = existing?['priority']?.toString() ?? 'medium';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Task' : 'Edit Task', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: title, decoration: const InputDecoration(labelText: 'Task title *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: priority,
                  decoration: const InputDecoration(labelText: 'Priority', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'low', child: Text('Low')),
                    DropdownMenuItem(value: 'medium', child: Text('Medium')),
                    DropdownMenuItem(value: 'high', child: Text('High')),
                    DropdownMenuItem(value: 'urgent', child: Text('Urgent')),
                  ],
                  onChanged: (v) => setSheet(() => priority = v ?? 'medium'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(due == null ? 'Pick due date' : dfmt.format(due!)),
                  onPressed: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: due ?? DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (picked != null) setSheet(() => due = picked);
                  },
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      if (title.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Task title is required')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {'title': title.text.trim(), 'due_date': due?.toIso8601String().substring(0, 10), 'priority': priority};
      try {
        if (existing == null) {
          await crm.from('tasks').insert({...payload, 'status': 'open'});
        } else {
          await crm.from('tasks').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  Future<void> _deleteTask(Map<String, dynamic> t) async {
    if (!await confirmDelete(context, 'task')) return;
    try {
      await crm.from('tasks').delete().eq('id', t['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _toggle(Map<String, dynamic> t) async {
    final newStatus = t['status'] == 'done' ? 'open' : 'done';
    try {
      await crm.from('tasks').update({'status': newStatus}).eq('id', t['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Tasks'),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _taskSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? const _EmptyState(text: 'No tasks yet. Tap + to add one.')
                  : ListView.separated(
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final t = _rows[i];
                        return CheckboxListTile(
                          value: t['status'] == 'done',
                          onChanged: (_) => _toggle(t),
                          title: Text(t['title']?.toString() ?? ''),
                          subtitle: Text('${t['due_date'] != null ? dfmt.format(DateTime.parse(t['due_date'])) : 'No due date'} · ${t['priority'] ?? ''}'),
                          secondary: RecordMenu(onEdit: () => _taskSheet(existing: t), onDelete: () => _deleteTask(t)),
                        );
                      },
                    ),
            ),
    );
  }
}

// ---------------- PAYMENTS ----------------

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('payments').select().order('payment_date', ascending: false).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _paymentSheet({Map<String, dynamic>? existing}) async {
    final amount = TextEditingController(text: existing?['amount']?.toString() ?? '');
    final ref = TextEditingController(text: existing?['transaction_reference']?.toString() ?? '');
    String method = existing?['payment_method']?.toString() ?? 'cash';
    String status = existing?['payment_status']?.toString() ?? 'paid';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 16, right: 16, top: 16),
        child: StatefulBuilder(
          builder: (ctx, setSheet) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Payment' : 'Edit Payment', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount *', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: method,
                  decoration: const InputDecoration(labelText: 'Method', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(value: 'upi', child: Text('UPI')),
                    DropdownMenuItem(value: 'bank_transfer', child: Text('Bank Transfer')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (v) => setSheet(() => method = v ?? 'cash'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'paid', child: Text('Paid')),
                    DropdownMenuItem(value: 'pending', child: Text('Pending')),
                    DropdownMenuItem(value: 'partial', child: Text('Partial')),
                    DropdownMenuItem(value: 'refunded', child: Text('Refunded')),
                  ],
                  onChanged: (v) => setSheet(() => status = v ?? 'paid'),
                ),
                const SizedBox(height: 10),
                TextField(controller: ref, decoration: const InputDecoration(labelText: 'Reference (optional)', border: OutlineInputBorder())),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: brandBlue),
                    onPressed: () {
                      if (double.tryParse(amount.text.trim()) == null) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a valid amount')));
                        return;
                      }
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('Save'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {
        'amount': double.tryParse(amount.text.trim()) ?? 0,
        'payment_method': method,
        'payment_status': status,
        'transaction_reference': ref.text.trim(),
      };
      try {
        if (existing == null) {
          await crm.from('payments').insert(payload);
        } else {
          await crm.from('payments').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  Future<void> _deletePayment(Map<String, dynamic> p) async {
    if (!await confirmDelete(context, 'payment')) return;
    try {
      await crm.from('payments').delete().eq('id', p['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payments'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _paymentSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? const _EmptyState(text: 'No payments recorded yet.')
                  : ListView.separated(
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final p = _rows[i];
                        final amt = (p['amount'] as num?)?.toDouble() ?? 0;
                        return ListTile(
                          leading: const Icon(Icons.payments_outlined, color: brandBlue),
                          title: Text(currency.format(amt)),
                          subtitle: Text('${p['payment_method'] ?? ''} · ${p['payment_date'] ?? ''}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(p['payment_status']?.toString() ?? ''),
                              RecordMenu(onEdit: () => _paymentSheet(existing: p), onDelete: () => _deletePayment(p)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

// ---------------- EXPENSES ----------------

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});
  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('expenses').select().order('expense_date', ascending: false).limit(300);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _expenseSheet({Map<String, dynamic>? existing}) async {
    final category = TextEditingController(text: existing?['category']?.toString() ?? '');
    final desc = TextEditingController(text: existing?['description']?.toString() ?? '');
    final amount = TextEditingController(text: existing?['amount']?.toString() ?? '');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom, left: 16, right: 16, top: 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(existing == null ? 'Add Expense' : 'Edit Expense', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(controller: category, decoration: const InputDecoration(labelText: 'Category *', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: desc, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount *', border: OutlineInputBorder())),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: brandBlue),
                  onPressed: () {
                    if (category.text.trim().isEmpty || double.tryParse(amount.text.trim()) == null) {
                      ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Enter a category and a valid amount')));
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Save'),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
    if (ok == true) {
      final payload = {'category': category.text.trim(), 'description': desc.text.trim(), 'amount': double.tryParse(amount.text.trim()) ?? 0};
      try {
        if (existing == null) {
          await crm.from('expenses').insert(payload);
        } else {
          await crm.from('expenses').update(payload).eq('id', existing['id']);
        }
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  Future<void> _deleteExpense(Map<String, dynamic> e) async {
    if (!await confirmDelete(context, 'expense')) return;
    try {
      await crm.from('expenses').delete().eq('id', e['id']);
      _load();
    } catch (err) {
      if (mounted) _showError(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expenses'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: () => _expenseSheet(), child: const Icon(Icons.add, color: Colors.white)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? const _EmptyState(text: 'No expenses recorded yet.')
                  : ListView.separated(
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final e = _rows[i];
                        final amt = (e['amount'] as num?)?.toDouble() ?? 0;
                        return ListTile(
                          leading: const Icon(Icons.receipt_long_outlined, color: Colors.redAccent),
                          title: Text(e['category']?.toString() ?? ''),
                          subtitle: Text(e['description']?.toString() ?? ''),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(currency.format(amt), style: const TextStyle(color: Colors.red)),
                              RecordMenu(onEdit: () => _expenseSheet(existing: e), onDelete: () => _deleteExpense(e)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

// ---------------- STAFF (read-only) ----------------

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});
  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('profiles').select().order('created_at', ascending: false);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Staff'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                children: [
                  Container(
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.amber.withOpacity(0.15), borderRadius: BorderRadius.circular(10)),
                    child: const Text(
                      'Adding new staff logins from the app isn\'t available yet — it needs a privileged Supabase key that isn\'t configured. Create new staff logins from the web dashboard for now.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  if (_rows.isEmpty)
                    const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('No staff found.', style: TextStyle(color: Colors.grey))))
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final s = _rows[i];
                        return ListTile(
                          leading: Icon(Icons.verified_user, color: s['active'] == true ? Colors.green : Colors.grey),
                          title: Text(s['full_name']?.toString() ?? ''),
                          subtitle: Text(s['email']?.toString() ?? ''),
                          trailing: Text(s['role']?.toString() ?? ''),
                        );
                      },
                    ),
                ],
              ),
            ),
    );
  }
}

// ---------------- DOCUMENTS / KYC ----------------

const documentTypes = [
  'owner_aadhaar',
  'owner_pan',
  'tenant_aadhaar',
  'tenant_pan',
  'property_document',
  'supporting_document',
  'agreement_draft',
  'registered_agreement',
];

String documentTypeLabel(String t) {
  switch (t) {
    case 'owner_aadhaar':
      return 'Owner Aadhaar';
    case 'owner_pan':
      return 'Owner PAN';
    case 'tenant_aadhaar':
      return 'Tenant Aadhaar';
    case 'tenant_pan':
      return 'Tenant PAN';
    case 'property_document':
      return 'Property Document';
    case 'supporting_document':
      return 'Supporting Document';
    case 'agreement_draft':
      return 'Agreement Draft';
    case 'registered_agreement':
      return 'Registered Agreement';
    default:
      return t;
  }
}

class CustomerPickerScreen extends StatefulWidget {
  const CustomerPickerScreen({super.key});
  @override
  State<CustomerPickerScreen> createState() => _CustomerPickerScreenState();
}

class _CustomerPickerScreenState extends State<CustomerPickerScreen> {
  List<Map<String, dynamic>> _all = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _loading = true;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await crm.from('customers').select('id, full_name, mobile, customer_type').order('full_name').limit(500);
      setState(() {
        _all = List<Map<String, dynamic>>.from(data);
        _filtered = _all;
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  void _filter(String q) {
    setState(() {
      _filtered = _all.where((c) {
        final name = (c['full_name'] ?? '').toString().toLowerCase();
        final mobile = (c['mobile'] ?? '').toString();
        return name.contains(q.toLowerCase()) || mobile.contains(q);
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Select Customer'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: _search,
                    onChanged: _filter,
                    decoration: const InputDecoration(labelText: 'Search by name or mobile', border: OutlineInputBorder(), prefixIcon: Icon(Icons.search)),
                  ),
                ),
                Expanded(
                  child: _filtered.isEmpty
                      ? const _EmptyState(text: 'No customers found.')
                      : ListView.separated(
                          itemCount: _filtered.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final c = _filtered[i];
                            return ListTile(
                              title: Text(c['full_name']?.toString() ?? ''),
                              subtitle: Text('${c['mobile'] ?? ''} · ${c['customer_type'] ?? ''}'),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => CustomerDocumentsScreen(customerId: c['id'].toString(), customerName: c['full_name']?.toString() ?? '')),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class CustomerDocumentsScreen extends StatefulWidget {
  final String customerId;
  final String customerName;
  const CustomerDocumentsScreen({super.key, required this.customerId, required this.customerName});
  @override
  State<CustomerDocumentsScreen> createState() => _CustomerDocumentsScreenState();
}

class _CustomerDocumentsScreenState extends State<CustomerDocumentsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await crm.from('documents').select().eq('customer_id', widget.customerId).order('created_at', ascending: false);
      setState(() {
        _rows = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _upload() async {
    String type = documentTypes.first;
    final chosenType = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: StatefulBuilder(
          builder: (ctx, setSheet) => Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Document type', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: type,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  items: documentTypes.map((t) => DropdownMenuItem(value: t, child: Text(documentTypeLabel(t)))).toList(),
                  onChanged: (v) => setSheet(() => type = v ?? documentTypes.first),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(style: FilledButton.styleFrom(backgroundColor: brandBlue), onPressed: () => Navigator.pop(ctx, type), child: const Text('Continue')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosenType == null || !mounted) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.camera_alt), title: const Text('Take photo'), onTap: () => Navigator.pop(ctx, ImageSource.camera)),
            ListTile(leading: const Icon(Icons.photo_library), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final picked = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 70);
      if (picked == null) return;
      setState(() => _uploading = true);
      final bytes = await picked.readAsBytes();
      final path = '${widget.customerId}/${chosenType}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await supabase.storage.from('documents').uploadBinary(path, Uint8List.fromList(bytes), fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
      await crm.from('documents').insert({
        'customer_id': widget.customerId,
        'document_type': chosenType,
        'storage_path': path,
        'verification_status': 'pending',
        'uploaded_by': supabase.auth.currentUser?.id,
      });
      setState(() => _uploading = false);
      _load();
    } catch (e) {
      setState(() => _uploading = false);
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _view(Map<String, dynamic> d) async {
    try {
      final url = await supabase.storage.from('documents').createSignedUrl(d['storage_path'].toString(), 3600);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => DocumentViewerScreen(url: url, title: documentTypeLabel(d['document_type']?.toString() ?? ''))));
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Future<void> _setStatus(Map<String, dynamic> d) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: ['pending', 'verified', 'rejected']
              .map((s) => ListTile(title: Text(s), trailing: d['verification_status'] == s ? const Icon(Icons.check, color: brandBlue) : null, onTap: () => Navigator.pop(ctx, s)))
              .toList(),
        ),
      ),
    );
    if (chosen != null && chosen != d['verification_status']) {
      try {
        await crm.from('documents').update({'verification_status': chosen}).eq('id', d['id']);
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  Future<void> _delete(Map<String, dynamic> d) async {
    if (!await confirmDelete(context, 'document')) return;
    try {
      await supabase.storage.from('documents').remove([d['storage_path'].toString()]);
      await crm.from('documents').delete().eq('id', d['id']);
      _load();
    } catch (e) {
      if (mounted) _showError(context, e);
    }
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'verified':
        return Colors.green;
      case 'rejected':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.customerName), backgroundColor: brandBlue, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton(
        backgroundColor: brandBlue,
        onPressed: _uploading ? null : _upload,
        child: _uploading ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.upload_file, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _rows.isEmpty
                  ? const _EmptyState(text: 'No documents yet. Tap the upload button to add Aadhaar, PAN or property papers.')
                  : ListView.separated(
                      itemCount: _rows.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final d = _rows[i];
                        final status = d['verification_status']?.toString() ?? 'pending';
                        return ListTile(
                          leading: const Icon(Icons.description, color: brandBlue),
                          title: Text(documentTypeLabel(d['document_type']?.toString() ?? '')),
                          subtitle: Text(d['created_at'] != null ? dfmt.format(DateTime.parse(d['created_at']).toLocal()) : ''),
                          onTap: () => _view(d),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onTap: () => _setStatus(d),
                                child: Chip(label: Text(status, style: const TextStyle(fontSize: 10, color: Colors.white)), backgroundColor: _statusColor(status)),
                              ),
                              IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20), onPressed: () => _delete(d)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

class DocumentViewerScreen extends StatelessWidget {
  final String url;
  final String title;
  const DocumentViewerScreen({super.key, required this.url, required this.title});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), backgroundColor: brandBlue, foregroundColor: Colors.white),
      backgroundColor: Colors.black,
      body: Center(
        child: InteractiveViewer(
          child: Image.network(
            url,
            loadingBuilder: (ctx, child, progress) => progress == null ? child : const CircularProgressIndicator(color: Colors.white),
            errorBuilder: (ctx, err, st) => const Padding(padding: EdgeInsets.all(24), child: Text('Could not load this document.', style: TextStyle(color: Colors.white))),
          ),
        ),
      ),
    );
  }
}

// ---------------- REPORTS (basic) ----------------

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  bool _loading = true;
  Map<String, dynamic> _r = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final todayStr = DateTime.now().toIso8601String().substring(0, 10);
      final monthStart = DateTime(DateTime.now().year, DateTime.now().month, 1).toIso8601String().substring(0, 10);

      final newLeadsToday = await crm.from('leads').select('id').gte('created_at', todayStr).count(CountOption.exact);
      final convertedTotal = await crm.from('leads').select('id').eq('status', 'Converted').count(CountOption.exact);
      final totalLeads = await crm.from('leads').select('id').count(CountOption.exact);

      final paymentsRows = List<Map<String, dynamic>>.from(await crm.from('payments').select('amount, payment_status, payment_date'));
      final expensesRows = List<Map<String, dynamic>>.from(await crm.from('expenses').select('amount, expense_date'));

      double todayCollection = 0, monthCollection = 0, monthExpense = 0, todayExpense = 0;
      for (final p in paymentsRows) {
        if (p['payment_status'] != 'paid') continue;
        final amt = (p['amount'] as num?)?.toDouble() ?? 0;
        final d = p['payment_date']?.toString() ?? '';
        if (d == todayStr) todayCollection += amt;
        if (d.compareTo(monthStart) >= 0) monthCollection += amt;
      }
      for (final e in expensesRows) {
        final amt = (e['amount'] as num?)?.toDouble() ?? 0;
        final d = e['expense_date']?.toString() ?? '';
        if (d == todayStr) todayExpense += amt;
        if (d.compareTo(monthStart) >= 0) monthExpense += amt;
      }

      setState(() {
        _r = {
          'New leads today': newLeadsToday.count,
          'Lead conversion rate': totalLeads.count == 0 ? '0%' : '${(convertedTotal.count * 100 / totalLeads.count).toStringAsFixed(0)}%',
          "Today's collection": currency.format(todayCollection),
          "Today's expenses": currency.format(todayExpense),
          'This month collection': currency.format(monthCollection),
          'This month expenses': currency.format(monthExpense),
          'This month profit': currency.format(monthCollection - monthExpense),
        };
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reports'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Basic summary shown here. CSV/PDF export and the full report set (per-locality, staff performance, etc.) are not built yet.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  ..._r.entries.map(
                    (e) => Card(
                      child: ListTile(title: Text(e.key), trailing: Text('${e.value}', style: const TextStyle(fontWeight: FontWeight.bold, color: brandBlue))),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

// ---------------- MORE ----------------

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('More'),
      body: ListView(
        children: [
          ListTile(leading: const Icon(Icons.task_alt, color: brandBlue), title: const Text('Tasks'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TasksScreen()))),
          ListTile(leading: const Icon(Icons.payments, color: brandBlue), title: const Text('Payments'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PaymentsScreen()))),
          ListTile(leading: const Icon(Icons.receipt_long, color: brandBlue), title: const Text('Expenses'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpensesScreen()))),
          ListTile(leading: const Icon(Icons.badge, color: brandBlue), title: const Text('Staff'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffScreen()))),
          ListTile(leading: const Icon(Icons.folder_shared, color: brandBlue), title: const Text('Documents / KYC'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CustomerPickerScreen()))),
          ListTile(leading: const Icon(Icons.bar_chart, color: brandBlue), title: const Text('Reports'), trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen()))),
          const Divider(),
          ListTile(leading: const Icon(Icons.logout, color: Colors.red), title: const Text('Log out', style: TextStyle(color: Colors.red)), onTap: () => supabase.auth.signOut()),
        ],
      ),
    );
  }
}
