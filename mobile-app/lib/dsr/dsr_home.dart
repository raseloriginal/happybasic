import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../core/realtime.dart';
import '../core/tracker.dart';
import '../sr/sr_pages.dart' show signOut;
import '../ui/common.dart';
import '../ui/dkit.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';
import '../ui/tracker_banner.dart';
import '../ui/update.dart';
import 'attendance_page.dart';
import 'delivery_page.dart';
import 'expense_page.dart';
import 'settlement_page.dart';
import 'van_stock_page.dart';

/// Attendance (হাজিরা) is hidden from the app for now; the backend and AttendancePage stay.
const kShowAttendance = false;

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

const _icToday = '<path d="M4 11l8-6 8 6v8a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1z"/>';
const _icShops = '<path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3"/>';
const _icVan = '<path d="M10 17h4V5H2v12h3"/><path d="M20 17h2v-3.34a4 4 0 0 0-1.17-2.83L19 9h-5"/><circle cx="7.5" cy="17.5" r="2.5"/><circle cx="17.5" cy="17.5" r="2.5"/>';
const _icMe = '<circle cx="12" cy="8" r="4"/><path d="M4 20a8 8 0 0 1 16 0"/>';

void openSettlement(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SettlementPage()));

void openExpenses(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DPage(kicker: 'ট্রিপের খরচ', title: 'আজকের খরচ', child: ExpensePage())));

/// DSR app (design DM1–DM8): আজ · দোকান · ভ্যান · আমি.
class DsrHome extends StatefulWidget {
  const DsrHome({super.key});
  @override
  State<DsrHome> createState() => _DsrHomeState();
}

class _DsrHomeState extends State<DsrHome> {
  int _tab = 0;
  final _visited = <int>{0};

  @override
  void initState() {
    super.initState();
    kFont = 'NotoSansBengali';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      UpdateChecker.check(context);
      if (!Tracker.instance.running) Tracker.instance.start('dsr');
    });
  }

  @override
  void dispose() {
    kFont = 'HindSiliguri';
    super.dispose();
  }

  void _go(int i) => setState(() {
        _tab = i;
        _visited.add(i);
      });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    Widget lazy(int i, Widget Function() b) => _visited.contains(i) ? b() : const SizedBox.shrink();
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) _go(0);
      },
      child: SkyStatusBar(
        light: _tab != 1,
        child: Scaffold(
          backgroundColor: HC.outer,
          body: Frame(
            color: HC.outer,
            child: ColoredBox(
              color: HC.bg,
              child: Stack(children: [
                IndexedStack(index: _tab, children: [
                  _TodayPage(onShops: () => _go(1)),
                  lazy(1, () => DeliveryPage(active: _tab == 1, onBack: () => _go(0))),
                  lazy(2, () => const VanStockPage()),
                  lazy(3, () => const _MePage()),
                ]),
                if (_tab != 1) Positioned(top: top + 6, left: 0, right: 0, child: const Center(child: SyncChip())),
              ]),
            ),
          ),
          bottomNavigationBar: _tab == 1 ? null : Frame(
            shrink: true,
            color: HC.outer,
            child: HTabBar(index: _tab, onTap: _go, items: const [
              HNavItem('আজ', _icToday),
              HNavItem('দোকান', _icShops),
              HNavItem('ভ্যান', _icVan),
              HNavItem('আমি', _icMe),
            ]),
          ),
        ),
      ),
    );
  }
}

