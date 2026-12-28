import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../ui/hkit.dart';
import 'pkit.dart';

/// PMSettle — ভ্যানের হিসাব: the vans of a day and which ones wait for checking.
class SettlePage extends StatefulWidget {
  const SettlePage({super.key});
  @override
  State<SettlePage> createState() => _SettlePageState();
}

class _SettlePageState extends State<SettlePage> with PLoad {
  String _date = todayYmd();
  @override
  String get cacheKey => 'settle_$_date';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/settlements', query: {'date': _date});

  void _go(String d) {
    _date = d;
    reload(clear: true);
  }

  @override
  Widget build(BuildContext context) {
    final rows = pl(data?['settlements']), today = todayYmd();
    final days = [for (var i = 0; i < 7; i++) addDays(today, -i)];
    const wd = ['', 'সোম', 'মঙ্গল', 'বুধ', 'বৃহঃ', 'শুক্র', 'শনি', 'রবি'];
    final wait = rows.where((s) => pm(s['trip'])['status_key'] == 'in_review').length;
    return PPage(
      title: 'ভ্যানের হিসাব', sub: 'ধাপ 2 · ভ্যান ফিরলে মিলিয়ে নিন', nav: 0,
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      children: () => [
        SizedBox(
          height: 62,
          child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
            for (final d in days)
              GestureDetector(
                onTap: () => _go(d),
                child: Container(
                  width: 58, margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(color: d == _date ? PC.blue : Colors.white, borderRadius: BorderRadius.circular(16), border: d == _date ? Border.all(color: Colors.white, width: 1.5) : null, boxShadow: PC.shadow),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(d == today ? 'আজ' : d == days[1] ? 'গতকাল' : wd[DateTime.parse(d).weekday], style: hs(11, color: d == _date ? Colors.white : PC.mut)),
                    Text('${DateTime.parse(d).day}', style: nt(17, color: d == _date ? Colors.white : PC.ink)),
                  ]),
                ),
              ),
            Semantics(
              button: true, label: 'তারিখ বাছুন',
              child: GestureDetector(
                onTap: () async {
                  final d = await pickDate(context, _date);
                  if (d != null) _go(d);
                },
                child: Container(width: 56, alignment: Alignment.center, decoration: BoxDecoration(color: days.contains(_date) ? Colors.white : PC.soft, borderRadius: BorderRadius.circular(16), boxShadow: PC.shadow), child: const Text('📅', style: TextStyle(fontSize: 20))),
              ),
            ),
          ]),
        ),
        PLabel(_date != today ? '${dShort(_date)} · ${rows.length}টি ভ্যানের হিসাব' : wait > 0 ? '$waitটি ভ্যানের হিসাব নিতে হবে' : rows.isEmpty ? 'আজ কোনো ভ্যান নেই' : 'নেওয়ার মতো হিসাব নেই'),
        if (rows.isEmpty) const PEmpty('এই দিনে কোনো ভ্যান বের হয়নি।') else PRows([for (final s in rows) _row(s)]),
      ],
    );
  }

  Widget _row(Map<String, dynamic> s) {
    final t = pm(s['trip']), k = t['status_key'], c = pm(s['counts']), cash = pm(s['cash']);
    final sub = k == 'in_review';
    final detail = sub ? '${timeBn('${t['submitted_at']}')} জমা' : k == 'settled' ? tkp(cash['partner_received'] ?? cash['counted']) : t['settlement_status'] == 'returned' ? 'ঠিক করতে ফেরত গেছে' : 'রাস্তায় · ${c['stops_done']}/${c['stops_total']} দোকান';
    return PRow(
      vpad: 14,
      lead: PAvatar(ini(t['dsr']), bg: sub ? PC.blue : PC.tile, fg: sub ? Colors.white : PC.mut),
      title: '${t['dsr']}', sub: '${dayName('${t['date']}')} · $detail',
      end: sub ? const PTag('জমা দিয়েছে', size: 12) : k == 'settled' ? const PTag.ok('✓ শেষ', size: 12) : const PTag.warn('জমা বাকি', size: 12),
      chevron: true,
      onTap: () async {
        await pPush(context, SettleDetail(s: s, types: pl(data?['expense_types'])));
        reload();
      },
    );
  }
}

