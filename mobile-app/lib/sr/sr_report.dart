import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

/// SR day report (paper style): order → delivery, per shop, cancel reasons, delivered products.
class SrDayReportPage extends StatefulWidget {
  const SrDayReportPage({super.key, this.date});
  final String? date;
  @override
  State<SrDayReportPage> createState() => _SrDayReportPageState();
}

class _Shop {
  _Shop(this.name);
  final String name;
  double order = 0, delivered = 0, cancelled = 0, oc = 0;
}

class _Report {
  _Report(List<Map<String, dynamic>> orders) {
    for (final o in orders) {
      final st = '${o['status_key']}';
      final total = num0(o['sr_total']);
      final del = num0(o['delivered_total']);
      final s = shops.putIfAbsent('${o['retailer_id'] ?? o['retailer']}', () => _Shop('${o['retailer']}'));
      ordered += total;
      s.order += total;
      if (st == 'cancelled') {
        cancelled += total;
        s.cancelled += total;
        _reason(o['cancel_reason'], total);
        continue;
      }
      if (del > 0) {
        delivered += del;
        s.delivered += del;
        if (total - del > 0.009) {
          less += total - del;
          _reason(o['cancel_reason'], total - del);
        }
      }
      for (final it in (o['items'] as List? ?? const []).map(_m)) {
        final oc = num0(it['oc']);
        s.oc += oc;
        if (oc > 0) over += oc;
        if (oc < 0) comm += oc;
        final dp = int0(it['delivered_pcs']);
        if (dp > 0) products[it['name'].toString()] = (products[it['name'].toString()] ?? 0) + dp * num0(it['sr_rate_pc']);
      }
    }
  }

  void _reason(Object? r, double v) {
    final k = '${r ?? ''}'.trim().isEmpty ? 'কারণ লেখা নেই' : '$r'.trim();
    reasons[k] = (reasons[k] ?? 0) + v;
  }

  final shops = <String, _Shop>{};
  final reasons = <String, double>{};
  final products = <String, double>{};
  double ordered = 0, cancelled = 0, less = 0, delivered = 0, over = 0, comm = 0;

  /// Top 4 delivered products, rest folded into "অন্যান্য".
  List<MapEntry<String, double>> get topProducts {
    final l = products.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    if (l.length <= 5) return l;
    return [...l.take(4), MapEntry('অন্যান্য', l.skip(4).fold(0.0, (a, e) => a + e.value))];
  }
}

class _SrDayReportPageState extends State<SrDayReportPage> {
  late String? _date = widget.date;

  Future<Loaded> _load() => loadCached('sr_report_${_date ?? 'last'}', () async {
        final h = _m(await ApiClient.get('/sr/history', query: {'date': _date}));
        final p = _m(await ApiClient.get('/sr/profile'));
        return {...h, 'profile': p['profile']};
      });

  void _shift(String date, int days, String today) {
    final d = DateTime.parse(date).add(Duration(days: days));
    if (ymd(d).compareTo(today) > 0) return;
    setState(() => _date = ymd(d));
  }

  String _text(Map<String, dynamic> p, String date, _Report r) => [
        '${p['partner'] ?? p['company'] ?? ''}',
        'SR দিনের রিপোর্ট · ${dateBn(date)}',
        '${p['name'] ?? ''} (${p['code'] ?? ''})',
        '----------------',
        'মোট অর্ডার: ${tk(r.ordered)}',
        'বাতিল: ${tk(r.cancelled)}',
        'কম নিয়েছে: ${tk(r.less)}',
        'ডেলিভারি হয়েছে: ${tk(r.delivered)}',
        '----------------',
        for (final s in r.shops.values) '${s.name}: অর্ডার ${tk(s.order)} · ডেলি. ${tk(s.delivered)}${s.cancelled > 0 ? ' · বাতিল ${tk(s.cancelled)}' : ''}',
        '----------------',
        'ওভার ${sMoney(r.over)} · কমিশন ${sMoney(r.comm)} · পাওনা ${sMoney(r.over + r.comm)}',
      ].join('\n');

