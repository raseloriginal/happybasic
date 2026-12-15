import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../core/session.dart';
import '../ui/hkit.dart';
import 'pkit.dart';
import 'settle_page.dart' show expenseEmoji;

/// PMBank — ব্যাংক জমা ও লেজার: goods taken vs money given, per company.
class BankPage extends StatefulWidget {
  const BankPage({super.key, this.ledger = false});
  /// Opened from "লেজার": the statement sheet opens at once.
  final bool ledger;
  @override
  State<BankPage> createState() => _BankPageState();
}

class _BankPageState extends State<BankPage> with PLoad {
  int? _co;
  late bool _auto = widget.ledger;
  @override
  String get cacheKey => 'bank';
  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await ApiClient.get('/partner/bank');
    if (_auto) {
      _auto = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _c.isNotEmpty) _statement();
      });
    }
    return r;
  }

  List<Map<String, dynamic>> get _cos => pl(data?['companies']);
  Map<String, dynamic> get _c => _cos.where((c) => int0(c['id']) == _co).firstOrNull ?? _cos.firstOrNull ?? {};

  static const _icon = {'lot_purchase': '📦', 'damage_claim': '💔', 'adjustment': '⚖', 'bank': '🏦', 'bkash': '📱', 'cash': '💵'};
  static const _name = {'lot_purchase': 'লট এসেছে', 'damage_claim': 'ড্যামেজ ফেরত', 'adjustment': 'সমন্বয়', 'bank': 'ব্যাংক জমা', 'bkash': 'বিকাশ জমা', 'cash': 'নগদ জমা'};
  String _key(Map e) => e['type_key'] == 'payment' ? '${e['method'] ?? 'bank'}' : '${e['type_key']}';

  @override
  Widget build(BuildContext context) {
    final c = _c, book = pm(c['book']), due = -num0(book['net']);
    final month = todayYmd().substring(0, 7);
    final rows = pl(book['entries']).where((e) => '${e['date']}'.startsWith(month)).toList().reversed.toList();
    return PPage(
      title: 'ব্যাংক জমা', sub: 'কোম্পানিকে মালের টাকা',
      loading: data == null, error: err, stale: stale, onRefresh: reload, foot: c.isEmpty ? null : PBig('🏦 নতুন জমা', onTap: _deposit),
      children: () => c.isEmpty
          ? const [PEmpty('কোনো কোম্পানি যোগ করা নেই।')]
          : [
              PPills<int>(items: [for (final x in _cos) (int0(x['id']), '${x['name']}')], value: int0(c['id']), onTap: (v) => setState(() => _co = v)),
              PCard(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(due < -.004 ? '${c['name']}-এর কাছে অগ্রিম আছে' : '${c['name']}-কে দিতে হবে', style: hs(13, color: PC.mut)),
                  Text(tkp(due.abs()), style: nt(32, w: w8, color: due > .004 ? PC.red : PC.green, h: 1.2)),
                  const Divider(height: 24, color: PC.line),
                  Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('📦 মাল নিয়েছি', style: hs(11.5, color: PC.mut)), Text(tkp(book['taken']), style: nt(16))])),
                    Container(width: 1, height: 36, color: PC.line),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('🏦 জমা দিয়েছি', style: hs(11.5, color: PC.mut)), Text(tkp(book['paid']), style: nt(16, color: PC.green))])),
                  ]),
                ]),
              ),
              PLabel('লেজার · এই মাস', end: GestureDetector(
                onTap: _statement,
                child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(color: PC.soft, borderRadius: BorderRadius.circular(11)), child: Text('📄 স্টেটমেন্ট', style: hs(12.5, w: w8, color: PC.blue))),
              )),
              if (rows.isEmpty) const PEmpty('এই মাসে কোনো লেনদেন নেই।') else PRows([
                for (final e in rows)
                  PRow(
                    lead: PEmoji(_icon[_key(e)] ?? '📄', size: 38, bg: num0(e['debit']) > 0 ? PC.redSoft : PC.greenSoft),
                    title: _name[_key(e)] ?? '${e['type_key']}', sub: [dShort(e['date']), if (e['lot'] != null) '${e['lot']}', if (e['kind'] != 'lot' && '${e['note'] ?? ''}'.isNotEmpty) '${e['note']}'].join(' · '),
                    end: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(num0(e['debit']) > 0 ? tks(e['debit']) : tkp(-num0(e['credit'])), style: nt(14.5, color: num0(e['debit']) > 0 ? PC.red : PC.green)),
                      Text('ব্যালেন্স ${tkp(-num0(e['net']))}', style: hs(11, color: PC.faint)),
                    ]),
                  ),
              ]),
            ],
    );
  }

  Future<void> _deposit() {
    final c = _c, book = pm(c['book']), due = -num0(book['net']);
    final lots = pl(book['lots']).where((l) => num0(l['net']) < -.004).toList();
    int? lot;
    var how = 'bank';
    final amt = TextEditingController(), note = TextEditingController();
    return pSheet(context, (s, set) {
      final v = typed(amt.text), left = ((due - v) * 100).round() / 100;
      return PCol([
        PSheetHead(title: 'নতুন জমা · ${c['name']}', sub: 'দিতে হবে ${tkp(due)}'),
        if (lots.isNotEmpty) Text('কোন লটের টাকা?', style: hs(13, w: w7)),
        for (final l in lots.take(6))
          POption(
            on: lot == int0(l['id']), onTap: () => set(() {
              lot = lot == int0(l['id']) ? null : int0(l['id']);
              if (lot != null) amt.text = plain(-num0(l['net']));
            }),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${l['code']}', style: hs(14, w: w7)), Text('${dShort(l['date'])} · দাম ${tkp(l['price'])}', style: hs(11.5, color: PC.mut))])),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text('এখনো দিতে হবে', style: hs(10.5, color: PC.mut)), Text(tkp(-num0(l['net'])), style: nt(14))]),
            ]),
          ),
        Text('কীভাবে দিলেন?', style: hs(13, w: w7)),
        PPick<String>(cols: 3, items: const [('bank', '🏦 ব্যাংক'), ('bkash', '📱 বিকাশ'), ('cash', '💵 নগদ')], value: how, onTap: (x) => set(() => how = x)),
        PMoneyBox(controller: amt, label: 'কত টাকা?', onChanged: (_) => set(() {})),
        PInput(note, 'স্লিপ / TrxID (ঐচ্ছিক)'),
        left <= 0 ? PNote.ok(left < -.004 ? '✓ পুরো শোধ · ${tkp(-left)} অগ্রিম থাকবে' : '✓ ${c['name']}-এর পুরো বাকি শোধ হবে') : PNote('জমার পরে বাকি থাকবে ${tkp(left)}', center: true),
        PBig('জমা সেভ করুন', onTap: v <= 0 ? null : () async {
          final r = await pAct(s, () => pSend('POST', '/bank', {'company_id': c['id'], 'type': 'payment', 'amount': v, 'method': how, 'note': note.text.trim(), 'lot_id': lot, 'date': todayYmd()}), ok: '${tkp(v)} জমা সেভ হলো');
          if (r == null) return;
          if (s.mounted) Navigator.pop(s);
          reload();
        }),
      ]);
    });
  }

  Future<void> _statement() => showHSheet(context, builder: (_) => _Statement(company: _c, names: _name));
}

