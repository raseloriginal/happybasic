import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart' show SvgPicture;
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../ui/hkit.dart';
import '../ui/motion.dart';
import '../ui/pwa_kit.dart';
import '../ui/update.dart';
import 'closing_page.dart';
import 'dues_page.dart';
import 'memo_page.dart';
import 'money_page.dart';
import 'people_page.dart';
import 'pkit.dart';
import 'ready_page.dart';
import 'settle_page.dart';
import 'stock_page.dart';
import 'trips_page.dart';

/// PMToday — partner home: the day's three steps on top, everything else as a list.
class PartnerHome extends StatefulWidget {
  const PartnerHome({super.key});
  @override
  State<PartnerHome> createState() => _PartnerHomeState();
}

class _PartnerHomeState extends State<PartnerHome> with PLoad {
  final _scroll = ScrollController();
  final _menu = GlobalKey();

  @override
  String get cacheKey => 'home';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/home');

  @override
  void initState() {
    super.initState();
    kFont = 'NotoSansBengali';
    partnerNavGo = _go;
    WidgetsBinding.instance.addPostFrameCallback((_) => UpdateChecker.check(context));
  }

  @override
  void dispose() {
    kFont = 'HindSiliguri';
    _scroll.dispose();
    super.dispose();
  }

  /// Floating nav of the inner pages: আজ / আরও come back here, the others replace the open page.
  void _go(BuildContext from, int tab) {
    final nav = Navigator.of(from);
    if (tab == 0 || tab == 3) {
      nav.popUntil((r) => r.isFirst);
      final m = _menu.currentContext;
      if (tab == 3 && m != null) {
        Scrollable.ensureVisible(m, duration: const Duration(milliseconds: 400), curve: kEase);
      } else if (_scroll.hasClients) {
        _scroll.jumpTo(0);
      }
      return;
    }
    nav.pushAndRemoveUntil(MaterialPageRoute(builder: (_) => tab == 1 ? const MemoPage() : const DuesPage()), (r) => r.isFirst);
  }

  Future<void> _open(Widget page) async {
    HapticFeedback.selectionClick();
    await pPush(context, page);
    reload();
  }

