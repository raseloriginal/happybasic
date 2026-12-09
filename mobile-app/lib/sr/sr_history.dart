import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/offline.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/motion.dart';
import '../ui/pwa_kit.dart';
import 'memo_share.dart';
import 'order_editor.dart';
import 'sr_motion.dart';
import 'sr_pages.dart' show SrDaySummary, qtyText;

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

/// SR5 (design): "অর্ডার হিস্ট্রি" + date button, tabs সামারি (total, O/C, products) · অর্ডার হিস্ট্রি (total + memos).
class SrHistoryPage extends StatefulWidget {
  const SrHistoryPage({super.key});
  @override
  State<SrHistoryPage> createState() => _SrHistoryPageState();
}

class _SrHistoryPageState extends State<SrHistoryPage> {
  static const _icCal = '<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/>';
  String? _date;
  int _tab = 0;
  int? _held; // long-pressed order: shows edit / delete

  Future<void> _pick(String current, String? today) async {
    final last = DateTime.tryParse(today ?? '') ?? DateTime.now();
    final init = DateTime.tryParse(current) ?? last;
    final d = await showDatePicker(context: context, initialDate: init.isAfter(last) ? last : init, firstDate: DateTime(2024), lastDate: last);
    if (d != null) setState(() => _date = ymd(d));
  }

  @override
  Widget build(BuildContext context) => IntroOnce(
        id: 'sr5',
        loader: const ChartLoader(),
        builder: (_, _) => _body(),
      );

