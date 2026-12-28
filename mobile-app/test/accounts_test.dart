import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_bangladesh/core/offline.dart';
import 'package:happy_bangladesh/dsr/settlement_page.dart';
import 'package:happy_bangladesh/dsr/stop_page.dart';
import 'package:happy_bangladesh/partner/closing_page.dart';
import 'package:happy_bangladesh/partner/settle_page.dart';

import 'fakes.dart';
import 'partner_test.dart' show shot, loadFonts;
import 'screens_test.dart' show fakeTest, tapText, see;

/// Money rules on the screens: old due apart from the bill, shop credit, missing goods, short + excess on one day.
Map<String, dynamic> _stop({double oldDue = 1200, double credit = 0, int stock = 20, int vanNeed = 0}) => {
      'id': '188', 'retailer_name': 'মিষ্টি স্টোর', 'phone': '', 'address': 'বাজার', 'lat': 24.2, 'lng': 88.7, 'sr_names': ['SR'],
      'companies': [
        {
          'id': '5', 'order_code': 'ORD-5', 'name': 'ACI', 'company_id': 4, 'sr': 'SR', 'ready_sale': false, 'status_key': 'assigned', 'cancelled': false,
          'items': [
            {'product_id': '1', 'name': 'সাবান', 'unit_type': 'Carton', 'qty_per_unit': 10, 'ordered_qty': 10, 'qty': 10, 'base_rate': 100, 'sr_rate': 105, 'stock': stock, 'van_need': vanNeed}
          ],
        }
      ],
      'damages': [], 'old_due_collected': 0, 'existing_due': oldDue, 'credit': credit, 'advance': 0, 'paid_amount': 0, 'order_paid': 0,
      'due_amount': 0, 'cancel_reason': '', 'status': 'Pending', 'editable': true, 'van_short': vanNeed > 0,
    };

Future<void> _open(WidgetTester t, Widget page) async {
  t.view.physicalSize = const Size(393, 852) * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await pumpApp(t, page);
  await settle(t);
}

Future<void> _openStop(WidgetTester t, Map<String, dynamic> s) => _open(t, StopPage(stop: s, reasons: const ['Shop Closed'], editable: true, damageProducts: const []));

