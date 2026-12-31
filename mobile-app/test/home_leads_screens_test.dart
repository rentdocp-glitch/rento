// Widget tests for the Home (quick add) and Leads screens, run against a
// fake Supabase server so they need no network. They cover what the pure
// tests in business_logic_test.dart can't: which leads each tab shows, what
// Home sends when a lead is saved, and that both layouts fit a small phone.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:rento_crm/main.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _day(int offset) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day + offset).toIso8601String().substring(0, 10);
}

Map<String, dynamic> _lead(int id, String status, {String? date, String? time, String area = 'Baner', String? remarks}) => {
      'id': '$id',
      'status': status,
      'lead_type': 'tenant',
      'location': area,
      'remarks': remarks,
      'followup_date': date,
      'followup_time': time,
      'created_at': '2026-12-0${id}T10:00:00Z',
      'customer': {'full_name': 'Customer $id', 'mobile': '900000000$id', 'mobile_digits': '900000000$id'},
    };

final _leads = [
  _lead(1, 'Follow-up', date: _day(-1), time: '18:00:00', area: 'Wakad'),
  _lead(2, 'Follow-up', date: _day(0), time: '16:00:00', remarks: 'Owner se baat karke batayenge'),
  _lead(3, 'Follow-up', date: _day(0), time: '11:00:00'),
  _lead(4, 'Follow-up', date: _day(3), time: '11:00:00'),
  _lead(5, 'New', area: 'Narhe'),
  _lead(6, 'Closed', date: _day(-5), time: '11:00:00'),
  _lead(7, 'Not Reachable'),
];

final _inserts = <String, Map<String, dynamic>>{};

Future<http.Response> _server(http.Request r) async {
  final table = r.url.pathSegments.last;
  http.Response ok(Object body, {int? count}) => http.Response(jsonEncode(body), r.method == 'POST' ? 201 : 200,
      request: r, headers: {'content-type': 'application/json; charset=utf-8', if (count != null) 'content-range': '0-0/$count'});
  if (r.method == 'POST') {
    _inserts[table] = Map<String, dynamic>.from(jsonDecode(r.body) as Map);
    return ok({'id': 'c1', ..._inserts[table]!});
  }
  final wantsCount = (r.headers['Prefer'] ?? r.headers['prefer'] ?? '').contains('count=');
  if (table == 'leads') {
    return wantsCount ? ok([], count: 3) : ok(r.url.query.contains('status=eq') ? _leads.where((l) => l['status'] == 'Follow-up').toList() : _leads);
  }
  return ok([], count: 0);
}

Future<void> _pump(WidgetTester tester, Widget screen, {double height = 800}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(360, height); // a small Android phone
  addTearDown(tester.view.reset);
  late final ThemeData appTheme;
  await tester.pumpWidget(Builder(builder: (context) {
    appTheme = (const RentoApp().build(context) as MaterialApp).theme!;
    return const SizedBox();
  }));
  await tester.pumpWidget(MaterialApp(theme: appTheme, home: screen));
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

double _y(WidgetTester t, String text) => t.getTopLeft(find.text(text)).dy;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await Supabase.initialize(
      url: 'http://localhost',
      anonKey: 'test',
      httpClient: MockClient(_server),
      authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage(), pkceAsyncStorage: _NoStorage(), detectSessionInUri: false, autoRefreshToken: false),
    );
  });
  setUp(_inserts.clear);

  testWidgets('Leads opens on late + today, in calling order', (tester) async {
    await _pump(tester, const LeadsScreen());
    expect(find.text('Aaj 3'), findsOneWidget);
    expect(find.text('Follow-up 4'), findsOneWidget);
    expect(find.text('Late ho gaye (1)'), findsOneWidget);
    expect(find.text('Aaj (2)'), findsOneWidget);
    expect(_y(tester, 'Customer 1'), lessThan(_y(tester, 'Customer 3')));
    expect(_y(tester, 'Customer 3'), lessThan(_y(tester, 'Customer 2')));
    expect(find.text('Customer 4'), findsNothing);
    expect(find.text('Customer 6'), findsNothing); // closed: old date is not "late"
  });

  testWidgets('Leads search covers every tab, by area and by number', (tester) async {
    await _pump(tester, const LeadsScreen());
    await tester.enterText(find.byType(TextField), 'narhe');
    await tester.pump();
    expect(find.text('Customer 5'), findsOneWidget);
    expect(find.text('Customer 1'), findsNothing);
    await tester.enterText(find.byType(TextField), '+91 90000 00007');
    await tester.pump();
    expect(find.text('Customer 7'), findsOneWidget);
    expect(find.text('Customer 5'), findsNothing);
  });

  testWidgets('Leads filter button reaches statuses without a tab', (tester) async {
    await _pump(tester, const LeadsScreen());
    await tester.tap(find.byIcon(Icons.filter_list));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not Reachable'));
    await tester.pumpAndSettle();
    expect(find.text('Customer 7'), findsOneWidget);
    expect(find.text('Not Reachable · 1 leads'), findsOneWidget);
    await tester.tap(find.text('New 1'));
    await tester.pump();
    expect(find.text('Customer 5'), findsOneWidget);
    expect(find.text('Customer 7'), findsNothing);
  });

  testWidgets('Home saves a follow-up picked with the one-tap chips', (tester) async {
    await _pump(tester, const QuickLeadHomeScreen(), height: 1400);
    expect(find.text('3'), findsOneWidget); // follow-ups due
    await tester.enterText(find.byType(TextField).at(0), 'Asha');
    await tester.enterText(find.byType(TextField).at(1), '9000000009');
    await tester.tap(find.text('Wakad'));
    await tester.tap(find.text('Kal'));
    await tester.tap(find.text('4 PM'));
    await tester.pump();
    await tester.tap(find.text('Lead save karein'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(_inserts['leads'], containsPair('status', 'Follow-up'));
    expect(_inserts['leads'], containsPair('location', 'Wakad'));
    expect(_inserts['leads'], containsPair('followup_date', _day(1)));
    expect(_inserts['leads'], containsPair('followup_time', '16:00:00'));
    expect(_inserts.containsKey('agreements'), isFalse);
  });

  testWidgets('Home saves a closed lead with its agreement', (tester) async {
    await _pump(tester, const QuickLeadHomeScreen(), height: 1400);
    await tester.enterText(find.byType(TextField).at(0), 'Asha');
    await tester.enterText(find.byType(TextField).at(1), '9000000009');
    await tester.tap(find.text('Closed').first);
    await tester.pump();
    await tester.tap(find.text('Aaj'));
    await tester.tap(find.text('11'));
    await tester.pump();
    await tester.tap(find.text('Lead save karein'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(_inserts['leads'], containsPair('status', 'Closed'));
    expect(_inserts['agreements'], containsPair('start_date', _day(0)));
    expect(_inserts['agreements'], containsPair('duration_months', 11));
  });
}

class _NoStorage extends GotrueAsyncStorage {
  const _NoStorage();
  @override
  Future<String?> getItem({required String key}) async => null;
  @override
  Future<void> removeItem({required String key}) async {}
  @override
  Future<void> setItem({required String key, required String value}) async {}
}