  List<ReceiptLine> _receipt(Map<String, dynamic> p, String date, _Report r) => [
        ReceiptLine('${p['partner'] ?? p['company'] ?? ''}', style: ReceiptStyle.title, center: true),
        ReceiptLine('SR DAY REPORT · ${dateBn(date)}', center: true, style: ReceiptStyle.small),
        ReceiptLine('${p['name'] ?? ''} (${p['code'] ?? ''})', center: true, style: ReceiptStyle.small),
        ReceiptLine.rule(),
        ReceiptLine('মোট অর্ডার', right: tk(r.ordered)),
        ReceiptLine('(-) বাতিল', right: tk(r.cancelled)),
        ReceiptLine('(-) কম নিয়েছে', right: tk(r.less)),
        ReceiptLine('ডেলিভারি হয়েছে', right: tk(r.delivered), style: ReceiptStyle.bold),
        ReceiptLine.rule(),
        for (final s in r.shops.values) ReceiptLine(s.name, right: tk(s.delivered)),
        ReceiptLine.rule(),
        ReceiptLine('ওভার', right: sMoney(r.over)),
        ReceiptLine('কমিশন', right: sMoney(r.comm)),
        ReceiptLine('আমার পাওনা', right: sMoney(r.over + r.comm), style: ReceiptStyle.bold),
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HC.bg,
      body: AsyncBody(
        key: ValueKey(_date),
        sky: true,
        load: _load,
        builder: (context, d, reload) {
          final p = _m(d['profile']);
          final date = '${d['date']}';
          final today = '${d['today'] ?? todayYmd()}';
          final r = _Report(((d['orders'] as List?) ?? const []).map(_m).toList());
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              IconButton(onPressed: () => Navigator.maybePop(context), icon: const Svg('<path d="M15 18l-6-6 6-6"/>', size: 24, color: HC.ink, stroke: 2.4)),
              Expanded(child: Text('দিনের রিপোর্ট', style: hs(18, w: w8))),
              HBtn('শেয়ার', kind: HBtnKind.white, height: 40, expand: false, onTap: () async {
                await Clipboard.setData(ClipboardData(text: _text(p, date, r)));
                if (context.mounted) toast(context, 'রিপোর্ট কপি হয়েছে — যেকোনো অ্যাপে পেস্ট করে পাঠান।');
              }),
              const SizedBox(width: 8),
              HBtn('প্রিন্ট', kind: HBtnKind.sky, height: 40, expand: false, onTap: () async {
                final err = await busy(context, () => PrinterService.print(_receipt(p, date, r)));
                if (context.mounted) toast(context, err ?? 'প্রিন্ট হয়েছে।', error: err != null);
              }),
            ]),
            const SizedBox(height: 10),
            HCard(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(children: [
                _nav('<path d="M15 18l-6-6 6-6"/>', () => _shift(date, -1, today)),
                Expanded(child: Column(children: [
                  Text(dateBn(date), style: hs(15, w: w8, num: true)),
                  Text(date == today ? 'আজ' : '${r.shops.length}টি দোকান', style: hs(11, color: HC.muted, num: true)),
                ])),
                _nav('<path d="M9 18l6-6-6-6"/>', date == today ? null : () => _shift(date, 1, today)),
              ]),
            ),
            const SizedBox(height: 12),
            _paper(p, date, r),
          ]);
        },
      ),
    );
  }

  Widget _nav(String ic, VoidCallback? onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40, height: 40,
          decoration: BoxDecoration(border: Border.all(color: HC.line2), borderRadius: BorderRadius.circular(10)),
          child: Center(child: Svg(ic, size: 18, color: onTap == null ? HC.line2 : HC.ink, stroke: 2.4)),
        ),
      );

  Widget _paper(Map<String, dynamic> p, String date, _Report r) {
    final b = hs(12, w: w7, num: true);
    final n = hs(12, num: true);
    final mu = hs(11, color: HC.muted, num: true);
    Widget cell(String t, {TextStyle? s, int flex = 3, bool left = false}) =>
        Expanded(flex: flex, child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: left ? TextAlign.left : TextAlign.right, style: s ?? n));
    Widget box(List<Widget> rows) => Container(
          decoration: BoxDecoration(border: Border.all(color: HC.line2)),
          child: Column(children: [
            for (var i = 0; i < rows.length; i++)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: HC.line))),
                child: rows[i],
              ),
          ]),
        );
    Widget kv(String k, String v, {bool bold = false, Color? c}) =>
        Row(children: [Expanded(child: Text(k, style: bold ? b : n)), Text(v, style: (bold ? b : n).copyWith(color: c))]);
    Widget h(String t) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 6), child: Text(t, style: hs(13, w: w8)));
    String z(double v) => v.abs() < 0.01 ? '—' : tk(v);
    Color? ocC(double v) => v > 0.009 ? HC.green : (v < -0.009 ? HC.red2 : null);
    String oc(double v) => v.abs() < 0.01 ? '—' : sMoney(v);
    final shops = r.shops.values.toList();
    final sub = (o: shops.fold(0.0, (a, s) => a + s.order), d: shops.fold(0.0, (a, s) => a + s.delivered), c: shops.fold(0.0, (a, s) => a + s.cancelled), oc: shops.fold(0.0, (a, s) => a + s.oc));
    final prods = r.topProducts;
    final code = '${p['code'] ?? ''}';

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${p['partner'] ?? p['company'] ?? ''}', textAlign: TextAlign.center, style: hs(16, w: w8)),
        Text('SR DAY REPORT', textAlign: TextAlign.center, style: hs(13, w: w8, h: 1.6)),
        Text('নং: SR-$code-${date.replaceAll('-', '').substring(4)} · ${dateBn(date)}', textAlign: TextAlign.center, style: mu),
        Text('${p['name'] ?? ''} ($code) · ${p['company'] ?? ''}', textAlign: TextAlign.center, style: mu),
        const SizedBox(height: 10),
        Container(height: 1.4, color: HC.ink),
        h('অর্ডার → ডেলিভারি'),
        box([
          kv('মোট অর্ডার', tk(r.ordered)),
          kv('(-) বাতিল', tk(r.cancelled)),
          kv('(-) কম নিয়েছে', tk(r.less)),
          kv('= ডেলিভারি হয়েছে', tk(r.delivered), bold: true),
        ]),
        h('1. দোকান অনুযায়ী · অর্ডার / ডেলিভারি / বাতিল'),
        if (shops.isEmpty)
          Text('এই দিনে কোনো অর্ডার নেই', style: mu)
        else
          box([
            Row(children: [cell('দোকান', s: mu, flex: 5, left: true), cell('অর্ডার', s: mu), cell('ডেলি.', s: mu), cell('বাতিল', s: mu), cell('ও/ক', s: mu)]),
            for (final s in shops)
              Row(children: [
                cell(s.name, s: b, flex: 5, left: true),
                cell(tk(s.order)),
                cell(z(s.delivered)),
                cell(z(s.cancelled), s: s.cancelled > 0 ? n.copyWith(color: HC.red) : n),
                cell(oc(s.oc), s: n.copyWith(color: ocC(s.oc))),
              ]),
            Row(children: [
              cell('সাবটোটাল', s: b, flex: 5, left: true),
              cell(tk(sub.o), s: b),
              cell(tk(sub.d), s: b),
              cell(z(sub.c), s: b.copyWith(color: sub.c > 0 ? HC.red : null)),
              cell(oc(sub.oc), s: b.copyWith(color: ocC(sub.oc))),
            ]),
          ]),
        const SizedBox(height: 8),
        box([
          kv('মোট ওভার', oc(r.over), c: HC.blue),
          kv('মোট কমিশন', oc(r.comm), c: HC.red),
          kv('আমার পাওনা', oc(r.over + r.comm), bold: true),
        ]),
        h('2. বাতিল / কম নেওয়ার কারণ'),
        if (r.reasons.isEmpty) Text('কিছু নেই', style: mu),
        for (final e in r.reasons.entries) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: kv(e.key, tk(e.value))),
        h('3. পণ্য অনুযায়ী (ডেলিভারি)'),
        if (prods.isEmpty) Text('এখনো ডেলিভারি হয়নি', style: mu),
        for (final e in prods) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: kv(e.key, tk(e.value))),
        const SizedBox(height: 40),
        Row(children: [
          for (final (i, t) in const ['SR স্বাক্ষর', 'পার্টনার / ম্যানেজার'].indexed) ...[
            if (i > 0) const SizedBox(width: 30),
            Expanded(
              child: Container(
                padding: const EdgeInsets.only(top: 5),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.ink2))),
                child: Text(t, textAlign: TextAlign.center, style: mu),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}