/// DM1 — today: who I am, progress and cash, the next shop, the rest of the route.
class _TodayPage extends StatefulWidget {
  const _TodayPage({required this.onShops});
  final VoidCallback onShops;
  @override
  State<_TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<_TodayPage> {
  final _body = GlobalKey<AsyncBodyState>();
  double? _lat, _lng;
  StreamSubscription? _sync, _live;

  @override
  void initState() {
    super.initState();
    _sync = OfflineQueue.instance.onSynced.listen((_) => _body.currentState?.reload());
    _live = Realtime.instance.events.listen((_) => _body.currentState?.reload());
    Tracker.currentOnce().then((p) {
      if (p != null && mounted) {
        setState(() {
          _lat = p.latitude;
          _lng = p.longitude;
        });
      }
    });
  }

  @override
  void dispose() {
    _sync?.cancel();
    _live?.cancel();
    super.dispose();
  }

  double _dist(Map s) {
    if (_lat == null || num0(s['lat']) == 0) return 9e12;
    const k = 0.017453292519943295;
    final lat = num0(s['lat']), lng = num0(s['lng']);
    final a = 0.5 - cos((lat - _lat!) * k) / 2 + cos(_lat! * k) * cos(lat * k) * (1 - cos((lng - _lng!) * k)) / 2;
    return 12742000 * asin(sqrt(a));
  }

  Future<Loaded> _load() async {
    final a = await loadCached('dsr_dashboard_open', () => ApiClient.get('/dsr/dashboard'));
    final b = await loadCached('dsr_delivery_open', () => ApiClient.get('/dsr/delivery'));
    return Loaded({'dash': a.data, 'del': b.data}, stale: a.stale || b.stale);
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBody(
      key: _body,
      sky: true,
      load: _load,
      builder: (context, all, reload) {
        final d = _m(all['dash']);
        final del = _m(all['del']);
        final me = _m(d['dsr']);
        final trip = d['trip'] == null ? null : _m(d['trip']);
        final sum = d['settlement'] == null ? <String, dynamic>{} : _m(d['settlement']);
        final att = d['attendance'] == null ? null : _m(d['attendance']);
        final stops = ((del['orders'] as List?) ?? const []).map(_m).toList();
        final pending = stops.where((s) => s['status'] == 'Pending').toList()..sort((a, b) => _dist(a).compareTo(_dist(b)));
        final cash = stops.fold<double>(0, (a, s) => a + stopCash(s));
        final editable = trip != null && trip['editable'] == true;
        final scanned = att != null && att['checked_in_at'] != null;

        final due = stops.where((s) => s['status'] == 'Due' || s['status'] == 'Partial').length;
        final cancelled = stops.where((s) => s['status'] == 'Cancelled').length;
        Widget tile(int n, String label, Color bg, Color fg) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(bn(n), style: hs(26, w: w8, color: fg, num: true, h: 1.1)),
                Text(label, style: hs(13, w: w6)),
              ]),
            );

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SkyBox(
            height: 290,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                me['photo'] != null
                    ? LetterAvatar('${me['name'] ?? 'D'}', size: 44, radius: 22, image: NetImage(ApiClient.asset(me['photo'])))
                    : Container(
                        width: 44, height: 44, alignment: Alignment.center,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: Text('${me['name'] ?? 'D'}'.isEmpty ? 'D' : String.fromCharCodes('${me['name']}'.runes.take(1)),
                            style: hs(17, w: w8, color: HC.blue)),
                      ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('আসসালামু আলাইকুম', style: hs(12, color: HC.onSky, h: 1.2)),
                  Text('${me['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(18, w: w7, color: Colors.white, h: 1.2)),
                ])),
              ]),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: HC.lift),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Row(children: [
                      Expanded(child: Text('আজকের সামারি', style: hs(16, w: w7))),
                      Text(dateBn(trip?['date']?.toString() ?? todayYmd()), style: hs(12, color: HC.muted, num: true)),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: tile(stops.length, 'ডেলিভারি দিতে হবে', HC.soft, HC.blue)),
                    const SizedBox(width: 10),
                    Expanded(child: tile(due, 'বাকি আদায়', const Color(0xFFFFF4E5), const Color(0xFFA35A00))),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: tile(pending.length, 'পেন্ডিং', HC.bg, HC.ink)),
                    const SizedBox(width: 10),
                    Expanded(child: tile(cancelled, 'ক্যান্সেল', const Color(0xFFFFE9E6), HC.red)),
                  ]),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 4),
          const TrackerBanner(role: 'dsr'),
          if (trip != null && trip['editable'] != true)
            const Padding(padding: EdgeInsets.only(top: 10), child: DBanner('সেটেলমেন্ট জমা দেওয়া হয়েছে — পার্টনারের যাচাইয়ের অপেক্ষায়।'))
          else if (trip != null && trip['settlement_status'] == 'returned')
            Padding(padding: const EdgeInsets.only(top: 10), child: DBanner('সেটেলমেন্ট ফেরত পাঠানো হয়েছে${'${trip['review_note'] ?? ''}'.isNotEmpty ? ': ${trip['review_note']}' : ''}। সংশোধন করে পুনরায় জমা দিন।', returned: true)),
          if (kShowAttendance && !scanned) ...[
            gap12,
            HCard(
              radius: 20, onTap: () => Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const AttendancePage(scan: true))).then((v) => v == true ? reload() : null),
              child: Row(children: [
                const NumDot('QR', bg: HC.soft, fg: HC.blue, size: 40),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('আজ এখনো হাজিরা হয়নি', style: hs(14.5, w: w7)),
                  Text('গুদামের QR স্ক্যান করুন', style: hs(12, color: HC.muted)),
                ])),
                const Svg('<path d="m9 18 6-6-6-6"/>', size: 18, color: HC.muted, stroke: 2.2),
              ]),
            ),
          ],
          gap16,
          if (pending.isNotEmpty)
            _RestRow(shops: pending, onTap: widget.onShops)
          else if (trip != null && stops.isNotEmpty)
            HCard(
              lift: true, radius: 24,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('সব দোকান শেষ', style: hs(18, w: w8)),
                Text('${bn(stops.length)}টি দোকান · নগদ ${tk(cash)} · জমা দিতে হবে ${tk(sum['net_pay'] ?? 0)}', style: hs(12.5, color: HC.muted, num: true)),
                gap12,
                HBtn(editable ? 'হিসাব মিলাও (সেটেলমেন্ট)' : 'সেটেলমেন্ট দেখুন', onTap: () => openSettlement(context)),
              ]),
            )
          else
            const HEmpty('আজ কোনো ডেলিভারি নেই', body: 'পার্টনার ট্রিপ দিলে এখানে দোকানগুলো আসবে।'),
        ]);
      },
    );
  }
}

