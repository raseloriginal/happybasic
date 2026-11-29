import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../core/push.dart';
import '../core/realtime.dart';
import '../core/session.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/printer_page.dart';
import '../ui/pwa_kit.dart';
import '../ui/update.dart';
import 'invoice_page.dart';
import 'notifications_page.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

const _icHome = '<path d="M4 11l8-6 8 6v8a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1z"/>';
const _icList = '<path d="M8 6h12M8 12h12M8 18h12"/><circle cx="4" cy="6" r="1"/><circle cx="4" cy="12" r="1"/><circle cx="4" cy="18" r="1"/>';
const _icBell = '<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20a2 2 0 0 0 4 0"/>';
const icTruck = '<path d="M3 6h11v10H3zM14 10h4l3 3v3h-7"/><circle cx="7" cy="18" r="2"/><circle cx="17" cy="18" r="2"/>';

/// Retailer app (design R1–R8): আজ · হিস্ট্রি tabs, notifications behind the bell, invoices on tap.
class RetailerHome extends StatefulWidget {
  const RetailerHome({super.key});
  @override
  State<RetailerHome> createState() => _RetailerHomeState();
}

class _RetailerHomeState extends State<RetailerHome> {
  int _tab = 0;
  int _unread = 0;
  Timer? _poll;
  StreamSubscription? _live;
  bool _first = true;

  @override
  void initState() {
    super.initState();
    kFont = 'NotoSansBengali';
    WidgetsBinding.instance.addPostFrameCallback((_) => UpdateChecker.check(context));
    _check();
    // Live connection / push show news at once; the poll keeps the badge right when neither is available.
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => _check());
    _live = Realtime.instance.events.listen((_) => _check());
  }

  @override
  void dispose() {
    _live?.cancel();
    _poll?.cancel();
    kFont = 'HindSiliguri';
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final r = await ApiClient.get('/retailer/notifications');
      final unread = int0(r['unread']);
      if (!_first && unread > _unread && !Realtime.instance.connected) {
        final first = (r['events'] as List).map(_m).firstWhere((e) => e['unread'] == true, orElse: () => {});
        Notifier.show('Happy Bangladesh', (first['title'] ?? 'নতুন খবর আছে').toString());
      }
      _first = false;
      if (mounted) setState(() => _unread = unread);
    } catch (_) {}
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsPage()));
    _check();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) setState(() => _tab = 0); // Android back: history → today, then leave
      },
      child: SkyStatusBar(
        child: Scaffold(
          backgroundColor: HC.outer,
          body: Frame(
            color: HC.outer,
            child: ColoredBox(
              color: HC.bg,
              child: IndexedStack(index: _tab, children: [
                _TodayPage(unread: _unread, onBell: _openNotifications),
                const _HistoryPage(),
              ]),
            ),
          ),
          bottomNavigationBar: Frame(
            shrink: true,
            color: HC.outer,
            child: HTabBar(
              index: _tab,
              onTap: (i) => setState(() => _tab = i),
              items: const [HNavItem('আজ', _icHome), HNavItem('হিস্ট্রি', _icList)],
            ),
          ),
        ),
      ),
    );
  }
}

/// Company initial colours (design: PRAN red, Marico blue, ACI green, others amber/slate).
({Color bg, Color fg}) companyTint(String name) {
  final n = name.toLowerCase();
  if (n.contains('pran')) return (bg: const Color(0xFFFFE9E6), fg: HC.red);
  if (n.contains('aci')) return (bg: const Color(0xFFE7F6EE), fg: const Color(0xFF12805C));
  if (n.contains('marico')) return (bg: HC.soft, fg: HC.blue);
  const l = [(bg: Color(0xFFFFF4E5), fg: Color(0xFFA35A00)), (bg: HC.soft, fg: HC.blue), (bg: HC.chip, fg: HC.ink2)];
  return l[name.codeUnits.fold<int>(0, (a, c) => a + c) % l.length];
}

String _initial(String s) {
  final t = s.trim();
  if (t.isEmpty) return '?';
  return String.fromCharCodes(t.runes.take(1)).toUpperCase();
}