/// PMSettleD — one van: returns, damage, SR over/commission, cash; then confirm.
class SettleDetail extends StatefulWidget {
  const SettleDetail({super.key, required this.s, required this.types});
  final Map<String, dynamic> s;
  final List<Map<String, dynamic>> types;
  @override
  State<SettleDetail> createState() => _SettleDetailState();
}

class _SettleDetailState extends State<SettleDetail> {
  late Map<String, dynamic> _s = widget.s;
  int _open = 0;
  final _ok = <int>{};
  String _co = '';
  final _ret = <int, int>{}; // product → counted pieces
  final _dmg = <int, num>{}; // company → taka
  final _over = <int, num>{}, _com = <int, num>{}; // SR → taka
  final _why = <int, String>{};
  String? _missFix; // goods that did not come back: dm / loss
  String _dmgFix = 'dm'; // damage the partner lowered: dm / loss
  bool? _match;
  late final _cash = TextEditingController(text: plain(num0(pm(_s['cash'])['counted'])));

  @override
  void dispose() {
    _cash.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _t => pm(_s['trip']);
  List<Map<String, dynamic>> get _items => pl(_s['return_items']);
  List<Map<String, dynamic>> get _srs => pl(_s['sr_oc_rows']);
  List<Map<String, dynamic>> get _cos => pl(pm(_s['damage_review'])['companies']);
  int _rq(Map r) => _ret[int0(r['product_id'])] ?? int0(r['expected_return_pcs']);
  num _ov(Map r) => _over[int0(r['sr_id'])] ?? num0(r['over']);
  num _cm(Map r) => _com[int0(r['sr_id'])] ?? num0(r['commission']).abs();
  double _net(Map r) => _ov(r).toDouble() - _cm(r);
  bool _changed(Map r) => (_net(r) - num0(r['over']) - num0(r['commission'])).abs() > .004;
  num _dq(Map c) => _dmg[int0(c['company_id'])] ?? num0(c['amount']);
  double get _due => num0(pm(_s['summary'])['net_pay']);
  double get _got => _match == false ? typed(_cash.text) : num0(pm(_s['cash'])['counted']);
  bool _done(int i) => i < 3 ? _ok.contains(i) : _match != null;

  /// Pieces and dealer price of goods that should have come back but did not.
  (int, double) get _missing => _items.fold((0, 0.0), (a, r) {
        final n = int0(r['expected_return_pcs']) - _rq(r);
        return n > 0 ? (a.$1 + n, a.$2 + n * num0(r['base_rate'])) : a;
      });
  double get _dmgLess => _cos.fold<double>(0, (a, c) => a + num0(c['amount']) - _dq(c)).clamp(0, double.infinity).toDouble();

  Future<void> _finish() async {
    if (_missing.$1 > 0 && _missFix == null) {
      setState(() => _open = 0);
      return pToast(context, 'হারানো মাল কার নামে যাবে বাছুন।', error: true);
    }
    final miss = _srs.where((r) => _changed(r) && (_why[int0(r['sr_id'])] ?? '').isEmpty);
    if (miss.isNotEmpty) {
      setState(() => _open = 2);
      return pToast(context, '${miss.first['sr_name']}-এর বদলের কারণ বাছুন।', error: true);
    }
    final r = await pAct(context, () => pSend('POST', '/settlements/${_t['id']}/approve', {
          'cash_received': _got,
          'returns': {for (final i in _items) '${i['product_id']}': _rq(i)},
          'missing_fix': _missFix,
          'damage_fix': _dmgFix,
          if (_cos.isNotEmpty) 'damage_by_company': {for (final c in _cos) '${c['company_id']}': _dq(c)},
          'sr_oc': {for (final x in _srs) if (_changed(x)) '${x['sr_id']}': _net(x)},
          'sr_oc_reason': {for (final x in _srs) if (_changed(x)) '${x['sr_id']}': _why[int0(x['sr_id'])]},
        }));
    if (r != null && mounted) Navigator.pop(context);
  }

  Future<void> _back() => pSheet(context, (s, _) {
        final c = TextEditingController();
        return PCol([
          PSheetHead(title: 'গরমিল · DM-কে ফেরত পাঠান', sub: '${_t['dsr']} ঠিক করে আবার জমা দেবেন'),
          PInput(c, 'কী ঠিক করতে হবে? *'),
          PBig('ফেরত পাঠান', color: PC.red, onTap: () async {
            final r = await pAct(s, () => pSend('POST', '/settlements/${_t['id']}/send-back', {'note': c.text.trim()}));
            if (r == null || !s.mounted) return;
            Navigator.pop(s);
            if (mounted) Navigator.pop(context);
          }),
        ]);
      });

  Future<void> _expense() => pSheet(context, (s, set) {
        return _ExpenseForm(title: 'খরচ যোগ করুন · ${_t['dsr']}', types: widget.types, trip: int0(_t['id']), list: pl(_s['expenses']), onChange: (n) {
          if (mounted) setState(() => _s = n);
        });
      });

  @override
  Widget build(BuildContext context) {
    final k = _t['status_key'], c = pm(_s['counts']);
    final review = k == 'in_review';
    final left = [0, 1, 2, 3].where((i) => !_done(i)).length;
    return PPage(
      title: '${_t['dsr']} · হিসাব', sub: 'ফেরত, ড্যামেজ, ওভার, ক্যাশ',
      foot: !review ? null : Row(children: [
        Expanded(flex: 10, child: PBig('⚑ গরমিল', height: 56, size: 14.5, color: const Color(0xFFFFF5F5), fg: PC.red, border: const Color(0xFFF5C2C0), onTap: _back)),
        const SizedBox(width: 10),
        Expanded(flex: 17, child: PBig(left > 0 ? '$leftটি ধাপ বাকি' : _match == false ? '⚠ গরমিলসহ শেষ করুন' : '✓ হিসাব শেষ করুন', height: 56, size: 15.5, color: _match == false ? PC.red : PC.green, onTap: left > 0 ? null : _finish)),
      ]),
      children: () => [
        if (k == 'dispatched') PCard(padding: const EdgeInsets.all(30), child: Text('🚚 এই ভ্যান এখনো রাস্তায় · ${bn(c['stops_done'])}/${bn(c['stops_total'])} দোকান', textAlign: TextAlign.center, style: hs(14.5, color: PC.mut))),
        if (k == 'settled') ...[
          PNote.ok('✓ হিসাব শেষ · ${dateTimeBn('${_t['approved_at']}')}'),
          _summary(),
        ],
        if (review) ...[
          PCard(child: PCol([
            Row(children: [
              Expanded(child: Text('জমা ${timeBn('${_t['submitted_at']}')} · ${bn(c['stops_total'])}টি দোকান', style: hs(13, color: PC.mut))),
              Text('${4 - left}/4 ধাপ', style: hs(13, w: w7, color: PC.blue)),
            ]),
            Row(children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 5),
                Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 300), height: 6, decoration: BoxDecoration(color: _done(i) ? PC.green : _open == i ? PC.blue : PC.line2, borderRadius: BorderRadius.circular(9)))),
              ],
            ]),
          ])),
          _section(0, 'ফেরত মাল', _done(0) ? '✓ মিলেছে' : '${_items.length}টি পণ্য ফেরত আসার কথা', _returns),
          _section(1, 'ড্যামেজ', _done(1) ? '✓ লেখা হয়েছে' : _cos.isEmpty ? 'কোনো ড্যামেজ নেই' : 'কোম্পানি অনুযায়ী টাকা', _damage),
          _section(2, 'SR ওভার / কমিশন', _done(2) ? '✓ ঠিক আছে' : '${_srs.length} জন SR', _oc),
          _section(3, 'ক্যাশ', _match == null ? 'DM কত টাকা দিল' : _match! ? '✓ গুনে মিলেছে' : '⚠ গরমিল আছে', _cashBody),
        ],
      ],
    );
  }

  Widget _summary() {
    final m = pm(_s['summary']), cash = pm(_s['cash']), ch = pm(_s['charges']);
    return PCard(child: Column(children: [
      PKv('বিক্রি (SR দামে)', tkp(m['total_sales_sr'])),
      if (num0(m['ready_sale']) > 0) PKv('রেডি সেল', tks(m['ready_sale']), color: PC.green),
      if (num0(m['prior_due_collected']) > 0) PKv('আগের বাকি আদায়', tks(m['prior_due_collected']), color: PC.green),
      PKv('ড্যামেজ', tkp(-num0(m['damaged_amount'])), color: PC.red),
      PKv('নতুন বাকি', tkp(-num0(m['retailer_due'])), color: PC.red),
      PKv('খরচ', tkp(-num0(m['daily_expenses'])), color: PC.red),
      if (num0(m['credit_used']) > 0) PKv('দোকানের আগের জমা কাটা', tkp(-num0(m['credit_used'])), color: PC.red),
      if (num0(m['shop_advance']) > 0) PKv('দোকানের অগ্রিম', tks(m['shop_advance']), color: PC.green),
      PKv('জমা দেওয়ার কথা', tkp(m['net_pay']), bold: true, size: 17),
      PKv('জমা নেওয়া হয়েছে', tkp(cash['partner_received'] ?? cash['counted']), bold: true, size: 17, color: PC.green),
      if (num0(ch['missing']) > 0) PKv('হারানো মাল · DM-এর নামে', tkp(ch['missing']), color: PC.amber)
      else if (num0(ch['missing_cost']) > 0) PKv('হারানো মাল · লোকসান (কেনা দাম)', tkp(-num0(ch['missing_cost'])), color: PC.red),
      if (num0(ch['damage']) > 0) PKv('না মেলা ড্যামেজ · DM-এর নামে', tkp(ch['damage']), color: PC.amber),
    ]));
  }

  /// "Whose is it" question for missing goods / lowered damage.
  Widget _whose(String text, String loss, String? value, ValueChanged<String> onTap) => Container(
        padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: PC.amberSoft, borderRadius: BorderRadius.circular(14)),
        child: PCol(gap: 8, [
          Text(text, style: hs(13, w: w7, color: PC.amber)),
          PPick<String>(items: [('dm', 'DM-এর নামে লিখুন'), ('loss', loss)], value: value, onTap: onTap),
        ]),
      );

  Widget _section(int i, String title, String sub, List<Widget> Function() body) {
    final on = _open == i, ok = _done(i), bad = i == 3 && _match == false;
    return PCard(
      padding: EdgeInsets.zero, ring: on ? PC.blue : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _open = on ? -1 : i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            child: Row(children: [
              Container(width: 30, height: 30, alignment: Alignment.center, decoration: BoxDecoration(color: ok ? PC.green : on ? PC.blue : const Color(0xFFEEF1F6), borderRadius: BorderRadius.circular(10)),
                  child: Text(ok ? '✓' : '${i + 1}', style: nt(13, color: ok || on ? Colors.white : PC.faint, h: 1))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: hs(16, w: w7)),
                Text(bn(sub), style: hs(12.5, color: bad ? PC.red : ok ? PC.green : PC.mut)),
              ])),
              Text(on ? '▴' : '▾', style: hs(18, color: PC.faint, h: 1)),
            ]),
          ),
        ),
        if (on)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: PCol(gap: 10, [
              ...body(),
              if (i < 3)
                PBig(ok ? '✓ ঠিক আছে' : '✓ ঠিক আছে · পরের ধাপ', height: 46, size: 14.5, color: ok ? PC.greenSoft : PC.blue, fg: ok ? PC.green : Colors.white, onTap: () => setState(() {
                      _ok.add(i);
                      _open = i + 1;
                    })),
            ]),
          ),
      ]),
    );
  }

  List<Widget> _returns() {
    final cos = _items.map((p) => '${p['company']}').toSet().toList();
    final odd = _items.where((r) => _rq(r) != int0(r['expected_return_pcs'])).length;
    return [
      if (cos.length > 1) PPills<String>(small: true, idle: PC.tile, items: [('', 'সব'), for (final c in cos) (c, c)], value: _co, onTap: (v) => setState(() => _co = v)),
      Row(children: [
        Expanded(child: Text('${_items.length}টি পণ্য · $oddটিতে অমিল', style: hs(11.5, color: PC.mut))),
        GestureDetector(onTap: () => setState(_ret.clear), child: Text('✓ সব ঠিক', style: hs(12, w: w8, color: PC.green))),
      ]),
      if (_items.isEmpty) const PEmpty('ভ্যানে কোনো মাল ফেরত নেই।'),
      for (final r in _items.where((r) => _co.isEmpty || r['company'] == _co))
        Builder(builder: (_) {
          final q = _rq(r), df = q - int0(r['expected_return_pcs']);
          return Container(
            padding: const EdgeInsets.only(top: 10), decoration: const BoxDecoration(border: Border(top: BorderSide(color: PC.line))),
            child: PCol(gap: 8, [
              Row(children: [
                PImg(r, size: 34),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${r['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(14, w: w7)),
                  Text('আসার কথা ${qtyOf(r, r['expected_return_pcs'])}', style: hs(11.5, color: PC.mut)),
                ])),
                df == 0 ? const PTag.ok('✓', size: 11) : df < 0 ? PTag.bad('${-df} পিস কম', size: 11) : PTag('+$df বেশি', size: 11),
              ]),
              PBoxPcs(p: r, pcs: q, max: int0(r['expected_return_pcs']), onChange: (v) => setState(() => _ret[int0(r['product_id'])] = v)),
            ]),
          );
        }),
      if (_missing.$1 > 0) _whose('${_missing.$1} পিস মাল কম (${tkp(_missing.$2)}) — কার নামে যাবে?', 'আমার লোকসান', _missFix, (v) => setState(() => _missFix = v)),
      if (_items.isNotEmpty) Text('বেশি মাল এলে ⚑ গরমিল চেপে DM-কে ডেলিভারি ঠিক করতে বলুন।', style: hs(11.5, color: PC.mut)),
    ];
  }

  List<Widget> _damage() {
    final items = pl(pm(_s['damage_review'])['items']);
    return [
      if (_cos.isEmpty) const PNote.ok('এই ভ্যানে কোনো ড্যামেজ লেখা হয়নি'),
      for (final c in _cos)
        Row(children: [
          Container(width: 6, height: 28, decoration: BoxDecoration(color: PC.red, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 10),
          Expanded(child: Text('${c['company']}', style: hs(14, w: w7))),
          PStep(value: _dq(c), step: 50, money: true, color: PC.red, onChange: (v) => setState(() => _dmg[int0(c['company_id'])] = v)),
        ]),
      if (_dmgLess > .004) _whose('DM-এর লেখার চেয়ে ${tkp(_dmgLess)} কম — এই টাকা?', 'মাফ করুন', _dmgFix, (v) => setState(() => _dmgFix = v)),
      if (num0(pm(_s['summary'])['damage_credit']) > 0) PNote.plain('এর মধ্যে ${tkp(pm(_s['summary'])['damage_credit'])} বিলের চেয়ে বেশি ছিল। ক্যাশ থেকে কাটেনি, দোকানের পরের বিলে কাটবে।'),
      if (items.isNotEmpty) PNote.plain(items.map((d) => '${d['product']} · ${d['qty_pcs']} পিস · ${d['retailer']}${'${d['note'] ?? ''}'.isEmpty ? '' : ' (${d['note']})'}').join('\n')),
    ];
  }

  List<Widget> _oc() => [
        if (_srs.isEmpty) const PEmpty('এই ভ্যানে SR-এর মেমো নেই।'),
        for (final r in _srs)
          Builder(builder: (_) {
            final id = int0(r['sr_id']), n = _net(r);
            return PCol(gap: 8, [
              const Divider(height: 1, color: PC.line),
              Row(children: [
                Expanded(child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${r['sr_name']}', style: hs(14.5, w: w7)),
                  TextSpan(text: ' · ${bn(r['shops'])} দোকান · মাসে ${tks(r['month'])}', style: hs(12, color: PC.mut)),
                ]))),
                Text('নিট ${tks(n)}', style: hs(13, w: w8, color: n >= 0 ? PC.green : PC.red)),
              ]),
              Row(children: [
                Expanded(child: PCol(gap: 4, [
                  Text('ওভার', style: hs(12, w: w7, color: PC.green)),
                  PStep(width: double.infinity, value: _ov(r), step: 10, money: true, color: PC.green, bg: PC.greenSoft, onChange: (v) => setState(() => _over[id] = v)),
                ])),
                const SizedBox(width: 8),
                Expanded(child: PCol(gap: 4, [
                  Text('কমিশন', style: hs(12, w: w7, color: PC.red)),
                  PStep(width: double.infinity, value: _cm(r), step: 10, money: true, color: PC.red, bg: PC.redSoft, onChange: (v) => setState(() => _com[id] = v)),
                ])),
              ]),
              if (_changed(r))
                Container(
                  padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: const Color(0xFFFFF8EC), borderRadius: BorderRadius.circular(12)),
                  child: PCol(gap: 6, [
                    Text('✏️ বদলেছেন · কারণ বাছুন (বাধ্যতামূলক)', style: hs(12, w: w7, color: const Color(0xFF8A4B00))),
                    PPick<String>(items: const [('দোকান কম দাম চেয়েছে', 'দোকান কম দাম চেয়েছে'), ('দাম ভুল ছিল', 'দাম ভুল ছিল'), ('অফার', 'অফার')], value: _why[id], onTap: (v) => setState(() => _why[id] = v)),
                  ]),
                ),
            ]);
          }),
      ];

  List<Widget> _cashBody() {
    final m = pm(_s['summary']), cash = pm(_s['cash']), note = cash['dsr_note'];
    final gap = _got - _due, even = gap.abs() < 1; // paisa is not a gap
    Widget b(String t, bool v, Color c) => Expanded(child: PBig(t, height: 48, color: _match == v ? c : Colors.white, fg: _match == v ? Colors.white : c, border: _match == v ? null : PC.line2, size: 15, onTap: () => setState(() => _match = v)));
    return [
      PKv('সিস্টেমে ক্যাশ', tkp(m['system_cash']), vpad: 0),
      Row(children: [
        Expanded(child: Text('খরচ · ${bn(pl(_s['expenses']).length)}টি', style: hs(14, color: PC.mut))),
        GestureDetector(
          onTap: _expense,
          child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: PC.soft, borderRadius: BorderRadius.circular(99), border: Border.all(color: PC.blue)), child: Text('＋ যোগ / দেখুন', style: hs(12, w: w8, color: PC.blue, h: 1.2))),
        ),
        const SizedBox(width: 10),
        Text(tkp(-num0(m['daily_expenses'])), style: nt(14, color: PC.red)),
      ]),
      const Divider(height: 1, color: PC.line),
      PKv('জমা দেওয়ার কথা', tkp(_due), bold: true, size: 17, vpad: 0),
      PKv('DM জমা দিয়েছে', tkp(cash['counted']), bold: true, size: 17, vpad: 0),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), decoration: BoxDecoration(color: even ? PC.greenSoft : PC.redSoft, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(even ? '✓ মিলে গেছে' : gap < 0 ? '${tkp(-gap)} কম জমা' : '${tkp(gap)} বেশি', style: nt(15, color: even ? PC.green : PC.red)),
          if (note != null) Text('DM-এর নোট: “$note”', style: hs(12.5, color: PC.ink2)),
        ]),
      ),
      for (final r in pl(_s['refunds'])) PNote('বাকি বাতিল · ${r['retailer']}-কে ${tkp(r['amount'])} ${r['done'] == true ? 'ফেরত দিয়েছে বলে DM জানিয়েছে' : 'ফেরত দেওয়া বাকি'}'),
      Text('গুনে দেখেছেন?', style: hs(13.5, w: w7)),
      Row(children: [b('✓ মিলেছে', true, PC.green), const SizedBox(width: 8), b('✕ মিলেনি', false, PC.red)]),
      if (_match == false) PMoneyBox(controller: _cash, label: 'গুনে কত পেলেন?', onChanged: (_) => setState(() {})),
    ];
  }
}

