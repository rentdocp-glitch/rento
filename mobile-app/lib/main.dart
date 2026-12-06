import 'package:flutter/material.dart';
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

// ---------------- DASHBOARD ----------------

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, int> _counts = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final newLeads = await crm.from('leads').select('id').eq('status', 'New').count(CountOption.exact);
      final overdueTasks = await crm.from('tasks').select('id').eq('status', 'open').lte('due_date', DateTime.now().toIso8601String()).count(CountOption.exact);
      final customers = await crm.from('customers').select('id').count(CountOption.exact);
      final activeAgreements = await crm.from('agreements').select('id').neq('status', 'Cancelled').count(CountOption.exact);
      setState(() {
        _counts = {
          'New Leads': newLeads.count,
          'Overdue Tasks': overdueTasks.count,
          'Customers': customers.count,
          'Active Agreements': activeAgreements.count,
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
              child: GridView.count(
                padding: const EdgeInsets.all(16),
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.3,
                children: _counts.entries.map((e) => _StatCard(label: e.key, value: e.value)).toList(),
              ),
            ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final int value;
  const _StatCard({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: brandBlue.withOpacity(0.08),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('$value', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: brandBlue)),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: Colors.black54)),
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

  Future<void> _addCustomer() async {
    final name = TextEditingController();
    final mobile = TextEditingController();
    final locality = TextEditingController();
    final address = TextEditingController();
    String type = 'tenant';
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
                const Text('Add Customer', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Full name', border: OutlineInputBorder())),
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
                    onPressed: () => Navigator.pop(ctx, true),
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
    if (ok == true && name.text.trim().isNotEmpty) {
      try {
        await crm.from('customers').insert({
          'full_name': name.text.trim(),
          'mobile': mobile.text.trim(),
          'locality': locality.text.trim(),
          'address': address.text.trim(),
          'customer_type': type,
        });
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: topBar('Customers'),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: _addCustomer, child: const Icon(Icons.add, color: Colors.white)),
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
                          trailing: Text(c['customer_type']?.toString() ?? ''),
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

  Future<void> _addLead() async {
    String leadType = 'tenant';
    final remarks = TextEditingController();
    final source = TextEditingController();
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
                const Text('Add Lead', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
      try {
        await crm.from('leads').insert({'lead_type': leadType, 'source': source.text.trim(), 'remarks': remarks.text.trim(), 'status': 'New'});
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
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
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: _addLead, child: const Icon(Icons.add, color: Colors.white)),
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
                          trailing: GestureDetector(
                            onTap: () => _changeStatus(l),
                            child: Chip(label: Text(l['status']?.toString() ?? '', style: const TextStyle(fontSize: 11)), backgroundColor: brandBlue.withOpacity(0.1)),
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

  Future<void> _addAgreement() async {
    final number = TextEditingController();
    final rent = TextEditingController();
    final deposit = TextEditingController();
    final duration = TextEditingController(text: '11');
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
              const Text('Add Agreement', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(controller: number, decoration: const InputDecoration(labelText: 'Agreement number', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: rent, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly rent', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: deposit, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Security deposit', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: duration, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration (months)', border: OutlineInputBorder())),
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
    );
    if (ok == true) {
      try {
        await crm.from('agreements').insert({
          'agreement_number': number.text.trim().isEmpty ? null : number.text.trim(),
          'monthly_rent': double.tryParse(rent.text.trim()),
          'security_deposit': double.tryParse(deposit.text.trim()),
          'duration_months': int.tryParse(duration.text.trim()) ?? 11,
          'status': 'New Enquiry',
        });
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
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
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: _addAgreement, child: const Icon(Icons.add, color: Colors.white)),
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
                        return ListTile(
                          title: Text(a['agreement_number']?.toString() ?? 'Agreement'),
                          subtitle: Text(rent > 0 ? '${currency.format(rent)}/month' : ''),
                          trailing: GestureDetector(
                            onTap: () => _changeStatus(a),
                            child: Chip(label: Text(a['status']?.toString() ?? '', style: const TextStyle(fontSize: 10)), backgroundColor: brandBlue.withOpacity(0.1)),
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

  Future<void> _addTask() async {
    final title = TextEditingController();
    DateTime? due;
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
                const Text('Add Task', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: title, decoration: const InputDecoration(labelText: 'Task title', border: OutlineInputBorder())),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(due == null ? 'Pick due date' : dfmt.format(due!)),
                  onPressed: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                    if (picked != null) setSheet(() => due = picked);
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
    if (ok == true && title.text.trim().isNotEmpty) {
      try {
        await crm.from('tasks').insert({'title': title.text.trim(), 'due_date': due?.toIso8601String(), 'status': 'open', 'priority': 'medium'});
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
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
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: _addTask, child: const Icon(Icons.add, color: Colors.white)),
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
                          title: Text(t['title']?.toString() ?? '', style: TextDecoration.lineThrough == null ? null : null),
                          subtitle: Text(t['due_date'] != null ? dfmt.format(DateTime.parse(t['due_date'])) : 'No due date'),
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

  Future<void> _addPayment() async {
    final amount = TextEditingController();
    final ref = TextEditingController();
    String method = 'cash';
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
                const Text('Add Payment', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount', border: OutlineInputBorder())),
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
                TextField(controller: ref, decoration: const InputDecoration(labelText: 'Reference (optional)', border: OutlineInputBorder())),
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
    if (ok == true && amount.text.trim().isNotEmpty) {
      try {
        await crm.from('payments').insert({
          'amount': double.tryParse(amount.text.trim()) ?? 0,
          'payment_method': method,
          'transaction_reference': ref.text.trim(),
          'payment_status': 'paid',
        });
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payments'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: _addPayment, child: const Icon(Icons.add, color: Colors.white)),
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
                          trailing: Text(p['payment_status']?.toString() ?? ''),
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

  Future<void> _addExpense() async {
    final category = TextEditingController();
    final desc = TextEditingController();
    final amount = TextEditingController();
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
              const Text('Add Expense', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(controller: category, decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: desc, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount', border: OutlineInputBorder())),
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
    );
    if (ok == true && category.text.trim().isNotEmpty) {
      try {
        await crm.from('expenses').insert({'category': category.text.trim(), 'description': desc.text.trim(), 'amount': double.tryParse(amount.text.trim()) ?? 0});
        _load();
      } catch (e) {
        if (mounted) _showError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expenses'), backgroundColor: brandBlue, foregroundColor: Colors.white),
      floatingActionButton: FloatingActionButton(backgroundColor: brandBlue, onPressed: _addExpense, child: const Icon(Icons.add, color: Colors.white)),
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
                          trailing: Text(currency.format(amt), style: const TextStyle(color: Colors.red)),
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
              child: _rows.isEmpty
                  ? const _EmptyState(text: 'No staff found.')
                  : ListView.separated(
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
          const Divider(),
          ListTile(leading: const Icon(Icons.logout, color: Colors.red), title: const Text('Log out', style: TextStyle(color: Colors.red)), onTap: () => supabase.auth.signOut()),
        ],
      ),
    );
  }
}