/// R1 · আজ: greeting + bell, the van on the way (live card), today's delivery timeline.
class _TodayPage extends StatelessWidget {
  const _TodayPage({required this.unread, required this.onBell});
  final int unread;
  final VoidCallback onBell;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final shops = auth.profile['shops'];
    final fallbackName = shops is List && shops.isNotEmpty ? '${shops.first['name']}' : '';
    return AsyncBody(
      sky: true,
      load: () => loadCached('ret_today', () => ApiClient.get('/retailer/today')),
      builder: (context, d, reload) {
        final shop = _m(d['shop']);
        final day = _m(d['day']);
        final cards = (day['cards'] as List).map(_m).toList();
        final orders = (day['orders'] as List).map(_m).toList();
        final badge = int0(d['unread']) > 0 ? int0(d['unread']) : unread;
        final name = '${shop['name'] ?? fallbackName}';
        final live = cards.where((x) => x['stage'] == 'onway').firstOrNull;
        void openInvoice(Map<String, dynamic> card) => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => InvoicePage(
                mode: card['stage'] == 'arrived' ? InvoiceMode.delivery : InvoiceMode.order,
                date: '${d['date']}', orders: orders, selectedId: int0(card['first']))));

        return SkyBox(
          height: 230,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 42, height: 42, alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Text(_initial(name), style: hs(18, w: w8, color: HC.blue)),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('আসসালামু আলাইকুম', style: hs(12, color: HC.onSky, h: 1.25)),
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(18, w: w7, color: Colors.white, h: 1.25)),
              ])),
              _Bell(count: badge, onTap: onBell),
            ]),
            const SizedBox(height: 16),
            if (live != null) ...[
              _LiveCard(card: live, onTap: () => openInvoice(live)),
              const SizedBox(height: 14),
            ],
            if (cards.isEmpty)
              const HEmpty('আজ কোনো মাল নেই', body: 'SR অর্ডার নিলে বা ডেলিভারি হলে এখানে দেখা যাবে।')
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22),
                    boxShadow: const [BoxShadow(color: Color(0x140A1640), blurRadius: 30, offset: Offset(0, 10))]),
                child: Column(children: [
                  for (var i = 0; i < cards.length; i++)
                    _TimelineRow(card: cards[i], last: i == cards.length - 1, onTap: () => openInvoice(cards[i])),
                ]),
              ),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrinterPage())),
                  child: Text('ব্লুটুথ প্রিন্টার', style: hs(13, w: w6, color: HC.muted))),
              Text('·', style: hs(13, color: HC.faint)),
              TextButton(onPressed: () => _logout(context), child: Text('সাইন আউট', style: hs(13, w: w6, color: HC.muted))),
            ]),
          ]),
        );
      },
    );
  }

  Future<void> _logout(BuildContext context) async {
    final q = OfflineQueue.instance.ops.length;
    if (await confirm(context, 'সাইন আউট করবেন?', body: q > 0 ? 'এখনো ${bn(q)}টি কাজ সিঙ্ক হয়নি।' : null, danger: true, yes: 'সাইন আউট')) {
      if (context.mounted) await context.read<AuthState>().logout();
    }
  }
}

/// Round glass bell with a white count badge.
class _Bell extends StatelessWidget {
  const _Bell({required this.count, required this.onTap});
  final int count;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true, label: 'নোটিফিকেশন',
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 42, height: 42,
            decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x29FFFFFF), border: Border.all(color: const Color(0x3DFFFFFF))),
            child: Stack(children: [
              const Center(child: Svg(_icBell, size: 20, color: Colors.white, stroke: 1.8)),
              if (count > 0)
                Positioned(
                  top: 5, right: 5,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 16), height: 16, padding: const EdgeInsets.symmetric(horizontal: 3),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                    child: Text(count > 9 ? '৯+' : bn(count), style: hs(10, w: w8, color: HC.blue, h: 1)),
                  ),
                ),
            ]),
          ),
        ),
      );
}

/// Overlapping company initials (P M …).
class _Stack extends StatelessWidget {
  const _Stack(this.companies);
  final List<String> companies;
  @override
  Widget build(BuildContext context) {
    final list = companies.take(3).toList();
    return SizedBox(
      width: 30 + (list.length - 1) * 22.0, height: 30,
      child: Stack(children: [
        for (var i = 0; i < list.length; i++)
          Positioned(
            left: i * 22.0,
            child: Container(
              width: 30, height: 30, alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: companyTint(list[i]).bg, border: Border.all(color: Colors.white, width: 2)),
              child: Text(_initial(list[i]), style: hs(10, w: w8, color: companyTint(list[i]).fg, h: 1)),
            ),
          ),
      ]),
    );
  }
}

List<String> _companies(Map<String, dynamic> card) => card['companies'] is List
    ? (card['companies'] as List).map((e) => '$e').toList()
    : (card['rows'] as List).map((r) => '${_m(r)['company']}').toSet().toList();