  String get _hello {
    final h = DateTime.now().hour;
    return h < 5 ? 'শুভ রাত্রি' : h < 12 ? 'শুভ সকাল' : h < 16 ? 'শুভ দুপুর' : h < 18 ? 'শুভ বিকাল' : h < 20 ? 'শুভ সন্ধ্যা' : 'শুভ রাত্রি';
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding, name = context.watch<AuthState>().name;
    int n(String k) => (data?[k] as num?)?.toInt() ?? 0;
    final asks = n('due_requests');
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: PC.bg,
        body: Frame(
          color: PC.bg,
          child: RefreshIndicator(
            color: PC.blue, edgeOffset: pad.top, onRefresh: reload,
            child: SingleChildScrollView(
              controller: _scroll, physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()), padding: EdgeInsets.only(bottom: 28 + pad.bottom),
              child: Stack(children: [
                _hero(pad.top, name, asks),
                Padding(
                  padding: EdgeInsets.fromLTRB(18, pad.top + 122, 18, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Rise(delay: const Duration(milliseconds: 100), dy: 22, child: _today(n)),
                    const SizedBox(height: 22),
                    SizedBox(key: _menu),
                    _group(1, 'বিক্রি', [
                      _Row('মেমো', PC.blue, '<path d="M6 3h9l4 4v14H6z"/><path d="M9 11h7M9 15h7"/>', () => _open(const MemoPage())),
                      _Row('রেডি সেল', const Color(0xFFD97706), '<path d="M13 2L4 14h7l-1 8 9-12h-7z"/>', () => _open(const ReadyPage())),
                      _Row('বাকি', PC.green, '<rect x="2" y="6" width="20" height="12" rx="2"/><circle cx="12" cy="12" r="2.5"/>', () => _open(const DuesPage()), badge: asks),
                    ]),
                    _group(2, 'মাল', [
                      _Row('স্টক', PC.blue, '<path d="M4 7l8-4 8 4v10l-8 4-8-4z"/><path d="M4 7l8 4 8-4M12 11v10"/>', () => _open(const StockPage())),
                      _Row('লট (মাল আসা)', const Color(0xFFD97706), '<path d="M2 6h11v10H2z"/><path d="M13 9h4.5L21 12.5V16h-8"/><circle cx="6.5" cy="17.5" r="2"/><circle cx="16.5" cy="17.5" r="2"/>', () => _open(const LotsPage())),
                      _Row('পণ্য ও দাম', PC.green, '<path d="M3 12V4h8l10 10-8 8z"/><circle cx="7.5" cy="8.5" r="1.5"/>', () => _open(const ProductsPage())),
                      _Row('ড্যামেজ', PC.red, '<path d="M12 3l9.5 16.5h-19z"/><path d="M12 10v4M12 17.5h.01"/>', () => _open(const DamagePage())),
                    ]),
                    _group(3, 'টাকা', [
                      _Row('ব্যাংক জমা', PC.green, '<path d="M3 10l9-6 9 6"/><path d="M5 10v8M9.5 10v8M14.5 10v8M19 10v8M3 20h18"/>', () => _open(const BankPage())),
                      _Row('লেজার', PC.blue, '<path d="M5 3h11l3 3v15H5z"/><path d="M9 9h6M9 13h6M9 17h4"/>', () => _open(const BankPage(ledger: true))),
                      _Row('খরচ', PC.red, '<rect x="3" y="6" width="18" height="13" rx="2.5"/><path d="M3 10h18M16 15h2"/>', () => _open(const ExpensesPage())),
                    ]),
                    _group(4, 'সেটিংস', [
                      _Row('লোকজন', PC.blue, '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0"/><path d="M16 4.5a3.5 3.5 0 0 1 0 7M18.5 20a6 6 0 0 0-3-5"/>', () => _open(const PeoplePage())),
                      _Row('সেটিংস', PC.ink2, '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M4.2 4.2l2.1 2.1M17.7 17.7l2.1 2.1M2 12h3M19 12h3M4.2 19.8l2.1-2.1M17.7 6.3l2.1-2.1"/>', () => _open(const PartnerSettingsPage())),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  static const _sky = [(22.0, 34.0), (16.0, 52.0), (28.0, 26.0), (14.0, 64.0), (24.0, 40.0), (30.0, 22.0), (18.0, 56.0), (26.0, 36.0), (14.0, 46.0), (30.0, 28.0), (20.0, 60.0), (24.0, 32.0)];

  Widget _hero(double top, String name, int asks) => Container(
        height: 214 + top, width: double.infinity, clipBehavior: Clip.antiAlias,
        decoration: const BoxDecoration(color: PC.blue, borderRadius: BorderRadius.vertical(bottom: Radius.circular(30))),
        child: Stack(children: [
          Positioned(right: 34, top: top + 24, child: const Bob(dy: 6, child: SizedBox(width: 54, height: 54, child: DecoratedBox(decoration: BoxDecoration(color: Color(0xFFFFD27A), shape: BoxShape.circle))))),
          Positioned(
            left: 14, right: 14, bottom: 0, height: 90,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < _sky.length; i++)
                Expanded(
                  flex: _sky[i].$1.round(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: _sky[i].$2), duration: Duration(milliseconds: 700 + i * 40), curve: Curves.easeOutBack,
                      builder: (_, h, _) => Container(height: math.max(0, h), decoration: BoxDecoration(color: i.isEven ? const Color(0xFF3A5EEA) : PC.blue2, borderRadius: const BorderRadius.vertical(top: Radius.circular(4)))),
                    ),
                  ),
                ),
            ]),
          ),
          Positioned(
            left: 22, right: 22, top: top + 12,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('$_hello, $name 👋', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(13, color: PC.dash)),
                const SizedBox(height: 4),
                Text('আজ মার্কেটে কয়টা\nভ্যান যাবে?', style: hs(23, w: w8, color: Colors.white, h: 1.3)),
              ])),
              const SizedBox(width: 12),
              Semantics(
                button: true, label: 'নোটিফিকেশন',
                child: GestureDetector(
                  onTap: () => _open(const DuesPage()),
                  child: Container(
                    width: 42, height: 42, decoration: BoxDecoration(color: PC.blue2, borderRadius: BorderRadius.circular(13)),
                    child: Stack(alignment: Alignment.center, children: [
                      const Svg('<path d="M6 9a6 6 0 0 1 12 0c0 6 2.5 7.5 2.5 7.5h-17S6 15 6 9z"/><path d="M10 20a2 2 0 0 0 4 0"/>', size: 21, color: Colors.white),
                      if (asks > 0) Positioned(top: 9, right: 10, child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFFFFD27A), shape: BoxShape.circle))),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ]),
      );

  Widget _today(int Function(String) n) {
    Widget tile(int i, String svg, Color bg, String label, int badge, Widget page) => Expanded(
          child: Semantics(
            button: true, label: label,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque, onTap: () => _open(page),
              child: Press(child: Column(children: [
                Stack(clipBehavior: Clip.none, children: [
                  Container(
                    width: 68, height: 68, alignment: Alignment.center,
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x1F0A1640), blurRadius: 12, offset: Offset(0, 8), spreadRadius: -6)]),
                    child: Bob(dy: 3, delay: i * .13, child: SvgPicture.string(svg, width: 54, height: 54)),
                  ),
                  if (badge > 0)
                    Positioned(top: -5, right: -5, child: Container(
                      constraints: const BoxConstraints(minWidth: 22), height: 22, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 5),
                      decoration: BoxDecoration(color: PC.red, borderRadius: BorderRadius.circular(11), border: Border.all(color: Colors.white, width: 2)), child: Text('$badge', style: nt(10.5, color: Colors.white, h: 1)),
                    )),
                ]),
                const SizedBox(height: 7),
                Text(label, textAlign: TextAlign.center, style: hs(12.5, w: w7, h: 1.3)),
              ])),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: const [BoxShadow(color: Color(0x2E0A1640), blurRadius: 34, offset: Offset(0, 18), spreadRadius: -16)]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('আজকের কাজ', style: hs(15, w: w8)),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          tile(0, _van, const Color(0xFFE8F7EE), 'আউট ফর\nডেলিভারি', n('trips_pending'), const TripsPage()),
          tile(1, _calc, PC.soft, 'ভ্যানের\nহিসাব', n('settlements_waiting'), const SettlePage()),
          tile(2, _moon, const Color(0xFFEEF0FA), 'ডে-\nক্লোজিং', 0, const ClosingPage()),
        ]),
      ]),
    );
  }

  Widget _group(int i, String title, List<_Row> rows) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Rise(
          index: i + 1, dy: 12,
          child: Container(
            padding: const EdgeInsets.only(top: 6, bottom: 4), clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: PC.shadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 6), child: Text(title, style: hs(13, w: w7, color: PC.faint))),
              for (var k = 0; k < rows.length; k++) _rowView(rows[k], k == rows.length - 1),
            ]),
          ),
        ),
      );

  Widget _rowView(_Row r, bool last) => Semantics(
        button: true, label: r.label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: r.onTap,
            child: SizedBox(
              height: 54,
              child: Row(children: [
                const SizedBox(width: 16),
                Container(width: 34, height: 34, alignment: Alignment.center, decoration: BoxDecoration(color: r.color, borderRadius: BorderRadius.circular(10)), child: Svg(r.icon, size: 19, color: Colors.white)),
                const SizedBox(width: 14),
                Expanded(child: Container(
                  height: 54, padding: const EdgeInsets.only(right: 16), decoration: BoxDecoration(border: last ? null : const Border(bottom: BorderSide(color: Color(0xFFECEEF3)))),
                  child: Row(children: [
                    Expanded(child: Text(r.label, style: hs(15.5, w: w5))),
                    if (r.badge > 0) PTag.bad('${r.badge}'),
                    const SizedBox(width: 8),
                    Text('›', style: hs(22, color: const Color(0xFFC2C7D0), h: 1)),
                  ]),
                )),
              ]),
            ),
          ),
        ),
      );

  static const _van = '''<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg"><ellipse cx="32" cy="54" rx="24" ry="4" fill="#D7DEEC"/><path d="M6 20h30v26H6z" fill="#2E8B57"/><path d="M6 20h30v5H6z" fill="#3FA86C"/><path d="M36 28h12l9 10v8H36z" fill="#FFB938"/><path d="M40 31h7l5 6H40z" fill="#BFE3FF"/><path d="M36 28h12l2 3H36z" fill="#FFCD6B"/><rect x="11" y="26" width="9" height="7" rx="1.5" fill="#FFD27A"/><rect x="22" y="26" width="9" height="7" rx="1.5" fill="#F7A93B"/><rect x="16" y="35" width="10" height="7" rx="1.5" fill="#FFE3A3"/><circle cx="16" cy="47" r="6" fill="#0A1640"/><circle cx="16" cy="47" r="2.4" fill="#C9D2E3"/><circle cx="47" cy="47" r="6" fill="#0A1640"/><circle cx="47" cy="47" r="2.4" fill="#C9D2E3"/></svg>''';
  static const _calc = '''<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg"><ellipse cx="32" cy="57" rx="20" ry="3.5" fill="#D7DEEC"/><rect x="15" y="6" width="34" height="48" rx="7" fill="#1A3FD6"/><rect x="15" y="6" width="34" height="44" rx="7" fill="#3A5EEA"/><rect x="20" y="11" width="24" height="10" rx="3" fill="#BFE3FF"/><rect x="34" y="14" width="7" height="4" rx="1" fill="#1A3FD6"/><g fill="#fff"><rect x="20" y="25" width="6.5" height="6" rx="2"/><rect x="28.8" y="25" width="6.5" height="6" rx="2"/><rect x="20" y="33" width="6.5" height="6" rx="2"/><rect x="28.8" y="33" width="6.5" height="6" rx="2"/><rect x="20" y="41" width="6.5" height="6" rx="2"/><rect x="28.8" y="41" width="6.5" height="6" rx="2"/></g><rect x="37.5" y="25" width="6.5" height="22" rx="2" fill="#FFB938"/><circle cx="50" cy="44" r="9" fill="#17783F"/><path d="M45.5 44l3 3 6-6" stroke="#fff" stroke-width="2.6" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>''';
  static const _moon = '''<svg viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg"><ellipse cx="32" cy="57" rx="20" ry="3.5" fill="#D7DEEC"/><circle cx="32" cy="29" r="22" fill="#24306B"/><path d="M38 12a17 17 0 1 0 12 25A14 14 0 0 1 38 12z" fill="#FFD27A"/><circle cx="20" cy="20" r="1.6" fill="#fff"/><circle cx="47" cy="17" r="1.2" fill="#fff"/><circle cx="16" cy="36" r="1.2" fill="#fff"/><path d="M44 42l1.6 3.4 3.4 1.6-3.4 1.6L44 52l-1.6-3.4L39 47l3.4-1.6z" fill="#fff"/></svg>''';
}

class _Row {
  const _Row(this.label, this.color, this.icon, this.onTap, {this.badge = 0});
  final String label, icon;
  final Color color;
  final VoidCallback onTap;
  final int badge;
}

/// Slow float up and down (the sun and the three pictures); still when the phone asks for less motion.
class Bob extends StatefulWidget {
  const Bob({super.key, required this.child, this.dy = 3, this.delay = 0});
  final Widget child;
  final double dy, delay;
  @override
  State<Bob> createState() => _BobState();
}

class _BobState extends State<Bob> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (lowMotion(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c, child: widget.child,
        builder: (_, child) => Transform.translate(offset: Offset(0, -widget.dy * (1 - math.cos(2 * math.pi * (_c.value + widget.delay))) / 2), child: child),
      );
}