Map<String, dynamic> _sent(String path) {
  final c = calls.lastWhere((c) => c.startsWith('POST $path '));
  return jsonDecode(c.substring('POST $path '.length)) as Map<String, dynamic>;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadFonts);

  fakeTest('payment: only today\'s bill is filled in', (t) async {
    await _openStop(t, _stop());
    await tapText(t, 'পরিশোধ ·', contains: true, last: true);
    await shot(t, 'acc_pay');
    expect(find.widgetWithText(TextField, '1050'), findsOneWidget);
    await tapText(t, 'নিশ্চিত করুন ·', contains: true);
    expect(_sent('/dsr/stops/188')['paid'], 1050);
    expect(_sent('/dsr/stops/188')['use_credit'], true);
  });

  fakeTest('payment: old due is typed separately', (t) async {
    await _openStop(t, _stop());
    await tapText(t, 'পরিশোধ ·', contains: true, last: true);
    await t.enterText(find.byType(TextField).at(1), '400');
    await settle(t);
    await shot(t, 'acc_pay_old');
    await tapText(t, 'নিশ্চিত করুন ·', contains: true);
    expect(_sent('/dsr/stops/188')['paid'], 1450);
  });

  fakeTest('payment sheet fits a small phone', (t) async {
    await _openStop(t, _stop(credit: 50));
    t.view.physicalSize = const Size(320, 568) * 2;
    await settle(t);
    await tapText(t, 'পরিশোধ ·', contains: true, last: true);
    await shot(t, 'acc_pay_small');
    await tapText(t, 'নিশ্চিত করুন ·', contains: true);
    expect(_sent('/dsr/stops/188')['paid'], 1000);
  });

  fakeTest('payment: no old due until the bill is full', (t) async {
    await _openStop(t, _stop());
    await tapText(t, 'পরিশোধ ·', contains: true, last: true);
    await t.enterText(find.byType(TextField).at(1), '400');
    await t.enterText(find.byType(TextField).at(0), '500');
    await settle(t);
    expect(find.text('আজকের বিল পুরো দিলে তবেই আগের বাকি নেওয়া যাবে।'), findsOneWidget);
    await tapText(t, 'নিশ্চিত করুন ·', contains: true);
    expect(_sent('/dsr/stops/188')['paid'], 500);
  });

  fakeTest('payment: shop credit comes off the bill', (t) async {
    await _openStop(t, _stop(oldDue: 0, credit: 195));
    await tapText(t, 'পরিশোধ ·', contains: true, last: true);
    expect(find.text('দোকানের আগের জমা'), findsOneWidget);
    await tapText(t, 'নিশ্চিত করুন ·', contains: true);
    expect(_sent('/dsr/stops/188')['paid'], 855);
  });

  fakeTest('short load is announced on the stop', (t) async {
    await _openStop(t, _stop(stock: 15, vanNeed: 20));
    await shot(t, 'acc_short');
    await see(t, '⚠ ভ্যানে কম', contains: true);
  });

  fakeTest('settlement: blocked while a delivery is still on the phone', (t) async {
    overrides['POST /dsr/stops/188'] = const NetFail();
    await OfflineQueue.instance.enqueue(QueuedOp(id: 'x1', method: 'POST', path: '/dsr/stops/188', body: const {}, label: 'x', at: 1));
    await _open(t, const SettlementPage());
    await tapText(t, 'না মিললেও পাঠান', contains: true);
    await see(t, 'এন্ট্রি এখনো ফোনে আছে', contains: true);
    expect(calls.any((c) => c.startsWith('POST /dsr/settlement')), isFalse);
    await OfflineQueue.instance.clearAll();
    await t.pump(const Duration(seconds: 6));
  });

  final fix = jsonDecode(File('test/fixtures/partner.json').readAsStringSync()) as Map<String, dynamic>;

  fakeTest('partner: missing goods ask whose they are', (t) async {
    final s = (fix['GET /partner/settlements']['settlements'] as List).map((e) => Map<String, dynamic>.from(e as Map)).firstWhere((s) => s['trip']['status_key'] == 'in_review');
    final item = Map<String, dynamic>.from((s['return_items'] as List).first as Map)..addAll({'expected_return_pcs': 10, 'base_rate': 100, 'dispatched_pcs': 30, 'qty_per_unit': 1});
    s['return_items'] = [item];
    final id = s['trip']['id'];
    overrides['POST /partner/settlements/$id/approve'] = {'ok': true, 'message': 'ok'};
    await _open(t, SettleDetail(s: s, types: const []));
    expect(find.textContaining('কার নামে যাবে?'), findsNothing);
    await tapText(t, '−'); // one piece less came back
    expect(find.text('1 পিস মাল কম (৳100) — কার নামে যাবে?'), findsOneWidget);
    await shot(t, 'acc_missing');
    for (var i = 0; i < 3; i++) {
      await tapText(t, '✓ ঠিক আছে · পরের ধাপ');
    }
    await tapText(t, '✓ মিলেছে', last: true);
    await tapText(t, 'হিসাব শেষ করুন', contains: true);
    expect(calls.any((c) => c.contains('/approve')), isFalse);
    await t.pump(const Duration(seconds: 5));
    await tapText(t, 'DM-এর নামে লিখুন');
    await tapText(t, 'হিসাব শেষ করুন', contains: true);
    expect(_sent('/partner/settlements/$id/approve')['missing_fix'], 'dm');
    await t.pump(const Duration(seconds: 5));
  });

  fakeTest('partner: a day with short and excess needs both answers', (t) async {
    final d = jsonDecode(jsonEncode(fix['GET /partner/day-closing'])) as Map<String, dynamic>;
    d['open_trips'] = [];
    d['lock'] = null;
    (d['closing']['cash'] as Map<String, dynamic>).addAll(<String, dynamic>{'diff': 0, 'short': -100, 'over': 100});
    d['closing']['variances'] = [
      {'dsr': 'করিম', 'diff': -100, 'note': null},
      {'dsr': 'রহিম', 'diff': 100, 'note': null},
    ];
    overrides['GET /partner/day-closing'] = d;
    overrides['POST /partner/day-closing/close'] = {'ok': true, 'message': 'ok'};
    await _open(t, const ClosingPage());
    await tapText(t, 'DM-এর নামে বাকি লিখুন');
    await shot(t, 'acc_close');
    expect(find.text('আগে গরমিলের উপায় বাছুন'), findsOneWidget);
    await tapText(t, 'দোকানের অগ্রিম');
    await tapText(t, '🌙 দিন বন্ধ করুন');
    await tapText(t, 'হ্যাঁ, বন্ধ করুন');
    final b = _sent('/partner/day-closing/close');
    expect([b['fix'], b['fix_over']], ['dm', 'adv']);
    await t.pump(const Duration(seconds: 5));
  });
}