/// The van that is on its way: company initials, names, DM, amount, blinking "পথে আছে" + progress.
class _LiveCard extends StatefulWidget {
  const _LiveCard({required this.card, required this.onTap});
  final Map<String, dynamic> card;
  final VoidCallback onTap;
  @override
  State<_LiveCard> createState() => _LiveCardState();
}

class _LiveCardState extends State<_LiveCard> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final companies = _companies(card);
    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22),
            boxShadow: const [BoxShadow(color: Color(0x290A1640), blurRadius: 40, offset: Offset(0, 16))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            _Stack(companies),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(companies.join(' + '), maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w7)),
              Text([if (card['time'] != null) '${card['time']}', card['dm'] != null ? 'DM ${card['dm']}' : 'ডেলিভারি ম্যান'].join(' · '),
                  style: hs(12, color: HC.muted, num: true)),
            ])),
            Text(tk(card['total']), style: hs(18, w: w7, color: HC.blue, num: true)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            FadeTransition(
              opacity: Tween(begin: 1.0, end: .25).animate(_a),
              child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: HC.blue, shape: BoxShape.circle)),
            ),
            const SizedBox(width: 10),
            Text('পথে আছে', style: hs(12, w: w7, color: HC.blue)),
            const SizedBox(width: 10),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Container(
                  height: 6, color: HC.soft, alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: .65,
                    child: Container(decoration: const BoxDecoration(gradient: LinearGradient(colors: [HC.blue, Color(0xFF5B8CFF)]))),
                  ),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// One delivery in the day timeline: time · dot/line · companies + stage · DM · amount.
