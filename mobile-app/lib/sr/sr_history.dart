import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';
import 'sr_pages.dart' show SrDaySummary;
import 'sr_report.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);
List<Map<String, dynamic>> _items(Map o) => ((o['items'] as List?) ?? const []).map(_m).toList();

/// Sum of the positive (ওভার) and negative (কমিশন) O/C of an order's lines.
({double over, double comm}) _ocSplit(Map o) {
  var over = 0.0, comm = 0.0;
  for (final it in _items(o)) {
    final v = num0(it['oc']);
    if (v > 0) over += v;
    if (v < 0) comm += v;
  }
  return (over: over, comm: comm);
}

/// Short delivery state of an order (history rows / memo chip).
({String text, Color bg, Color fg}) _state(Map o) {
  final st = '${o['status_key'] ?? ''}'.toLowerCase();
  final trip = '${o['trip'] ?? ''}'.isNotEmpty;
  return switch (st) {
    'cancelled' => (text: 'বাতিল', bg: HC.redSoft, fg: HC.red),
    'delivered' => (text: 'ডেলিভারি হয়েছে', bg: HC.soft, fg: HC.blue),
    'partial' => (text: 'আংশিক', bg: HC.redSoft, fg: HC.red),
    'due' => (text: 'বাকি ${tk(o['due'])}', bg: HC.redSoft, fg: HC.red),
    'dispatched' => (text: 'পথে আছে', bg: HC.soft, fg: HC.blue),
    _ => trip || st == 'assigned' ? (text: 'ভ্যানে উঠেছে', bg: HC.chip, fg: HC.ink2) : (text: 'ডেলিভারির অপেক্ষায়', bg: HC.chip, fg: HC.ink2),
  };
}

/// 4-step timeline: অর্ডার → ভ্যান → পথে → পৌঁছেছে.
class SrTimeline extends StatelessWidget {
  const SrTimeline(this.o, {super.key});
  final Map<String, dynamic> o;

  @override
  Widget build(BuildContext context) {
    final st = '${o['status_key'] ?? ''}'.toLowerCase();
    final cancelled = st == 'cancelled';
    final done = st == 'delivered';
    final partial = st == 'partial' || st == 'due';
    final hasTrip = '${o['trip'] ?? ''}'.isNotEmpty || st == 'assigned' || st == 'dispatched' || done || partial;
    final onRoad = st == 'dispatched' || done || partial || (cancelled && hasTrip);
    final s2 = done || partial || onRoad || hasTrip;
    final s3 = done || partial || (cancelled && hasTrip) || st == 'dispatched';
    final s4 = done || partial || cancelled;
    final s4Text = cancelled ? 'ফেরত' : (partial ? (st == 'partial' ? 'আংশিক' : 'বাকি') : 'পৌঁছেছে');
    final bad = cancelled || partial;
    Widget step(bool on, String text, {bool warn = false}) => Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 22, height: 22,
            decoration: BoxDecoration(shape: BoxShape.circle, color: on ? (warn ? HC.red : HC.blue) : HC.chip),
            child: Center(child: on ? Svg(warn ? '<path d="M12 7v6M12 17h.01"/>' : '<polyline points="20 6 9 17 4 12"/>', size: 12, color: Colors.white, stroke: 3) : null),
          ),
          const SizedBox(height: 4),
          Text(text, style: hs(11, w: on ? w7 : w5, color: on ? (warn ? HC.red : HC.ink) : HC.muted)),
        ]);
    Widget line(bool on) => Expanded(child: Container(height: 2, margin: const EdgeInsets.only(bottom: 18), color: on ? HC.blue : HC.line));
    return Row(children: [
      step(true, 'অর্ডার'),
      line(s2),
      step(s2, 'ভ্যান'),
      line(s3),
      step(s3, 'পথে'),
      line(s4),
      step(s4, s4Text, warn: bad),
    ]);
  }
}