/// "আরও Nটি দোকান বাকি · সব দেখুন" with the first shops' initials stacked.
class _RestRow extends StatelessWidget {
  const _RestRow({required this.shops, required this.onTap});
  final List<Map<String, dynamic>> shops;
  final VoidCallback onTap;
  static const _tints = [(HC.soft, HC.blue), (Color(0xFFE7F6EE), Color(0xFF12805C)), (Color(0xFFFFF4E5), Color(0xFFA35A00))];

  @override
  Widget build(BuildContext context) {
    final first = shops.take(3).toList();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: HC.line)),
        child: Row(children: [
          SizedBox(
            width: 30 + (first.length - 1) * 21.0, height: 30,
            child: Stack(children: [
              for (var i = 0; i < first.length; i++)
                Positioned(
                  left: i * 21.0,
                  child: Container(
                    width: 30, height: 30, alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: _tints[i].$1, border: Border.all(color: Colors.white, width: 2)),
                    child: Text(String.fromCharCodes('${first[i]['retailer_name']} '.runes.take(1)), style: hs(12, w: w8, color: _tints[i].$2, h: 1)),
                  ),
                ),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text('আরও ${bn(shops.length)}টি দোকান বাকি', style: hs(15, w: w6))),
          Text('সব দেখুন', style: hs(14, w: w7, color: HC.blue)),
        ]),
      ),
    );
  }
}

/// DM6 — আমি: profile, today's QR check-in, cash to hand over, attendance calendar, wage, settings.
class _MePage extends StatefulWidget {
  const _MePage();
  @override
  State<_MePage> createState() => _MePageState();
}

class _MePageState extends State<_MePage> {
  Future<Loaded> _load() async {
    final a = await loadCached('dsr_dashboard_open', () => ApiClient.get('/dsr/dashboard'));
    final b = await loadCached('dsr_attendance_today', () => ApiClient.get('/dsr/attendance'));
    return Loaded({'dash': a.data, 'att': b.data}, stale: a.stale || b.stale);
  }