  Widget _body() {
    final summary = _tab == 0;
    return AsyncBody(
      key: ValueKey('$_tab$_date'),
      sky: true,
      bottom: 110,
      load: () => summary
          ? loadCached('sr_profile_${_date ?? 'last'}', () => ApiClient.get('/sr/profile', query: {'date': _date}))
          : loadCached('sr_history_${_date ?? 'last'}', () => ApiClient.get('/sr/history', query: {'date': _date})),
      builder: (context, d, reload) {
        final date = d['date'].toString();
        final isToday = date == (d['today'] ?? todayYmd());
        return SkyBox(
          height: 250,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Rise(index: 1, child: Row(children: [
              Expanded(child: Text('অর্ডার হিস্ট্রি', style: hs(20, w: w7, color: Colors.white))),
              Semantics(
                button: true, label: 'তারিখ বাছুন',
                child: GestureDetector(
                  onTap: () => _pick(date, d['today']?.toString()),
                  child: Container(
                    height: 40, padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(color: const Color(0x24FFFFFF), border: Border.all(color: const Color(0x38FFFFFF)), borderRadius: BorderRadius.circular(12)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Svg(_icCal, size: 18, color: Colors.white, stroke: 1.8),
                      const SizedBox(width: 6),
                      Text(isToday ? 'আজ' : dateBn(date), style: hs(13, w: w6, color: Colors.white, num: true)),
                    ]),
                  ),
                ),
              ),
            ])),
            gap12,
            Rise(index: 2, child: _Tabs(index: _tab, onTap: (i) => setState(() => _tab = i))),
            gap12,
            if (summary) SrDaySummary(_m(d['day_summary'])) else ..._history(context, d, date, reload),
          ]),
        );
      },
    );
  }

  List<Widget> _history(BuildContext context, Map<String, dynamic> d, String date, VoidCallback reload) {
    final orders = ((d['orders'] as List?) ?? const []).map(_m).toList();
    final active = orders.where((o) => o['status_key'] != 'cancelled').toList();
    final total = active.fold<double>(0, (a, o) => a + num0(o['sr_total']));
    final cancelled = orders.length - active.length;
    return [
      Rise(index: 3, child: HCard(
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
      )),
      if (orders.any((o) => o['editable'] == true))
        Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 0), child: Text('এডিট বা মুছতে চেপে ধরুন', style: hs(12, w: w6, color: const Color(0xFF8A93A6)))),
      gap12,
      Rise(index: 4, child: orders.isEmpty
          ? const HEmpty('এই দিনে কোনো অর্ডার নেই', body: 'অন্য দিন দেখতে তারিখ বাটনে চাপুন।')
          : HCard(
              radius: 22, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(children: [
                for (var i = 0; i < orders.length; i++)
                  Container(
                    decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: HC.line))),
                    child: _row(context, orders[i], date, i, reload),
                  ),
              ]),
            )),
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

  static const _tints = [Color(0xFF1A3FD6), Color(0xFF17783F), Color(0xFFC2410C), Color(0xFF7C3AED)];

  /// SR3 for this order: shop + products come from the cached bootstrap.
  Future<void> _edit(Map<String, dynamic> o, VoidCallback reload) async {
    setState(() => _held = null);
    final l = await busy(context, () => loadCached('sr_bootstrap', () => ApiClient.get('/sr/bootstrap')));
    if (l == null || !mounted) return;
    Map<String, dynamic>? shop;
    for (final r in (l.data['retailers'] as List?) ?? const []) {
      if ('${(r as Map)['id']}' == '${o['retailer_id']}') shop = _m(r);
    }
    shop ??= {'id': o['retailer_id'], 'name': o['retailer'] ?? 'দোকান', 'phone': o['retailer_phone'] ?? '', 'address': o['retailer_address'] ?? ''};
    await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => OrderEditorPage(shop: shop!, products: ((l.data['products'] as List?) ?? const []).map(_m).toList(), existing: o)));
    if (mounted) reload();
  }

  Future<void> _delete(Map<String, dynamic> o, VoidCallback reload) async {
    final yes = await showHSheet<bool>(context, builder: (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(child: Container(width: 64, height: 64, decoration: const BoxDecoration(color: HC.redSoft2, shape: BoxShape.circle),
              child: const Center(child: Svg('<path d="M4 7h16M10 11v6M14 11v6M6 7l1 12a2 2 0 0 0 2 2h6a2 2 0 0 0 2-2l1-12M9 7V4h6v3"/>', size: 30, color: HC.red2, stroke: 2)))),
          const SizedBox(height: 12),
          Text('মেমোটি মুছবেন?', textAlign: TextAlign.center, style: hs(20, w: w8)),
          const SizedBox(height: 4),
          Text.rich(TextSpan(style: hs(14, color: HC.muted, h: 1.5), children: [
            TextSpan(text: '${o['retailer']}', style: hs(14, w: w7, color: HC.ink)),
            TextSpan(text: ' · ${tk(o['sr_total'])}\nমুছলে আর ফেরত আনা যাবে না'),
          ]), textAlign: TextAlign.center),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: HBtn('বাতিল', kind: HBtnKind.white, height: 54, onTap: () => Navigator.pop(c, false))),
            const SizedBox(width: 10),
            Expanded(child: GestureDetector(
              onTap: () => Navigator.pop(c, true),
              child: Container(height: 54, alignment: Alignment.center, decoration: BoxDecoration(color: HC.red2, borderRadius: BorderRadius.circular(16)),
                  child: Text('হ্যাঁ, মুছুন', style: hs(15, w: w8, color: Colors.white))),
            )),
          ]),
        ]));
    if (yes != true || !mounted) return;
    final r = await busy(context, () => OfflineQueue.write('DELETE', '/sr/orders/${o['id']}', label: '${o['retailer']}-এর অর্ডার বাতিল'));
    if (r == null || !mounted) return;
    setState(() => _held = null);
    toast(context, 'মেমো মুছে ফেলা হয়েছে');
    reload();
  }

  Widget _row(BuildContext context, Map<String, dynamic> o, String date, int index, VoidCallback reload) {
    final cancelled = '${o['status_key']}' == 'cancelled';
    final held = _held == int0(o['id']);
    final canEdit = o['editable'] == true && !cancelled;
    Widget act(String icon, Color bg, Color fg, VoidCallback on) => GestureDetector(
          onTap: on,
          child: Container(width: 42, height: 42, decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Center(child: Svg(icon, size: 18, color: fg, stroke: 2))),
        );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(color: held ? const Color(0xFFF6F8FC) : Colors.transparent, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Expanded(
          child: InkWell(
            onTap: held ? () => setState(() => _held = null) : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SrOrderDetailPage(order: o, date: date))),
            onLongPress: canEdit ? () => setState(() => _held = held ? null : int0(o['id'])) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(children: [
                Container(
                  width: 44, height: 44, alignment: Alignment.center,
                  decoration: BoxDecoration(color: cancelled ? HC.chip : _tints[index % _tints.length], shape: BoxShape.circle),
                  child: Text(String.fromCharCodes('${o['retailer']} '.runes.take(1)), style: hs(17, w: w8, color: cancelled ? HC.muted : Colors.white, h: 1)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text('${o['retailer']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15.5, w: w7, color: cancelled ? HC.muted : HC.ink))),
                const SizedBox(width: 8),
                Text(tk(o['sr_total']), style: hs(16, w: w8, num: true, color: cancelled ? HC.muted : HC.ink)
                    .copyWith(decoration: cancelled ? TextDecoration.lineThrough : null)),
                if (!held) const Padding(padding: EdgeInsets.only(left: 4), child: Svg('<path d="M9 5l7 7-7 7"/>', size: 16, color: Color(0xFFB3BCCD), stroke: 2.4)),
              ]),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220), curve: Curves.easeOutBack,
          child: held
              ? Row(children: [
                  const SizedBox(width: 8),
                  act('<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13 7l4 4"/>', HC.soft, HC.sky, () => _edit(o, reload)),
                  const SizedBox(width: 8),
                  act('<path d="M4 7h16M10 11v6M14 11v6M6 7l1 12a2 2 0 0 0 2 2h6a2 2 0 0 0 2-2l1-12M9 7V4h6v3"/>', HC.redSoft2, HC.red2, () => _delete(o, reload)),
                ])
              : const SizedBox.shrink(),
        ),
      ]),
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

/// Memo lines of an order for the shop message.
List<MemoRow> memoRows(Map o) => [
      for (final it in _items(o))
        MemoRow(
          name: '${it['name']}',
          qty: qtyText(int0(it['pcs']), int0(it['qty_per_unit']), unitBn('${it['unit_type']}')),
          pcs: int0(it['pcs']),
          rate: num0(it['sr_rate_pc']) > 0 ? num0(it['sr_rate_pc']) : (int0(it['pcs']) > 0 ? num0(it['total']) / int0(it['pcs']) : 0),
          total: num0(it['total']),
        ),
    ];

/// SR6 (আমার কপি: items with O/C, total, "আমার হিসাব") and SR6b (দোকানের কপি: cash memo without O/C).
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
        ReceiptLine('ধন্যবাদ · Happy Bangladesh', center: true),
      ];

  Future<void> _send() {
    final at = DateTime.tryParse('$_date ${o['time'] ?? ''}'.trim()) ?? DateTime.tryParse(_date) ?? DateTime.now();
    final phone = '${o['retailer_phone'] ?? ''}';
    return showMemoShare(context, shop: '${o['retailer']}', phone: phone,
        message: memoMessage(code: '${o['code'] ?? ''}', at: at, shop: '${o['retailer']}', phone: phone, sr: '${o['sr'] ?? ''}', rows: memoRows(o)));
  }

  Future<void> _print() async {
    final err = await busy(context, () => PrinterService.print(_receipt()));
    if (mounted) toast(context, err ?? 'প্রিন্ট হয়েছে।', error: err != null);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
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
              child: ListView(
                key: ValueKey(_shop),
                padding: EdgeInsets.fromLTRB(18, top + 14, 18, 16),
                children: [
                  SkyBox(
                    height: _shop ? 200 : 190,
                    child: Rise(index: 1, child: SkyHead(
                      leading: SkyBack(onTap: () {
                        if (_shop && !widget.shopCopy) {
                          setState(() => _shop = false);
                        } else {
                          Navigator.maybePop(context);
                        }
                      }),
                      kicker: _shop ? 'দোকানদার এটাই পাবে · ওভার/কমিশন নেই' : 'মেমো #${bn(o['code'])} · ${_today ? 'আজ' : dateBn(_date)}',
                      title: _shop ? 'দোকানের কপি' : '${o['retailer']}',
                    )),
                  ),
                  const SizedBox(height: 12),
                  ...(_shop ? [Rise(index: 2, child: _shopCopy())] : _myCopy()),
                  const SizedBox(height: 12),
                  Rise(
                    index: _shop ? 3 : 4,
                    child: _shop
                        ? Row(children: [
                            Expanded(child: HBtn('প্রিন্ট', kind: HBtnKind.line, onTap: _print)),
                            const SizedBox(width: 10),
                            Expanded(child: HBtn('দোকানে পাঠান', kind: HBtnKind.dark, onTap: _send)),
                          ])
                        : HBtn('দোকানদারের কপি তৈরি করুন', kind: HBtnKind.sky,
                            icon: '<path d="M6 2h12v20l-2-1.5-2 1.5-2-1.5-2 1.5-2-1.5L6 22z"/><path d="M9 7h6M9 11h6M9 15h4"/>',
                            onTap: () => setState(() => _shop = true)),
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _myCopy() {
    final oc = _ocSplit(o);
    final items = _items(o);
    final cancelled = '${o['status_key']}' == 'cancelled';
    return [
      Rise(index: 2, child: HCard(
        lift: true, radius: 24, padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < items.length; i++) _item(items[i], i == 0),
          const SizedBox(height: 4),
          const HDashed(),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text(cancelled ? 'মোট অর্ডার · বাতিল' : 'মোট অর্ডার', style: hs(13, color: HC.muted))),
            Text(tk(o['sr_total']), style: hs(24, w: w8, num: true).copyWith(decoration: cancelled ? TextDecoration.lineThrough : null)),
          ]),
        ]),
      )),
      gap12,
      Rise(index: 3, child: Container(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFE3E8F2), width: 1.5),
            boxShadow: const [BoxShadow(color: Color(0x590A1640), blurRadius: 26, offset: Offset(0, 10), spreadRadius: -18)]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text('আমার হিসাব · শুধু আপনি দেখবেন', style: hs(12, color: HC.muted))),
          HStrip(style: StripStyle.plain, [
            HStat('ওভার', sMoney(oc.over), color: HC.green),
            HStat('কমিশন', sMoney(oc.comm), color: HC.red2),
            HStat('নিট', sMoney(oc.over + oc.comm), color: HC.sky),
          ]),
        ]),
      )),
    ];
  }

  Widget _item(Map<String, dynamic> it, bool first) {
    final v = num0(it['oc']);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: HC.line))),
      child: Row(children: [
        LetterAvatar('${it['name']}', size: 38, radius: 11, bg: HC.soft, fg: HC.sky, fontSize: 15),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${it['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(14, w: w6)),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
            Text('${bn(it['pcs'])} × ${tk(_rate(it))}', style: hs(12, color: HC.muted, num: true)),
            if (v.abs() >= .01)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: v > 0 ? HC.greenSoft : HC.redSoft, borderRadius: BorderRadius.circular(6)),
                child: Text(sMoney(v), style: hs(10, w: w7, color: v > 0 ? HC.green : HC.red2, num: true)),
              ),
          ]),
        ])),
        const SizedBox(width: 8),
        Text(tk(it['total']), style: hs(14, w: w7, num: true)),
      ]),
    );
  }

  /// SR6b: thermal-paper cash memo (scalloped edges, table, words, signatures, barcode).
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
    return DecoratedBox(
      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x380A1640), blurRadius: 26, offset: Offset(0, 16))]),
      child: ClipPath(
        clipper: const _Scallop(),
        child: Container(
          color: const Color(0xFFFCFCFA),
          padding: const EdgeInsets.fromLTRB(18, 24, 18, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(
              width: 34, height: 34, alignment: Alignment.center,
              decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.circular(10)),
              child: happyLogo(20),
            )),
            const SizedBox(height: 5),
            Text(partner, textAlign: TextAlign.center, style: hs(14, w: w8)),
            if ('${o['partner_address'] ?? ''}'.isNotEmpty) Text('${o['partner_address']}', textAlign: TextAlign.center, style: m),
            const SizedBox(height: 6),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(border: Border.all(color: HC.ink, width: 1.5), borderRadius: BorderRadius.circular(4)),
                child: Text('ক্যাশ মেমো · দোকানের কপি', style: hs(11.5, w: w7, ls: 1)),
              ),
            ),
            const SizedBox(height: 7),
            const HDashed(color: Color(0xFF9AA3BC)),
            const SizedBox(height: 7),
            kv('দোকান', '${o['retailer']}', bold: true),
            kv('মেমো', '#${bn(o['code'])}'),
            kv('তারিখ', dateBn(_date)),
            kv('SR', '${o['sr'] ?? ''}'),
            const SizedBox(height: 7),
            const HDashed(color: Color(0xFF9AA3BC)),
            row(['পণ্য', 'পিস', 'দর', 'টাকা'], m.copyWith(fontWeight: w7)),
            const HDashed(color: Color(0xFF9AA3BC)),
            const SizedBox(height: 4),
            for (final it in items) row(['${it['name']}', bn(it['pcs']), tk(_rate(it)), tk(it['total'])], t),
            const SizedBox(height: 4),
            const HDashed(color: Color(0xFF9AA3BC)),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: const BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: HC.ink, width: 2))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Text('মোট', style: hs(12, w: w8, ls: 1)),
                const Spacer(),
                Text(tk(o['sr_total']), style: hs(18, w: w8, num: true)),
              ]),
            ),
            const SizedBox(height: 6),
            Text('কথায়: ${takaWords(o['sr_total'])}', textAlign: TextAlign.center, style: m.copyWith(color: HC.ink2)),
            const SizedBox(height: 22),
            Row(children: [
              for (final (i, s) in ['দোকানদার', 'SR · ${o['sr'] ?? ''}'].indexed) ...[
                if (i > 0) const Spacer(flex: 16),
                Expanded(
                  flex: 42,
                  child: Container(
                    padding: const EdgeInsets.only(top: 4),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFF9AA3BC)))),
                    child: Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: m),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 12),
            Center(child: CustomPaint(size: const Size(150, 30), painter: _Barcode('${o['code']}'))),
            const SizedBox(height: 6),
            Text('ধন্যবাদ · Happy Bangladesh', textAlign: TextAlign.center, style: m.copyWith(color: HC.ink)),
          ]),
        ),
      ),
    );
  }
}

/// Paper edge: round bites (6px) every 14px on top and bottom.
class _Scallop extends CustomClipper<Path> {
  const _Scallop();
  @override
  Path getClip(Size s) {
    final p = Path()..addRect(Offset.zero & s);
    final bites = Path();
    for (var x = 7.0; x < s.width + 7; x += 14) {
      bites.addOval(Rect.fromCircle(center: Offset(x, 0), radius: 6));
      bites.addOval(Rect.fromCircle(center: Offset(x, s.height), radius: 6));
    }
    return Path.combine(PathOperation.difference, p, bites);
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