/// SR5 — order history: date bar on the sky, day totals, one row per memo; a row opens the memo (SR6).
class SrHistoryPage extends StatefulWidget {
  const SrHistoryPage({super.key});
  @override
  State<SrHistoryPage> createState() => _SrHistoryPageState();
}

/// SR5 (design): "অর্ডার হিস্ট্রি" + date button, tabs সামারি (net + products) · অর্ডার হিস্ট্রি (total + memos).
class _SrHistoryPageState extends State<SrHistoryPage> {
  static const _icCal = '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>';
  String? _date;
  int _tab = 0;

  Future<void> _pick(String current, String? today) async {
    final last = DateTime.tryParse(today ?? '') ?? DateTime.now();
    final init = DateTime.tryParse(current) ?? last;
    final d = await showDatePicker(context: context, initialDate: init.isAfter(last) ? last : init, firstDate: DateTime(2024), lastDate: last);
    if (d != null) setState(() => _date = ymd(d));
  }

  @override
  Widget build(BuildContext context) {
    final summary = _tab == 0;
    return AsyncBody(
      key: ValueKey('$_tab$_date'),
      sky: true,
      load: () => summary
          ? loadCached('sr_profile_${_date ?? 'last'}', () => ApiClient.get('/sr/profile', query: {'date': _date}))
          : loadCached('sr_history_${_date ?? 'last'}', () => ApiClient.get('/sr/history', query: {'date': _date})),
      builder: (context, d, reload) {
        final date = d['date'].toString();
        return SkyBox(
          height: 250,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('অর্ডার হিস্ট্রি', style: hs(20, w: w7, color: Colors.white))),
              Semantics(
                button: true, label: 'তারিখ বাছুন',
                child: GestureDetector(
                  onTap: () => _pick(date, d['today']?.toString()),
                  child: Container(
                    height: 40, padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: const Color(0x24FFFFFF), border: Border.all(color: const Color(0x38FFFFFF)), borderRadius: BorderRadius.circular(12)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Svg(_icCal, size: 16, color: Colors.white, stroke: 1.8),
                      const SizedBox(width: 6),
                      Text(date == (d['today'] ?? todayYmd()) ? 'আজ, ${dateBn(date)}' : dateBn(date), style: hs(13, w: w6, color: Colors.white, num: true)),
                    ]),
                  ),
                ),
              ),
            ]),
            gap12,
            _Tabs(index: _tab, onTap: (i) => setState(() => _tab = i)),
            gap12,
            if (summary) ...[
              SrDaySummary(_m(d['day_summary'])),
              gap12,
              HBtn('দিনের রিপোর্ট দেখুন', kind: HBtnKind.dark, height: 52,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SrDayReportPage(date: date)))),
            ] else ..._history(context, d, date),
          ]),
        );
      },
    );
  }

  List<Widget> _history(BuildContext context, Map<String, dynamic> d, String date) {
    final orders = ((d['orders'] as List?) ?? const []).map(_m).toList();
    final active = orders.where((o) => o['status_key'] != 'cancelled').toList();
    final total = active.fold<double>(0, (a, o) => a + num0(o['sr_total']));
    final cancelled = orders.length - active.length;
    return [
      HCard(
        lift: true, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('মোট অর্ডার', style: hs(12, color: HC.muted)),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(tk(total), style: hs(28, w: w8, num: true, h: 1.1))),
          ])),
          _mini(bn(active.length), 'মেমো', HC.soft, HC.blue),
          const SizedBox(width: 6),
          _mini(bn(cancelled), 'বাতিল', HC.chip, HC.ink2),
        ]),
      ),
      gap12,
      if (orders.isEmpty)
        const HEmpty('এই দিনে কোনো অর্ডার নেই', body: 'অন্য দিন দেখতে "তারিখ" চাপুন।')
      else
        HCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(children: [
            for (var i = 0; i < orders.length; i++)
              Container(
                decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: HC.line))),
                child: _row(context, orders[i], date),
              ),
          ]),
        ),
    ];
  }

  Widget _mini(String v, String label, Color bg, Color fg) => Container(
        constraints: const BoxConstraints(minWidth: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Column(children: [
          Text(v, style: hs(17, w: w8, color: fg, num: true, h: 1.2)),
          Text(label, style: hs(10, color: HC.muted)),
        ]),
      );

  Widget _row(BuildContext context, Map<String, dynamic> o, String date) {
    final cancelled = '${o['status_key']}' == 'cancelled';
    final oc = _ocSplit(o);
    final s = _state(o);
    TextSpan money(double v, Color c) => TextSpan(text: v == 0 ? '৳০' : sMoney(v), style: v == 0 ? null : hs(12, w: w7, color: c, num: true));
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SrOrderDetailPage(order: o, date: date))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          LetterAvatar('${o['retailer']}', size: 42, radius: 14, bg: cancelled ? HC.chip : HC.soft, fg: cancelled ? HC.muted : HC.blue, fontSize: 16),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${o['retailer']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w6, color: cancelled ? HC.muted : HC.ink)),
            Text.rich(TextSpan(style: hs(12, color: HC.muted, num: true), children: [
              TextSpan(text: 'মেমো #${bn(o['code'])} · ওভার '),
              money(oc.over, HC.blue),
              const TextSpan(text: ' · কমিশন '),
              money(oc.comm, HC.red),
            ]), maxLines: 2, overflow: TextOverflow.ellipsis),
          ])),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(tk(o['sr_total']), style: hs(15, w: w7, num: true).copyWith(decoration: cancelled ? TextDecoration.lineThrough : null)),
            const SizedBox(height: 3),
            Text(s.text, style: hs(11, w: w7, color: s.fg == HC.ink2 ? HC.blue : s.fg)),
          ]),
        ]),
      ),
    );
  }
}