  @override
  Widget build(BuildContext context) {
    return AsyncBody(
      sky: true,
      load: _load,
      builder: (context, all, reload) {
        final d = _m(all['dash']);
        final att = _m(all['att']);
        final me = _m(d['dsr']);
        final sum = d['settlement'] == null ? <String, dynamic>{} : _m(d['settlement']);
        final today = att['today'] == null ? null : _m(att['today']);
        final days = ((att['days'] as List?) ?? const []).map(_m).toList();
        final wage = att['wage'] == null ? null : _m(att['wage']);
        final came = days.where((x) => x['status'] == 'present' || x['status'] == 'half').length;
        final month = DateTime.tryParse('${att['selectedDate'] ?? todayYmd()}') ?? DateTime.now();
        const months = ['জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', 'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'];
        final late = today != null && int0(today['late_min']) > 0;
        void scan() => Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const AttendancePage(scan: true))).then((v) => v == true ? reload() : null);
        Widget wageRow(String k, String v, {Color c = HC.ink, double size = 14, bool first = false}) => Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: HC.line))),
              child: Row(children: [
                Expanded(child: Text(k, style: hs(14, color: HC.muted, num: true))),
                Text(v, style: hs(size, w: w7, color: c, num: true)),
              ]),
            );
        final name = '${me['name'] ?? ''}';
        return SkyBox(
          height: 270,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              me['photo'] != null
                  ? LetterAvatar(name, size: 54, radius: 27, image: NetImage(ApiClient.asset(me['photo'])))
                  : Container(
                      width: 54, height: 54, alignment: Alignment.center,
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: Text(String.fromCharCodes('$name '.runes.take(1)), style: hs(22, w: w8, color: HC.blue)),
                    ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(19, w: w7, color: Colors.white)),
                Text('ডেলিভারি ম্যান · ${me['partner'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12, color: HC.onSky)),
              ])),
            ]),
            if (kShowAttendance) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: HC.liftSm),
              child: Row(children: [
                Container(
                  width: 44, height: 44, alignment: Alignment.center,
                  decoration: BoxDecoration(color: today == null ? HC.soft : const Color(0xFFE7F6EE), borderRadius: BorderRadius.circular(14)),
                  child: Svg(today == null ? '<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><path d="M14 14h3v3h-3zM20 14v.01M14 20h.01M17 20h4"/>' : '<polyline points="20 6 9 17 4 12"/>',
                      size: 21, color: today == null ? HC.blue : const Color(0xFF12805C), stroke: 2),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(today == null ? 'আজ হাজিরা দিন' : 'হাজিরা হয়েছে · ${timeBn(today['checked_in_at']?.toString())}', style: hs(15, w: w7, num: true)),
                  Text(today == null ? 'গুদামের QR কোডে ক্যামেরা ধরুন' : (late ? '${bn(today['late_min'])} মিনিট দেরি' : 'সময়মতো এসেছেন'),
                      style: hs(12, color: late ? HC.red : HC.muted, num: true)),
                ])),
                if (today == null) HBtn('স্ক্যান', kind: HBtnKind.dark, expand: false, height: 40, radius: 12, fontSize: 13, onTap: scan),
              ]),
            ),
            gap12,
            ],
            GestureDetector(
              onTap: () => openSettlement(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: HC.liftSm),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('আজ হাতে নগদ · পার্টনারকে জমা দিন', style: hs(12, color: HC.muted)),
                    Text(tk(sum['net_pay'] ?? 0), style: hs(30, w: w8, num: true, h: 1.2)),
                  ])),
                  Container(
                    width: 48, height: 48, alignment: Alignment.center,
                    decoration: BoxDecoration(color: HC.soft, borderRadius: BorderRadius.circular(16)),
                    child: const Svg('<rect x="2" y="6" width="20" height="12" rx="2"/><circle cx="12" cy="12" r="2.5"/>', size: 22, color: HC.blue, stroke: 1.9),
                  ),
                ]),
              ),
            ),
            if (kShowAttendance) ...[
            gap12,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: HC.line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text('হাজিরা · ${months[month.month - 1]}', style: hs(15, w: w7))),
                  Text('${bn(came)} দিন এসেছি', style: hs(12, color: HC.muted, num: true)),
                ]),
                const SizedBox(height: 8),
                _Calendar(month: month, days: days),
              ]),
            ),
            ],
            if (wage != null) ...[
              gap12,
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: HC.line)),
                child: Column(children: [
                  wageRow('পাওনা (${bn(numTrim(wage['worked']))} দিন × ${tk(wage['daily_wage'])})', tk(wage['wage']), first: true),
                  if (num0(wage['over']) > 0) wageRow('ওভার (টাকা বেশি)', '+${tk(wage['over'])}', c: HC.blue),
                  if (num0(wage['advance']) > 0) wageRow('অ্যাডভান্স নিয়েছি', '−${tk(wage['advance'])}', c: HC.red),
                  if (num0(wage['short']) > 0) wageRow('শর্ট (টাকা কম)', '−${tk(wage['short'])}', c: HC.red),
                  if (num0(wage['paid']) > 0) wageRow('বেতন পেয়েছি', '−${tk(wage['paid'])}', c: HC.red),
                  wageRow('মাস শেষে পাবো', tk(wage['net']), c: const Color(0xFF12805C), size: 16),
                ]),
              ),
            ],
            gap12,
            HList(children: [
              _menu(context, '<path d="M4 2v20l2-1 2 1 2-1 2 1 2-1 2 1 2-1 2 1V2l-2 1-2-1-2 1-2-1-2 1-2-1-2 1Z"/><path d="M8 7h8M8 11h8"/>', 'আজকের খরচ', () => openExpenses(context)),
              if (kShowAttendance) _menu(context, '<circle cx="12" cy="12" r="9"/><path d="M12 8v4l3 2"/>', 'হাজিরার বিস্তারিত', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AttendancePage()))),
            ]),
            Center(
              child: TextButton(
                onPressed: () => signOut(context),
                child: Text('লগআউট', style: hs(13, w: w6, color: HC.ink2)),
              ),
            ),
          ]),
        );
      },
    );
  }

  Widget _menu(BuildContext context, String icon, String label, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13),
          child: Row(children: [
            Container(width: 38, height: 38, decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(12)), child: Center(child: Svg(icon, size: 18, color: HC.ink))),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: hs(14.5, w: w6))),
            const Svg('<path d="m9 18 6-6-6-6"/>', size: 18, color: HC.muted, stroke: 2.2),
          ]),
        ),
      );
}

