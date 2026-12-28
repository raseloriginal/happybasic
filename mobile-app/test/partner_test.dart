import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_bangladesh/partner/closing_page.dart';
import 'package:happy_bangladesh/partner/dues_page.dart';
import 'package:happy_bangladesh/partner/memo_page.dart';
import 'package:happy_bangladesh/partner/money_page.dart';
import 'package:happy_bangladesh/partner/partner_home.dart';
import 'package:happy_bangladesh/partner/people_page.dart';
import 'package:happy_bangladesh/partner/ready_page.dart';
import 'package:happy_bangladesh/partner/settle_page.dart';
import 'package:happy_bangladesh/partner/stock_page.dart';
import 'package:happy_bangladesh/partner/trips_page.dart';

import 'fakes.dart';
import 'screens_test.dart' show fakeTest, tapText, see;

/// Partner panel: every page with real server answers (test/fixtures/partner.json, taken from the demo partner).
/// SHOTS=<folder> in the environment also saves a picture of each page.
final _fix = jsonDecode(File('test/fixtures/partner.json').readAsStringSync()) as Map<String, dynamic>;
final _shots = Platform.environment['SHOTS'];

Future<void> loadFonts() async {
  final man = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in man) {
    final l = FontLoader(f['family'] as String);
    for (final a in f['fonts'] as List) {
      l.addFont(rootBundle.load(a['asset'] as String));
    }
    await l.load();
  }
}

Future<void> shot(WidgetTester t, String name) async {
  if (_shots == null) return;
  final b = t.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
  await t.runAsync(() async {
    final img = await b.toImage(pixelRatio: 1.5);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(d!.buffer.asUint8List());
  });
}

Future<void> _open(WidgetTester t, Widget page, {Size size = const Size(393, 852)}) async {
  t.view.physicalSize = size * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  _fix.forEach((k, v) => overrides[k] = v as Object);
  await pumpApp(t, page);
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

List<String> _posts(String path) => calls.where((c) => c.startsWith('POST $path')).toList();

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
  });

  final pages = <String, (Widget Function(), String)>{
    'home': (() => const PartnerHome(), 'ব্যাংক জমা'),
    'trips': (() => const TripsPage(), 'আউট ফর ডেলিভারি'),
    'settle': (() => const SettlePage(), 'ভ্যানের হিসাব'),
    'closing': (() => const ClosingPage(), 'ডে-ক্লোজিং'),
    'memo': (() => const MemoPage(), 'মেমো'),
    'dues': (() => const DuesPage(), 'বাকি'),
    'stock': (() => const StockPage(), 'স্টক'),
    'products': (() => const ProductsPage(), 'পণ্য ও দাম'),
    'lots': (() => const LotsPage(), 'লট'),
    'ready': (() => const ReadyPage(), 'রেডি সেল'),
    'damage': (() => const DamagePage(), 'ড্যামেজ'),
    'expenses': (() => const ExpensesPage(), 'খরচ'),
    'bank': (() => const BankPage(), 'ব্যাংক জমা'),
    'people': (() => const PeoplePage(), 'ডেলিভারি ম্যান'),
    'settings': (() => const PartnerSettingsPage(), 'সেটিংস'),
  };
  pages.forEach((name, p) {
    fakeTest('partner $name', (t) async {
      await _open(t, p.$1());
      expect(find.text(p.$2), findsWidgets);
      await shot(t, name);
      for (var i = 0; i < 3; i++) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, -600), warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 500));
      }
      await shot(t, '${name}_2');
    });
    fakeTest('partner $name on a small phone', (t) async {
      await _open(t, p.$1(), size: const Size(320, 568));
      for (var i = 0; i < 5; i++) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, -400), warnIfMissed: false);
        await t.pump(const Duration(milliseconds: 300));
      }
    });
    fakeTest('partner $name offline shows no crash', (t) async {
      _fix.forEach((k, v) => overrides[k] = const NetFail());
      t.view.physicalSize = const Size(393, 852);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await pumpApp(t, p.$1());
      await settle(t);
    });
  });

  fakeTest('dues: shop sheet → collect sends the amount', (t) async {
    await _open(t, const DuesPage());
    final shops = (_fix['GET /partner/dues']['shops'] as List).cast<Map>();
    final s = shops.firstWhere((x) => (num.tryParse('${x['due']}') ?? 0) > 0);
    overrides['POST /partner/dues/shops/${s['id']}/collect'] = {'ok': true, 'message': 'জমা হয়েছে'};
    await tapText(t, '${s['name']}');
    await shot(t, 'dues_sheet');
    await tapText(t, '💵 জমা নিন', last: true);
    await shot(t, 'dues_collect');
    await tapText(t, 'জমা নিন ·', contains: true, last: true);
    expect(_posts('/partner/dues/shops/${s['id']}/collect'), hasLength(1));
    await t.pump(const Duration(seconds: 4));
  });

  fakeTest('trips: new market', (t) async {
    await _open(t, const TripsPage());
    await tapText(t, '+ নতুন মার্কেট');
    await shot(t, 'trips_new');
  });

  fakeTest('trips: load page', (t) async {
    await _open(t, const TripsPage());
    await tapText(t, 'মালের তালিকা দেখুন');
    await shot(t, 'load');
    await t.pump(const Duration(seconds: 1));
    await see(t, '+ বাড়তি পণ্য ভ্যানে তুলুন');
  });

  fakeTest('settlement: walk the steps', (t) async {
    await _open(t, const SettlePage());
    final row = (_fix['GET /partner/settlements']['settlements'] as List).first['trip'];
    await tapText(t, '${row['dsr']}', contains: true);
    await shot(t, 'settle_1');
    for (var i = 2; i < 6; i++) {
      final f = find.textContaining('✓ ঠিক আছে');
      if (f.evaluate().isEmpty) break;
      await tapText(t, '✓ ঠিক আছে', contains: true);
      await settle(t);
      await shot(t, 'settle_$i');
    }
  });

  fakeTest('sheets open', (t) async {
    await _open(t, const StockPage());
    await tapText(t, '${(_fix['GET /partner/products']['products'] as List).first['name']}', contains: true);
    await shot(t, 'stock_sheet');
  });
  fakeTest('lot sheet', (t) async {
    await _open(t, const LotsPage());
    await tapText(t, '+ নতুন লট (মাল এসেছে)');
    await shot(t, 'lot_new');
  });
  fakeTest('price sheet', (t) async {
    await _open(t, const ProductsPage());
    await tapText(t, '${(_fix['GET /partner/products']['products'] as List).first['name']}', contains: true);
    await shot(t, 'product_sheet');
  });
  fakeTest('bank deposit sheet', (t) async {
    await _open(t, const BankPage());
    await tapText(t, '🏦 নতুন জমা');
    await shot(t, 'bank_new');
  });
  fakeTest('memo sheet', (t) async {
    await _open(t, const MemoPage());
    await tapText(t, '${(_fix['GET /partner/orders']['orders'] as List).first['retailer']}', contains: true);
    await shot(t, 'memo_sheet');
  });
  fakeTest('delivery man sheet', (t) async {
    await _open(t, const PeoplePage());
    await tapText(t, '${(_fix['GET /partner/delivery-men']['rows'] as List).first['name']}', contains: true);
    await shot(t, 'dm_sheet');
  });
}