/// Glass segmented switch on the sky (SR5: white pill on the active tab).
class _Tabs extends StatelessWidget {
  const _Tabs({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          for (final (i, t) in const ['সামারি', 'অর্ডার হিস্ট্রি'].indexed)
            Expanded(
              child: Semantics(
                button: true, selected: i == index,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onTap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 42, alignment: Alignment.center,
                    decoration: BoxDecoration(color: i == index ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                    child: Text(t, style: hs(14, w: w7, color: i == index ? HC.ink : const Color(0xFFDCE5FF))),
                  ),
                ),
              ),
            ),
        ]),
      );
}

/// SR6 (আমার কপি: items with O/C, total, dark "আমার হিসাব") and SR6b (দোকানের কপি: cash memo without O/C).
class SrOrderDetailPage extends StatefulWidget {
  const SrOrderDetailPage({super.key, required this.order, required this.date, this.shopCopy = false});
  final Map<String, dynamic> order;
  final String date;
  final bool shopCopy;
  @override
  State<SrOrderDetailPage> createState() => _SrOrderDetailPageState();
}

class _SrOrderDetailPageState extends State<SrOrderDetailPage> {
  late bool _shop = widget.shopCopy;

  Map<String, dynamic> get o => widget.order;
  String get _date => o['date']?.toString() ?? widget.date;
  bool get _today => _date == todayYmd();

  String get _pay => num0(o['delivered_total']) > 0
      ? '${tk(o['paid'])} জমা${num0(o['due']) > 0 ? ' · ${tk(o['due'])} বাকি' : ' · পূর্ণ আদায়'}'
      : 'ডেলিভারির সময় নগদ';

  String get _delivery => '${o['trip'] ?? ''}'.isNotEmpty
      ? '${o['dsr'] ?? '—'} · ট্রিপ ${bn(o['trip'])}${o['trip_date'] != null ? ' · ${dateBn(o['trip_date'].toString())}' : ''}'
      : 'ট্রিপ এখনো হয়নি';

  double _rate(Map it) => num0(it['sr_rate_pc']) > 0 ? num0(it['sr_rate_pc']) : (int0(it['pcs']) > 0 ? num0(it['total']) / int0(it['pcs']) : 0);

