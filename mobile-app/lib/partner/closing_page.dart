import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../ui/common.dart' show confirm;
import '../ui/hkit.dart';
import 'pkit.dart';
import 'settle_page.dart';

/// PMClose — ডে-ক্লোজিং: money top to bottom, each DM, today's profit, then close the day.
class ClosingPage extends StatefulWidget {
  const ClosingPage({super.key});
  @override
  State<ClosingPage> createState() => _ClosingPageState();
}

class _ClosingPageState extends State<ClosingPage> with PLoad {
  String _date = todayYmd();
  String? _fix, _fixOver; // answers for the DMs who were short / over
  @override
  String get cacheKey => 'closing_$_date';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/day-closing', query: {'date': _date});

  Map<String, dynamic> get _c => pm(data?['closing']);
  double get _short => num0(pm(_c['cash'])['short']).abs();
  double get _over => num0(pm(_c['cash'])['over']);

  /// (icon, label, sub, signed amount) — adds up from goods out to the cash that should be in hand.
  List<(String, String, String, double)> get _lines {
    final m = pm(_c['cash']), n = pm(_c['counts']), w = pm(_c['warehouse']);
    final cats = (m['expense_categories'] as List? ?? []).join(', ');
    final srs = pl(_c['sr_oc']).length;
    return [
      ('↩', 'ফেরত মাল', '${bn(m['return_pcs'])} পিস গুদামে', -num0(m['goods_return'])),
      if (num0(m['missing']) > .004) ('❓', 'হারানো মাল', '${bn(m['missing_pcs'])} পিস ফেরত আসেনি', -num0(m['missing'])),
      if (num0(m['stock_rate_adj']).abs() > .004) ('⚖', 'দাম / গোনার সমন্বয়', 'মেমোর দাম বনাম লোডের দাম', num0(m['stock_rate_adj'])),
      ('💔', 'ড্যামেজ', 'দোকান থেকে কাটা', -num0(m['damage'])),
      if (num0(m['credit_used']) > .004) ('🔖', 'দোকানের আগের জমা কাটা', 'বাড়তি ড্যামেজ / অগ্রিম', -num0(m['credit_used'])),
      if (num0(m['shop_advance']) > .004) ('🔖', 'দোকানের অগ্রিম', 'পরের বিলে কাটবে', num0(m['shop_advance'])),
      ('📒', 'দোকানে নতুন বাকি', '${bn(n['due_shops'])}টি দোকান', -num0(m['new_due'])),
      ('⛽', 'খরচ', cats.isEmpty ? 'ভ্যানের খরচ' : cats, -num0(m['expenses'])),
      ('🔻', 'SR কমিশন', '${bn(srs)} জন SR', -num0(m['sr_commission'])),
      ('🔺', 'SR ওভার', '${bn(srs)} জন SR', num0(m['sr_over'])),
      ('💰', 'আগের বাকি আদায়', '${bn(n['prior_due_shops'])}টি দোকান', num0(m['prior_due'])),
      if (num0(w['paid']) > 0) ('⚡', 'রেডি সেল (গুদাম)', '${bn(w['count'])}টি বিক্রির ক্যাশ', num0(w['paid'])),
    ];
  }