class _Statement extends StatefulWidget {
  const _Statement({required this.company, required this.names});
  final Map<String, dynamic> company;
  final Map<String, String> names;
  @override
  State<_Statement> createState() => _StatementState();
}

class _StatementState extends State<_Statement> {
  int _r = 0, _seq = 0;
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  (String, String) get _range {
    final t = DateTime.now();
    return switch (_r) {
      1 => (ymd(DateTime(t.year, t.month - 1)), ymd(DateTime(t.year, t.month, 0))),
      2 => (ymd(DateTime(t.year, t.month - 2)), todayYmd()),
      _ => (ymd(DateTime(t.year, t.month)), todayYmd()),
    };
  }

  Future<void> _load() async {
    final n = ++_seq;
    setState(() => _d = null);
    try {
      final r = await ApiClient.get('/partner/bank/statement', query: {'company': widget.company['id'], 'from': _range.$1, 'to': _range.$2});
      if (mounted && n == _seq) setState(() => _d = pm(r['statement']));
    } on ApiException catch (e) {
      if (mounted && n == _seq) {
        pToast(context, e.message, error: true);
        setState(() => _d = {});
      }
    }
  }

  String _label(Map e) => e['type_key'] == 'payment' ? 'জমা${'${e['note'] ?? ''}'.isEmpty ? '' : ' · ${e['note']}'}' : '${widget.names[e['type_key']] ?? e['type']}${e['ref'] == null ? '' : ' · ${e['ref']}'}';