  List<ReceiptLine> _receipt() => [
        ReceiptLine('${o['partner'] ?? o['company']}', style: ReceiptStyle.title, center: true),
        if (o['partner'] != null) ReceiptLine('${o['company']}', center: true, style: ReceiptStyle.small),
        ReceiptLine('ক্যাশ মেমো #${o['code']}', right: dateBn(_date)),
        ReceiptLine('দোকান: ${o['retailer']}', style: ReceiptStyle.bold),
        ReceiptLine.rule(),
        for (final it in _items(o)) ...[
          ReceiptLine('${it['name']}'),
          ReceiptLine('  ${bn(it['pcs'])} × ${num2(_rate(it))}', right: tk(it['total']), style: ReceiptStyle.small),
        ],
        ReceiptLine.rule(),
        ReceiptLine('মোট', right: tk(o['sr_total']), style: ReceiptStyle.bold),
        ReceiptLine(takaWords(o['sr_total']), style: ReceiptStyle.small),
        ReceiptLine.rule(),
        ReceiptLine('SR: ${o['sr'] ?? ''}', style: ReceiptStyle.small),
        ReceiptLine('ধন্যবাদ', center: true),
      ];

  String get _shareText => [
        '${o['partner'] ?? o['company']}',
        'ক্যাশ মেমো #${bn(o['code'])} · ${dateBn(_date)}',
        'দোকান: ${o['retailer']}',
        '----------------',
        for (final it in _items(o)) '${it['name']}: ${bn(it['pcs'])} × ${tk(_rate(it))} = ${tk(it['total'])}',
        '----------------',
        'মোট: ${tk(o['sr_total'])}',
        'কথায়: ${takaWords(o['sr_total'])}',
      ].join('\n');

  /// Copies the shop copy and opens an SMS to the shop with it (falls back to copy only).
  Future<void> _send() async {
    await Clipboard.setData(ClipboardData(text: _shareText));
    final phone = '${o['retailer_phone'] ?? ''}'.replaceAll(RegExp(r'[^0-9+]'), '');
    var opened = false;
    if (phone.isNotEmpty) {
      try {
        opened = await launchUrl(Uri(scheme: 'sms', path: phone, queryParameters: {'body': _shareText}));
      } catch (_) {}
    }
    if (mounted && !opened) toast(context, 'দোকানের কপি কপি হয়েছে — যেকোনো অ্যাপে পেস্ট করে পাঠান।');
  }