  Future<void> _close() async {
    final yes = await pSheet<bool>(context, (s, _) => PCol([
          const Text('🌙', textAlign: TextAlign.center, style: TextStyle(fontSize: 46)),
          Text(_date == todayYmd() ? 'আজকের দিন বন্ধ করবেন?' : '${dShort(_date)} বন্ধ করবেন?', textAlign: TextAlign.center, style: hs(20, w: w8)),
          Text('বন্ধ করলে এই দিনের হিসাব আর বদলানো যাবে না', textAlign: TextAlign.center, style: hs(14, color: PC.mut)),
          Row(children: [
            Expanded(child: PBig.soft('না', onTap: () => Navigator.pop(s, false))),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: PBig('হ্যাঁ, বন্ধ করুন', height: 56, onTap: () => Navigator.pop(s, true))),
          ]),
        ]));
    if (yes == true && mounted) await act(() => pSend('POST', '/day-closing/close', {'date': _date, 'fix': _short > .004 ? _fix : 'none', 'fix_over': _over > .004 ? _fixOver : ''}), ok: 'দিন বন্ধ হয়েছে · আল্লাহ হাফেজ');
  }

  Future<void> _reopen() async {
    if (!await confirm(context, 'দিন আবার খুলবেন?', body: 'গরমিলের জন্য DM-এর নামে লেখা টাকা মুছে যাবে।', yes: 'খুলুন')) return;
    await act(() => pSend('POST', '/day-closing/reopen', {'date': _date}));
  }

  Future<void> _invoice() {
    final m = pm(_c['cash']), p = pm(_c['partner']), net = num0(pm(_c['pnl'])['net_profit']), trips = pl(_c['trips']);
    String gap(Map t) => t['cash_diff'] == null ? 'রাস্তায়' : num0(t['cash_diff']).abs() < .005 ? 'মিলেছে' : '${tkp(num0(t['cash_diff']).abs())} ${num0(t['cash_diff']) < 0 ? 'কম' : 'বেশি'}';
    return pSheet(context, (s, _) => PCol([
          Container(
            padding: const EdgeInsets.all(14), decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: PC.line2, width: 1.5)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${p['name']}', style: hs(14, w: w8)), Text('${p['address']}', style: hs(12, color: PC.faint))])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('DAY CLOSING', style: nt(12, color: PC.blue)), Text('${_c['code']} · ${dShort(_date)}', style: hs(12, color: PC.faint))]),
              ]),
              const SizedBox(height: 10),
              Text('1. টাকার হিসাব', style: hs(13, w: w8)),
              PKv('মাল বের', tkp(m['goods_out']), size: 12.5, vpad: 3, dashed: true),
              for (final l in _lines) PKv(l.$2, tks(l.$4), size: 12.5, vpad: 3, dashed: true),
              PKv('হাতে থাকার কথা', tkp(m['expected']), bold: true),
              PKv('হাতে আছে', tkp(m['received']), bold: true),
              const SizedBox(height: 6),
              Text('2. DM অনুযায়ী', style: hs(13, w: w8)),
              for (final t in trips) PKv('${t['dsr']}', '${t['received_cash'] == null ? '—' : tkp(t['received_cash'])} · ${gap(t)}', size: 12.5, vpad: 3),
              const SizedBox(height: 6),
              PKv('3. নিট লাভ', tkp(net), bold: true, color: net >= 0 ? PC.green : PC.red),
              const SizedBox(height: 26),
              Row(children: [
                for (final x in ['হিসাবরক্ষক', 'ম্যানেজার', 'পার্টনার স্বাক্ষর'])
                  Expanded(child: Container(margin: const EdgeInsets.symmetric(horizontal: 4), padding: const EdgeInsets.only(top: 4), decoration: const BoxDecoration(border: Border(top: BorderSide(color: PC.chev))), child: Text(x, textAlign: TextAlign.center, style: hs(11, color: PC.faint)))),
              ]),
            ]),
          ),
          PBig('🖨 প্রিন্ট', height: 54, onTap: () => pPrint(s, [
                ReceiptLine('${p['name']}', style: ReceiptStyle.title, center: true),
                ReceiptLine('ডে-ক্লোজিং · ${dateBn(_date)}', center: true),
                ReceiptLine.rule(),
                ReceiptLine('মাল বের', right: tkp(m['goods_out'])),
                for (final l in _lines) ReceiptLine(l.$2, right: tks(l.$4)),
                ReceiptLine.rule(),
                ReceiptLine('হাতে থাকার কথা', right: tkp(m['expected']), style: ReceiptStyle.bold),
                ReceiptLine('হাতে আছে', right: tkp(m['received']), style: ReceiptStyle.bold),
                ReceiptLine.rule(),
                for (final t in trips) ReceiptLine('${t['dsr']} · ${gap(t)}', right: t['received_cash'] == null ? '—' : tkp(t['received_cash'])),
                ReceiptLine.rule(),
                ReceiptLine('নিট লাভ', right: tkp(net), style: ReceiptStyle.bold),
              ])),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    final open = pl(data?['open_trips']), locked = data?['lock'] != null;
    final trips = pl(_c['trips']), m = pm(_c['cash']), even = _short < .005 && _over < .005;
    final ready = open.isEmpty && trips.isNotEmpty && (_short < .005 || (_fix != null && _fix != 'later')) && (_over < .005 || (_fixOver != null && _fixOver != 'later'));
    final today = _date == todayYmd();
    return PPage(
      title: 'ডে-ক্লোজিং', sub: 'ধাপ 3 · সব মিলিয়ে দিন বন্ধ',
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      foot: locked
          ? Row(children: [
              Expanded(flex: 2, child: Container(height: 58, alignment: Alignment.center, decoration: BoxDecoration(color: PC.green, borderRadius: BorderRadius.circular(18)), child: Text(today ? '✓ আজকের দিন বন্ধ' : '✓ দিন বন্ধ', style: hs(16, w: w8, color: Colors.white)))),
              const SizedBox(width: 10),
              Expanded(child: PBig.line('আবার খুলুন', height: 58, size: 14, onTap: _reopen)),
            ])
          : PBig(trips.isEmpty && open.isEmpty ? 'এই দিনে কোনো ভ্যান নেই' : open.isNotEmpty ? 'আগে সব ভ্যানের হিসাব নিন' : ready ? '🌙 দিন বন্ধ করুন' : 'আগে গরমিলের উপায় বাছুন', onTap: ready ? _close : null),
      children: () => [
        PDateBar(date: _date, onChange: (d) {
          _date = d;
          _fix = _fixOver = null;
          reload(clear: true);
        }),
        for (final t in open)
          PCard(
            color: PC.amberSoft, flat: true,
            child: Row(children: [
              const Text('🚚', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Expanded(child: Text.rich(TextSpan(children: [
                TextSpan(text: '${t['dsr']}', style: hs(13.5, w: w7, color: const Color(0xFF8A4B00))),
                TextSpan(text: t['status'] == 'in_review' ? ' হিসাব জমা দিয়েছে · মিলিয়ে নিন' : t['status'] == 'pending' ? ' এখনো রওনা হয়নি' : ' এখনো ফেরেনি · ফিরলে হিসাব নিন', style: hs(13.5, color: const Color(0xFF8A4B00))),
              ]))),
              GestureDetector(
                onTap: () async {
                  await pPush(context, const SettlePage());
                  reload();
                },
                child: const PTag('দেখুন ›', bg: Colors.white, fg: PC.amber, size: 12),
              ),
            ]),
          ),
        const PLabel('1 · টাকা মিলান · উপর থেকে নিচে'),
        PRows(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), [
          _line('📦', PC.soft, 'গুদাম থেকে মাল বের', 'বিক্রির দামে · ${bn(trips.length)}টি ভ্যান', tkp(m['goods_out']), PC.ink),
          for (final l in _lines) _line(l.$1, l.$4 < 0 ? PC.redSoft : PC.greenSoft, '${l.$4 < 0 ? '−' : '+'} ${l.$2}', l.$3, tks(l.$4), l.$4 < 0 ? PC.red : PC.green),
          Container(decoration: const BoxDecoration(border: Border(top: BorderSide(color: PC.ink, width: 2))), child: _line('=', PC.ink, 'হাতে থাকার কথা', '', tkp(m['expected']), PC.ink, big: true)),
          _line('💵', PC.greenSoft, 'হাতে আছে (গোনা)', num0(m['unsubmitted']) > 0 ? '${tkp(m['unsubmitted'])} এখনো জমা হয়নি' : '', tkp(m['received']), PC.green, big: true),
        ]),
        if (trips.isNotEmpty) ...[
          const PLabel('2 · কোন DM কত জমা দিল'),
          PRows(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), [for (final t in trips) _dm(t)]),
        ],
        PLabel(today ? '3 · আজকের লাভ' : '3 · এই দিনের লাভ'),
        _profit(),
        PBig.line('🖨 দিনের ইনভয়েস দেখুন', height: 52, onTap: _invoice),
        if (!locked && !even && open.isEmpty) ...[if (_short > .004) _gapBox(true), if (_over > .004) _gapBox(false)],
      ],
    );
  }

  Widget _line(String icon, Color bg, String t, String s, String v, Color c, {bool big = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(children: [
          Container(width: 30, height: 30, alignment: Alignment.center, decoration: BoxDecoration(color: bg, shape: BoxShape.circle), child: Text(icon, style: TextStyle(fontSize: 14, height: 1.1, color: bg == PC.ink ? Colors.white : PC.ink))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: hs(big ? 15 : 14.5, w: w7)),
            if (s.isNotEmpty) Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(11.5, color: PC.mut)),
          ])),
          const SizedBox(width: 8),
          Text(v, style: nt(big ? 18 : 15, color: c, w: w8)),
        ]),
      );

  Widget _dm(Map<String, dynamic> t) {
    final d = t['cash_diff'], gap = num0(d), out = num0(t['load_base']);
    final cut = out + num0(t['prior_due']) - num0(t['expected_cash']);
    Widget cell(String l, String v, Color c) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(11, color: PC.faint)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: nt(13, color: c))),
        ]));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          PAvatar(ini(t['dsr']), size: 36),
          const SizedBox(width: 10),
          Expanded(child: Text('${t['dsr']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(14.5, w: w7))),
          d == null ? const PTag.warn('রাস্তায়') : gap.abs() < .005 ? const PTag.ok('✓ মিলেছে') : gap < 0 ? PTag.bad('${tkp(-gap)} কম') : PTag('${tkp(gap)} বেশি'),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          cell('মাল বের', tkp(out), PC.ink),
          cell('বাদ', tkp(-cut), PC.red),
          cell('বাকি আদায়', tks(t['prior_due']), PC.green),
          cell('জমা দিল', t['received_cash'] == null ? '—' : tkp(t['received_cash']), PC.ink),
        ]),
        if (t['dsr_note'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('“${t['dsr_note']}”', style: hs(12, color: PC.mut))),
      ]),
    );
  }

  Widget _profit() {
    final p = pm(_c['pnl']), net = num0(p['net_profit']);
    return PCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PKv('ডেলিভারি হওয়া মালের বিক্রি', tkp(p['delivered_base'])),
      PKv('কেনা দাম (লট থেকে)', tkp(-num0(p['fifo_cost'])), color: PC.red),
      PKv('খরচ', tkp(-num0(p['expenses'])), color: PC.red),
      if (num0(p['damage_net']) > 0) PKv('ড্যামেজের লোকসান', tkp(-num0(p['damage_net'])), color: PC.red),
      if (num0(p['missing_net']).abs() > .004) PKv(num0(p['missing_net']) > 0 ? 'হারানো মাল (কেনা দাম)' : 'হারানো মাল (DM-এর নামে, কেনা দাম বাদে)', tks(-num0(p['missing_net'])), color: num0(p['missing_net']) > 0 ? PC.red : PC.green),
      if (num0(p['platform_fee']) > 0) PKv('প্ল্যাটফর্ম ফি', tkp(-num0(p['platform_fee'])), color: PC.red),
      const Divider(height: 14, color: PC.line),
      PKv('নিট লাভ', tkp(net), bold: true, size: 20, color: net >= 0 ? PC.green : PC.red),
      Text('${p['is_estimated'] == true ? 'সব ভ্যানের হিসাব শেষ হয়নি — এটা আনুমানিক। ' : ''}SR নিট ${tks(p['sr_net_oc'])} মাস শেষে বেতনের সাথে সমন্বয় হবে', style: hs(11.5, color: PC.faint)),
    ]));
  }

  Widget _gapBox(bool short) {
    final amount = short ? _short : _over, fix = short ? _fix : _fixOver;
    final names = pl(_c['variances']).where((v) => num0(v['diff']) < 0 == short).map((v) => '${v['dsr']}${v['note'] != null ? ' (“${v['note']}”)' : ''}').join(', ');
    final opts = short
        ? [('dm', 'DM-এর নামে বাকি লিখুন', 'তার মজুরি থেকে কাটা যাবে'), ('loss', 'খরচে লিখুন', 'ব্যবসার লোকসান'), ('later', 'পরে দেখব', 'দিন খোলা থাকবে')]
        : [('baki', 'আগের বাকি থেকে এসেছে', 'দোকান পুরোনো টাকা দিয়েছে'), ('adv', 'দোকানের অগ্রিম', 'পরের মালে কাটবে'), ('later', 'পরে দেখব', 'দিন খোলা থাকবে')];
    return PCard(
      padding: const EdgeInsets.all(16), ring: const Color(0xFFF7C9C6),
      child: PCol(gap: 10, [
        Text('⚠ ${tkp(amount)} ${short ? 'কম পড়েছে' : 'বেশি এসেছে'}', style: hs(16, w: w8)),
        Text('$names${names.isEmpty ? '' : ' · '}দিন বন্ধের আগে একটা বাছুন:', style: hs(13, color: PC.ink2)),
        for (final o in opts)
          POption(on: fix == o.$1, onTap: () => setState(() => short ? _fix = o.$1 : _fixOver = o.$1), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(o.$2, style: hs(14.5, w: w7)), Text(o.$3, style: hs(12, color: PC.mut))])),
      ]),
    );
  }
}