/// Expense of a van under review: kind, amount, place; list of what is there (can be removed).
class _ExpenseForm extends StatefulWidget {
  const _ExpenseForm({required this.title, required this.types, required this.trip, required this.list, required this.onChange});
  final String title;
  final List<Map<String, dynamic>> types, list;
  final int trip;
  final ValueChanged<Map<String, dynamic>> onChange;
  @override
  State<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends State<_ExpenseForm> {
  late String? _k = widget.types.isEmpty ? null : '${widget.types.first['key']}';
  late List<Map<String, dynamic>> _list = widget.list;
  final _amt = TextEditingController(), _place = TextEditingController();

  Future<void> _run(Future<Map<String, dynamic>> Function() call) async {
    final r = await pAct(context, call);
    if (r == null || !mounted) return;
    final s = pm(r['settlement']);
    widget.onChange(s);
    setState(() {
      _list = pl(s['expenses']);
      _amt.clear();
      _place.clear();
    });
  }

  @override
  Widget build(BuildContext context) => PCol([
        PSheetHead(title: widget.title),
        Text('1. কিসের খরচ?', style: hs(13, w: w7)),
        PPick<String>(cols: 3, items: [for (final t in widget.types) ('${t['key']}', '${expenseEmoji[t['key']] ?? '📦'} ${t['label']}')], value: _k, onTap: (v) => setState(() => _k = v)),
        Text('2. কত টাকা?', style: hs(13, w: w7)),
        PMoneyBox(controller: _amt, label: '', onChanged: (_) => setState(() {})),
        Text('3. কোথায়?', style: hs(13, w: w7)),
        PInput(_place, 'যেমন বাঘা রোড (ঐচ্ছিক)'),
        if (_list.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), decoration: BoxDecoration(color: PC.tile, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              for (final e in _list)
                Row(children: [
                  Expanded(child: Text('${e['title']}${'${e['note'] ?? ''}'.isEmpty ? '' : ' · ${e['note']}'}', style: hs(13.5))),
                  Text(tkp(-num0(e['amount'])), style: nt(13.5, color: PC.red)),
                  IconButton(tooltip: 'মুছুন', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 16, color: PC.faint), onPressed: () => _run(() => pSend('DELETE', '/settlements/${widget.trip}/expenses/${e['id']}'))),
                ]),
            ]),
          ),
        PBig('খরচ যোগ করুন', onTap: typed(_amt.text) <= 0 || _k == null ? null : () => _run(() => pSend('POST', '/settlements/${widget.trip}/expenses', {'type': _k, 'amount': typed(_amt.text), 'place': _place.text.trim()}))),
      ]);
}

const expenseEmoji = {'oil': '⛽', 'food': '🍱', 'toll': '🅿', 'chada': '🛣', 'fix': '🔧', 'load': '💪', 'other': '📦'};