  Future<void> _print() async {
    final err = await busy(context, () => PrinterService.print(_receipt()));
    if (mounted) toast(context, err ?? 'প্রিন্ট হয়েছে।', error: err != null);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final s = _state(o);
    return PopScope(
      canPop: !_shop || widget.shopCopy,
      onPopInvokedWithResult: (did, _) {
        if (!did) setState(() => _shop = false); // back from the shop copy returns to my copy
      },
      child: SkyStatusBar(
        child: Scaffold(
          backgroundColor: HC.bg,
          body: Column(children: [
            Expanded(
              child: ListView(padding: EdgeInsets.fromLTRB(18, top + 14, 18, 16), children: [
                SkyBox(
                  height: 130,
                  child: Padding(
                    padding: EdgeInsets.zero,
                    child: SkyHead(
                      leading: SkyBack(onTap: () {
                        if (_shop && !widget.shopCopy) {
                          setState(() => _shop = false);
                        } else {
                          Navigator.maybePop(context);
                        }
                      }),
                      kicker: _shop ? 'দোকানদার এটাই পাবে · ওভার/কমিশন নেই' : 'মেমো #${bn(o['code'])} · ${_today ? 'আজ' : dateBn(_date)}',
                      title: _shop ? 'দোকানের কপি' : '${o['retailer']}',
                      trailing: _shop ? null : HChip(s.text, bg: Colors.white, fg: s.fg, size: 11),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Padding(
                    padding: EdgeInsets.zero,
                    child: _shop ? _shopCopy() : _myCopy(),
                  ),
                ),
              ]),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(18, 10, 18, 12 + MediaQuery.of(context).padding.bottom),
              color: HC.bg,
              child: _shop
                  ? Row(children: [
                      Expanded(child: HBtn('প্রিন্ট', kind: HBtnKind.white, height: 52, onTap: _print)),
                      const SizedBox(width: 10),
                      Expanded(child: HBtn('দোকানে পাঠান', kind: HBtnKind.dark, height: 52, onTap: _send)),
                    ])
                  : HBtn('দোকানদারের কপি তৈরি করুন', kind: HBtnKind.dark, height: 54,
                      icon: '<path d="M6 2h12v20l-3-2-3 2-3-2-3 2z"/><path d="M9 7h6M9 11h6M9 15h4"/>',
                      onTap: () => setState(() => _shop = true)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _myCopy() {
    final oc = _ocSplit(o);
    final items = _items(o);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HCard(
        lift: true, radius: 24, padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: HC.line),
            HItemRow(
              name: '${items[i]['name']}', sub: '${bn(items[i]['pcs'])} × ${tk(_rate(items[i]))}', amount: tk(items[i]['total']),
              tag: num0(items[i]['oc']).abs() >= 0.01 ? sMoney(items[i]['oc']) : null, tagOver: num0(items[i]['oc']) > 0, soft: true,
            ),
          ],
          const HDashed(),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text('মোট অর্ডার', style: hs(14, w: w6, color: HC.ink2))),
            Text(tk(o['sr_total']), style: hs(24, w: w8, num: true).copyWith(decoration: '${o['status_key']}' == 'cancelled' ? TextDecoration.lineThrough : null)),
          ]),
        ]),
      ),
      gap12,
      HStrip(style: StripStyle.dark, title: 'আমার হিসাব · শুধু আপনি দেখবেন', [
        HStat('ওভার', sMoney(oc.over), color: oc.over > 0.009 ? HC.lilac : Colors.white),
        HStat('কমিশন', sMoney(oc.comm), color: oc.comm < -0.009 ? HC.redOnDark : Colors.white),
        HStat('নিট', sMoney(oc.over + oc.comm), color: Colors.white),
      ]),
      gap12,
      HCard(radius: 20, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SrTimeline(o),
        const SizedBox(height: 12),
        HKv('ডেলিভারি', _delivery, bold: false),
        const SizedBox(height: 6),
        HKv('টাকা', _pay, bold: false),
        if ('${o['cancel_reason'] ?? ''}'.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: HC.redSoft, borderRadius: BorderRadius.circular(12)),
            child: Text('দোকানের কারণ: ${o['cancel_reason']}', style: hs(12.5, w: w6, color: HC.red)),
          ),
        ],
      ])),
    ]);
  }

  /// SR6b: thermal-paper cash memo (zigzag edges, table, words, signatures, barcode).
  Widget _shopCopy() {
    final partner = '${o['partner'] ?? o['company'] ?? ''}';
    final items = _items(o);
    TextStyle mono(TextStyle s) => s.copyWith(fontFamily: kMono, fontFamilyFallback: [kFont]);
    final t = mono(hs(12, color: HC.ink, num: true));
    final m = mono(hs(11, color: HC.muted, num: true));
    Widget kv(String k, String v, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: Row(children: [
            Text(k, style: m),
            const Spacer(),
            Text(v, style: bold ? hs(12.5, w: w7, num: true) : m),
          ]),
        );
    Widget row(List<String> c, TextStyle s) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(flex: 9, child: Text(c[0], maxLines: 1, overflow: TextOverflow.ellipsis, style: s)),
            Expanded(flex: 3, child: Text(c[1], textAlign: TextAlign.right, style: s)),
            Expanded(flex: 4, child: Text(c[2], textAlign: TextAlign.right, style: s)),
            Expanded(flex: 5, child: Text(c[3], textAlign: TextAlign.right, style: s)),
          ]),
        );
    return ClipPath(
      clipper: const _Zigzag(),
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 26, 16, 26),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Image.asset('assets/images/logo_black.jpg', width: 48, height: 48, fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox()),
          ),
          const SizedBox(height: 8),
          Text(partner, textAlign: TextAlign.center, style: hs(16, w: w8)),
          if ('${o['partner_address'] ?? ''}'.isNotEmpty) Text('${o['partner_address']}', textAlign: TextAlign.center, style: m),
          const SizedBox(height: 8),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(border: Border.all(color: HC.ink, width: 1.4), borderRadius: BorderRadius.circular(3)),
              child: Text('ক্যাশ মেমো · দোকানের কপি', style: hs(12, w: w7)),
            ),
          ),
          const SizedBox(height: 12),
          kv('দোকান', '${o['retailer']}', bold: true),
          kv('মেমো', '#${bn(o['code'])}'),
          kv('তারিখ', dateBn(_date)),
          kv('SR', '${o['sr'] ?? ''}'),
          const SizedBox(height: 6),
          const HDashed(),
          row(['পণ্য', 'পিস', 'দর', 'টাকা'], m),
          const HDashed(),
          const SizedBox(height: 4),
          for (final it in items) row(['${it['name']}', bn(it['pcs']), tk(_rate(it)), tk(it['total'])], t),
          const SizedBox(height: 6),
          Container(height: 1.6, color: HC.ink),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Text('মোট', style: hs(15, w: w8)),
              const Spacer(),
              Text(tk(o['sr_total']), style: hs(22, w: w8, num: true)),
            ]),
          ),
          Container(height: 1.6, color: HC.ink),
          const SizedBox(height: 6),
          Text('কথায়: ${takaWords(o['sr_total'])}', textAlign: TextAlign.center, style: hs(11.5, color: HC.ink2)),
          const SizedBox(height: 28),
          Row(children: [
            for (final (i, s) in ['দোকানদার', 'SR · ${o['sr'] ?? ''}'].indexed) ...[
              if (i > 0) const SizedBox(width: 28),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.only(top: 5),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.line2))),
                  child: Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: m),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 14),
          Center(child: CustomPaint(size: const Size(150, 34), painter: _Barcode('${o['code']}'))),
          const SizedBox(height: 6),
          Text('ধন্যবাদ · Happy Bangladesh', textAlign: TextAlign.center, style: m),
        ]),
      ),
    );
  }
}