  @override
  Widget build(BuildContext context) {
    final d = _d, rows = pl(d?['entries']).reversed.toList(), me = context.read<AuthState>().name;
    String amount(Map e) => num0(e['debit']) > 0 ? tks(e['debit']) : tkp(-num0(e['credit']));
    final span = '${dateBn(_range.$1)} – ${dateBn(_range.$2)}';
    return PCol([
      PSheetHead(title: 'লেজার স্টেটমেন্ট · ${widget.company['name']}'),
      PPick<int>(cols: 3, items: const [(0, 'এই মাস'), (1, 'গত মাস'), (2, '3 মাস')], value: _r, onTap: (v) {
        _r = v;
        _load();
      }),
      if (d == null)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator(color: PC.blue)))
      else
        Container(
          padding: const EdgeInsets.all(14), decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: PC.line2, width: 1.5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [Expanded(child: Text(me, style: hs(13, w: w8))), Text('STATEMENT', style: nt(12, color: PC.blue))]),
            Text('${widget.company['name']} · $span', style: hs(12, color: PC.faint)),
            PKv('প্রারম্ভিক জের', tkp(d['opening']), size: 12.5, dashed: true),
            for (final e in rows) PKv('${dShort(e['date'])} · ${_label(e)}', amount(e), size: 12.5, dashed: true, color: num0(e['debit']) > 0 ? PC.red : PC.green),
            PKv('সমাপনী জের (দিতে হবে)', tkp(d['closing']), bold: true),
            const SizedBox(height: 24),
            Row(children: [
              for (final x in ['প্রস্তুতকারী', 'পার্টনার স্বাক্ষর', 'কোম্পানি প্রতিনিধি'])
                Expanded(child: Container(margin: const EdgeInsets.symmetric(horizontal: 4), padding: const EdgeInsets.only(top: 3), decoration: const BoxDecoration(border: Border(top: BorderSide(color: PC.chev))), child: Text(x, textAlign: TextAlign.center, style: hs(10.5, color: PC.faint)))),
            ]),
          ]),
        ),
      PBig('🖨 প্রিন্ট', height: 54, onTap: d == null || d.isEmpty ? null : () => pPrint(context, [
            ReceiptLine(me, style: ReceiptStyle.title, center: true),
            ReceiptLine('${widget.company['name']} · লেজার', center: true),
            ReceiptLine(span, center: true, style: ReceiptStyle.small),
            ReceiptLine.rule(),
            ReceiptLine('প্রারম্ভিক জের', right: tkp(d['opening'])),
            for (final e in rows) ReceiptLine('${dShort(e['date'])} ${_label(e)}', right: amount(e)),
            ReceiptLine.rule(),
            ReceiptLine('দিতে হবে', right: tkp(d['closing']), style: ReceiptStyle.bold),
          ])),
    ]);
  }
}

/// PMExpense — খরচ: today's van expenses; new ones go on a van whose account is being checked.
class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});
  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> with PLoad {
  String _date = todayYmd();
  @override
  String get cacheKey => 'expenses_$_date';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/expenses', query: {'date': _date});

  static const _byCat = {'Fuel': '⛽', 'Food': '🍱', 'Toll & Parking': '🅿', 'Van Repair': '🔧', 'Helper': '💪', 'Mobile / Communication': '📞'};

  @override
  Widget build(BuildContext context) {
    final rows = pl(data?['expenses']), today = _date == todayYmd();
    return PPage(
      title: 'খরচ', sub: today ? 'আজকের খরচ লিখুন' : 'ভ্যানের খরচ',
      loading: data == null, error: err, stale: stale, onRefresh: reload, foot: PBig('+ খরচ যোগ করুন', onTap: _add),
      children: () => [
        PDateBar(date: _date, onChange: (d) {
          _date = d;
          reload(clear: true);
        }),
        PCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(today ? 'আজ মোট খরচ' : 'মোট খরচ', style: hs(13, color: PC.mut)),
            Text(tkp(rows.fold<double>(0, (a, e) => a + num0(e['amount']))), style: nt(32, w: w8, color: PC.red, h: 1.2)),
          ]),
        ),
        if (rows.isEmpty) const PEmpty('এই দিনে কোনো খরচ লেখা হয়নি।') else PRows([
          for (final e in rows)
            PRow(
              lead: PEmoji(_byCat[e['category']] ?? '📦', bg: PC.redSoft), title: '${e['title'] ?? expenseCatBn('${e['category']}')}',
              sub: '${e['dsr']}${'${e['note'] ?? ''}'.isEmpty ? '' : ' · ${e['note']}'}', end: Text(tkp(-num0(e['amount'])), style: nt(15, color: PC.red)),
            ),
        ]),
      ],
    );
  }

  Future<void> _add() {
    final vans = pl(data?['open_trips']), types = pl(data?['types']);
    int? van = vans.length == 1 ? int0(vans.first['id']) : null;
    String? kind = types.isEmpty ? null : '${types.first['key']}';
    final amt = TextEditingController(), place = TextEditingController();
    return pSheet(context, (s, set) {
      if (vans.isEmpty) {
        return const PCol([
          PSheetHead(title: 'খরচ যোগ'),
          PNote('এখন হিসাব জমা দেওয়া কোনো ভ্যান নেই। খরচ ভ্যানের হিসাবের সাথে লেখা হয় — DM হিসাব জমা দিলে এখানে যোগ করতে পারবেন। রাস্তায় থাকলে DM নিজের অ্যাপ থেকে খরচ লিখবেন।'),
        ]);
      }
      return PCol([
        const PSheetHead(title: 'কিসের খরচ?'),
        PPick<String>(cols: 3, items: [for (final t in types) ('${t['key']}', '${expenseEmoji[t['key']] ?? '📦'} ${t['label']}')], value: kind, onTap: (v) => set(() => kind = v)),
        Text('কোন ভ্যানের?', style: hs(13, w: w7)),
        PPick<int>(items: [for (final t in vans) (int0(t['id']), '🚚 ${t['dsr']} · ${dShort(t['date'])}')], value: van, onTap: (v) => set(() => van = v)),
        PMoneyBox(controller: amt, label: 'কত টাকা?', onChanged: (_) => set(() {})),
        PInput(place, 'কোথায়? (ঐচ্ছিক)'),
        PBig('সেভ করুন', onTap: van == null || kind == null || typed(amt.text) <= 0 ? null : () async {
          final r = await pAct(s, () => pSend('POST', '/settlements/$van/expenses', {'type': kind, 'amount': typed(amt.text), 'place': place.text.trim()}));
          if (r == null) return;
          if (s.mounted) Navigator.pop(s);
          reload();
        }),
      ]);
    });
  }
}