class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.card, required this.last, required this.onTap});
  final Map<String, dynamic> card;
  final bool last;
  final VoidCallback onTap;
  static const _green = Color(0xFF12805C);

  @override
  Widget build(BuildContext context) {
    final stage = '${card['stage']}';
    final dot = switch (stage) { 'arrived' => _green, 'onway' => HC.blue, _ => const Color(0xFFB8C0D6) };
    final label = switch (stage) { 'arrived' => 'এসেছে', 'onway' => 'পথে', _ => 'পরে আসবে' };
    final time = '${card['time'] ?? ''}';
    return InkWell(
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 42,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(time.isEmpty ? '—' : time, textAlign: TextAlign.right, style: hs(12, color: HC.muted, num: true)),
            ),
          ),
          const SizedBox(width: 12),
          Column(children: [
            Container(
              width: 12, height: 12, margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(shape: BoxShape.circle, color: stage == 'later' ? Colors.white : dot, border: Border.all(color: dot, width: 2)),
            ),
            if (!last) Expanded(child: Container(width: 2, constraints: const BoxConstraints(minHeight: 30), color: stage == 'arrived' ? _green : HC.line)),
          ]),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_companies(card).join(' + '), maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w7)),
                  Text('$label${card['dm'] != null ? ' · DM ${card['dm']}' : ''}', style: hs(12, color: HC.muted)),
                ])),
                const SizedBox(width: 8),
                Text(tk(card['total']), style: hs(15, w: w7, num: true)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// R3 · হিস্ট্রি: month button, 7 / 30 days / this month, bought + profit with bars, one row per day.
class _HistoryPage extends StatefulWidget {
  const _HistoryPage();
  @override
  State<_HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<_HistoryPage> {
  static const _icCal = '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>';
  String _range = '7';
  String? _month; // Y-m when a month is picked

  Future<void> _openDay(BuildContext context, Map<String, dynamic> r) async {
    final res = await busy(context, () => ApiClient.get('/retailer/day', query: {'date': r['date']}));
    if (res == null || !context.mounted) return;
    final orders = (res['orders'] as List).map(_m).toList();
    final arrived = orders.any((o) => o['stage'] == 'arrived');
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => InvoicePage(
        mode: arrived ? InvoiceMode.delivery : InvoiceMode.order,
        date: '${r['date']}', orders: orders, selectedId: orders.isEmpty ? 0 : int0(orders.first['id']))));
  }

  Future<void> _pickMonth(String current) async {
    final init = DateTime.tryParse('$current-01') ?? DateTime.now();
    final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(2024), lastDate: DateTime.now(),
        helpText: 'মাস বাছুন (যেকোনো দিন)');
    if (d == null) return;
    setState(() {
      _range = 'month';
      _month = '${d.year}-${d.month.toString().padLeft(2, '0')}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final key = 'ret_history_${_range}_${_month ?? ''}';
    return AsyncBody(
      key: ValueKey(key),
      sky: true,
      load: () => loadCached(key, () => ApiClient.get('/retailer/history', query: {'range': _range, if (_month != null) 'month': _month})),
      builder: (context, d, reload) {
        final rows = (d['rows'] as List).map(_m).toList();
        final bars = rows.reversed.take(rows.length).toList();
        final shown = bars.length > 10 ? bars.sublist(bars.length - 10) : bars;
        final max = shown.fold<double>(1, (a, r) => num0(r['total']) > a ? num0(r['total']) : a);
        final profit = d['profit'];
        return SkyBox(
          height: 250,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('হিস্ট্রি', style: hs(21, w: w7, color: Colors.white))),
              GestureDetector(
                onTap: () => _pickMonth('${d['month'] ?? ''}'),
                child: Container(
                  height: 40, padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: const Color(0x29FFFFFF), border: Border.all(color: const Color(0x42FFFFFF)), borderRadius: BorderRadius.circular(12)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Svg(_icCal, size: 16, color: Colors.white, stroke: 1.8),
                    const SizedBox(width: 8),
                    Text('${d['month_label'] ?? ''}', style: hs(14, w: w7, color: Colors.white)),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                for (final (k, t) in const [('7', '৭ দিন'), ('30', '৩০ দিন'), ('month', 'এই মাস')])
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() {
                        _range = k;
                        _month = null;
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 36, alignment: Alignment.center,
                        decoration: BoxDecoration(color: _range == k && (k != 'month' || _month == null) ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                        child: Text(t, style: hs(13, w: _range == k ? w7 : w6, color: _range == k && (k != 'month' || _month == null) ? HC.ink : const Color(0xFFDCE5FF))),
                      ),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: HC.lift),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('মোট কেনা', style: hs(12, color: HC.muted)),
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(tk(d['bought']), style: hs(28, w: w7, num: true, h: 1.1))),
                  ])),
                  if (profit != null)
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text('আপনার লাভ', style: hs(12, color: HC.muted)),
                      Text(sMoney(profit), style: hs(20, w: w7, color: const Color(0xFF12805C), num: true)),
                    ]),
                ]),
                if (shown.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (var i = 0; i < shown.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(child: Column(children: [
                        SizedBox(
                          height: 56,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: FractionallySizedBox(
                              heightFactor: (num0(shown[i]['total']) / max).clamp(.06, 1.0),
                              child: Container(decoration: BoxDecoration(
                                color: i == shown.length - 1 ? HC.blue : HC.onSky, borderRadius: BorderRadius.circular(6))),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text('${shown[i]['day']}', style: hs(11, color: HC.muted, num: true)),
                      ])),
                    ],
                  ]),
                ],
              ]),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(children: [
                Expanded(child: Text('ডেলিভারি', style: hs(17, w: w7))),
                Text('${bn(rows.length)} দিন · ${bn(d['deliveries'] ?? 0)}টি ডেলিভারি', style: hs(13, color: HC.muted, num: true)),
              ]),
            ),
            const SizedBox(height: 10),
            if (rows.isEmpty)
              const HEmpty('এই সময়ে কোনো কেনা নেই', body: 'অন্য সময় দেখতে উপরের বাটন চাপুন।')
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22),
                    boxShadow: const [BoxShadow(color: Color(0x140A1640), blurRadius: 30, offset: Offset(0, 10))]),
                child: Column(children: [
                  for (var i = 0; i < rows.length; i++)
                    InkWell(
                      onTap: () => _openDay(context, rows[i]),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: HC.chip))),
                        child: _DayRow(rows[i]),
                      ),
                    ),
                ]),
              ),
          ]),
        );
      },
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow(this.r);
  final Map<String, dynamic> r;
  @override
  Widget build(BuildContext context) {
    final today = r['today'] == true;
    return Row(children: [
      Container(
        width: 46, height: 46,
        decoration: BoxDecoration(color: today ? HC.sky : HC.soft, borderRadius: BorderRadius.circular(14)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('${r['day']}', style: hs(16, w: w7, color: today ? Colors.white : HC.blue, h: 1.05)),
          Text('${r['month']}', style: hs(10, color: today ? Colors.white : HC.blue, h: 1.05)),
        ]),
      ),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${r['title'] ?? r['sub']}', style: hs(15, w: w7)),
        Text('${r['companies'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12, color: HC.muted)),
      ])),
      const SizedBox(width: 8),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(tk(r['total']), style: hs(15, w: w7, num: true)),
        if (r['profit'] != null) Text('লাভ ${sMoney(r['profit'])}', style: hs(12, w: w7, color: const Color(0xFF12805C), num: true)),
      ]),
    ]);
  }
}