/// Paper edge: small zigzag teeth on top and bottom.
class _Zigzag extends CustomClipper<Path> {
  const _Zigzag();
  @override
  Path getClip(Size s) {
    const w = 10.0, h = 6.0;
    final p = Path()..moveTo(0, h);
    for (var x = 0.0; x < s.width; x += w) {
      p
        ..lineTo(x + w / 2, 0)
        ..lineTo(x + w, h);
    }
    p.lineTo(s.width, s.height - h);
    for (var x = s.width; x > 0; x -= w) {
      p
        ..lineTo(x - w / 2, s.height)
        ..lineTo(x - w, s.height - h);
    }
    return p..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}

/// Decorative barcode derived from the memo code (stable per memo).
class _Barcode extends CustomPainter {
  const _Barcode(this.code);
  final String code;
  @override
  void paint(Canvas c, Size s) {
    final paint = Paint()..color = HC.ink;
    var seed = code.codeUnits.fold<int>(7, (a, u) => (a * 31 + u) & 0x7fffffff);
    var x = 0.0;
    while (x < s.width) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      final bw = 1.0 + (seed % 3);
      if ((seed >> 4).isEven) c.drawRect(Rect.fromLTWH(x, 0, bw, s.height), paint);
      x += bw + 1;
    }
  }

  @override
  bool shouldRepaint(covariant _Barcode old) => old.code != code;
}