/// PMDamage — ড্যামেজ of a day: what came back broken, what the company pays, what is lost.
class DamagePage extends StatefulWidget {
  const DamagePage({super.key});
  @override
  State<DamagePage> createState() => _DamagePageState();
}

class _DamagePageState extends State<DamagePage> with PLoad {
  String _date = todayYmd();
  int _co = 0;
  @override
  String get cacheKey => 'damage_$_date';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/damage', query: {'date': _date});

  @override
  Widget build(BuildContext context) {
    final all = pl(data?['rows']), cos = {for (final r in all) int0(r['company_id']): '${r['company']}'};
    final rows = all.where((r) => _co == 0 || int0(r['company_id']) == _co).toList();
    double sum(String k) => rows.fold(0, (a, r) => a + num0(r[k]));
    final total = sum('amount'), claim = sum('claim');
    return PPage(
      title: 'ড্যামেজ', sub: 'ভ্যান থেকে আসা ভাঙা / নষ্ট মাল',
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      children: () => [
        PDateBar(date: _date, onChange: (d) {
          _date = d;
          _co = 0;
          reload(clear: true);
        }),
        if (cos.length > 1) PPills<int>(items: [(0, 'সব'), for (final e in cos.entries) (e.key, e.value)], value: _co, onTap: (v) => setState(() => _co = v)),
        PCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('মোট ড্যামেজ', style: hs(13, color: PC.mut)),
            Text(tkp(total), style: nt(32, w: w8, color: PC.red, h: 1.2)),
            const Divider(height: 24, color: PC.line),
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('কোম্পানি ফেরত নেবে · ${rows.map((r) => r['retailer_id']).toSet().length} দোকান', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(11.5, color: PC.mut)), Text(tkp(claim), style: nt(16, color: PC.green))])),
              Container(width: 1, height: 36, color: PC.line),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('আমার লোকসান', style: hs(11.5, color: PC.mut)), Text(tkp(total - claim), style: nt(16, color: PC.red))])),
            ]),
          ]),
        ),
        if (rows.isEmpty) const PEmpty('এই দিনে কোনো ড্যামেজ নেই 🎉') else ...[
          const PLabel('কে কী আনল'),
          PRows([
            for (final r in rows)
              PRow(
                lead: PImg(r), title: '${r['name']}', sub: '${r['company']} · ${r['pcs']} পিস${'${r['note'] ?? ''}'.isEmpty ? '' : ' ${r['note']}'} · ${r['dsr']} · ${r['shop']}',
                end: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(tkp(r['amount']), style: nt(14.5, color: PC.red)),
                  const SizedBox(height: 3),
                  num0(r['claim']) > 0 ? const PTag.ok('কোম্পানি নেবে', size: 11) : const PTag.bad('লোকসান', size: 11),
                ]),
              ),
          ]),
          const PHint('ℹ কোম্পানি কেনা দরে ফেরত নেয়। বিক্রির দরের সাথে বাকি তফাতটা লোকসান।'),
        ],
      ],
    );
  }
}