/// Month grid (Saturday first) coloured by attendance status.
class _Calendar extends StatelessWidget {
  const _Calendar({required this.month, required this.days});
  final DateTime month;
  final List<Map<String, dynamic>> days;
  @override
  Widget build(BuildContext context) {
    final byDay = {for (final x in days) int0(x['day']): '${x['status']}'};
    final first = DateTime(month.year, month.month, 1);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final lead = (first.weekday + 1) % 7; // Sat = 0
    const heads = ['শনি', 'রবি', 'সোম', 'মঙ্গল', 'বুধ', 'বৃহঃ', 'শুক্র'];
    final cells = <Widget>[
      for (final h in heads) Center(child: Text(h, style: hs(10, color: HC.muted))),
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var day = 1; day <= count; day++)
        Builder(builder: (_) {
          final st = byDay[day] ?? 'future';
          final isToday = DateTime.now().year == month.year && DateTime.now().month == month.month && DateTime.now().day == day;
          final (bg, fg) = switch (st) {
            'present' => (HC.blue, Colors.white),
            'half' => (HC.lilac, HC.ink),
            'absent' => (HC.redSoft, HC.red),
            'holiday' => (HC.chip, HC.muted),
            'pending' => (Colors.white, HC.blue),
            _ => (HC.bg, HC.muted),
          };
          return Container(
            margin: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(color: isToday && st != 'present' ? Colors.white : bg, borderRadius: BorderRadius.circular(8),
                border: isToday ? Border.all(color: HC.blue, width: 2) : null),
            alignment: Alignment.center,
            child: Text(bn(day), style: hs(12, w: w7, color: isToday && st != 'present' ? HC.blue : fg, num: true)),
          );
        }),
    ];
    return GridView.count(
      crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), childAspectRatio: 1.5,
      children: cells,
    );
  }
}
