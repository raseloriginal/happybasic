import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../core/session.dart';
import '../ui/hkit.dart';
import 'pkit.dart';

/// PMReady — রেডি সেল from the godown: shop or home, products, money, invoice.
class ReadyPage extends StatefulWidget {
  const ReadyPage({super.key});
  @override
  State<ReadyPage> createState() => _ReadyPageState();
}

class _ReadyPageState extends State<ReadyPage> with PLoad {
  bool _home = false;
  Map<String, dynamic>? _shop;
  final _qty = <int, int>{};
  final _rate = <int, double>{};
  final _paid = TextEditingController(), _q = TextEditingController();
  bool _typedPaid = false;
  int _co = 0;

  @override
  String get cacheKey => 'ready';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/ready-sell');

  List<Map<String, dynamic>> get _products => pl(data?['products']);
  double _r(Map p) => _rate[int0(p['id'])] ?? num0(p['rate']);
  double _v(Map p) => ((_qty[int0(p['id'])] ?? 0) * _r(p) * 100).round() / 100;
  List<Map<String, dynamic>> get _picked => _products.where((p) => (_qty[int0(p['id'])] ?? 0) > 0).toList();
  double get _total => (_picked.fold<double>(0, (a, p) => a + _v(p)) * 100).round() / 100;
  double get _pay => _home || !_typedPaid ? _total : typed(_paid.text);

  void _change(VoidCallback f) => setState(() {
        f();
        if (!_typedPaid) _paid.text = plain(_total);
      });

  Future<void> _sell() async {
    final lines = [for (final p in _picked) (name: '${p['name']}', qty: qtyOf(p, _qty[int0(p['id'])]), value: _v(p))];
    final shop = _home ? null : _shop, total = _total;
    final r = await pAct(context, () => pSend('POST', '/ready-sell', {
          'retailer_id': shop?['id'], 'customer_name': shop == null ? 'বাসার জন্য' : shop['name'], 'paid': _pay,
          'items': {for (final p in _picked) '${p['id']}': {'pcs': _qty[int0(p['id'])], 'rate': _r(p)}},
        }), quiet: true);
    if (r == null || !mounted) return;
    final sale = pm(r['sale']);
    setState(() {
      _qty.clear();
      _rate.clear();
      _typedPaid = false;
      _paid.text = '';
      if (shop != null) _shop = {...shop, 'due': num0(shop['due']) + num0(sale['due'])};
    });
    reload();
    await _invoice(sale, lines, shop?['name'] ?? 'বাসার জন্য', num0(shop?['due']), total);
  }

  Future<void> _invoice(Map<String, dynamic> sale, List<({String name, String qty, double value})> lines, Object name, double before, double total) {
    final due = num0(sale['due']), home = name == 'বাসার জন্য';
    final me = context.read<AuthState>().name;
    List<ReceiptLine> copy(String which) => [
          ReceiptLine(me, style: ReceiptStyle.title, center: true),
          ReceiptLine('${sale['code']} · ${dateBn(todayYmd())}', center: true),
          ReceiptLine('$which · $name', center: true),
          ReceiptLine.rule(),
          for (final l in lines) ReceiptLine('${l.name} · ${l.qty}', right: tkp(l.value)),
          ReceiptLine.rule(),
          ReceiptLine('মোট বিল', right: tkp(total), style: ReceiptStyle.bold),
          ReceiptLine('জমা দিল', right: tkp(sale['paid'])),
          if (!home) ...[ReceiptLine('এই বিলের বাকি', right: tkp(due)), ReceiptLine('আগের বাকি', right: tkp(before)), ReceiptLine('মোট বাকি এখন', right: tkp(before + due), style: ReceiptStyle.bold)],
        ];
    return pSheet(context, (s, _) => PCol([
          PNote.ok('✓ বিক্রি হয়েছে · ${tkp(total)}', center: false),
          if (due > 0) PNote('বাকি ${tkp(due)} · বাকি খাতায় উঠেছে'),
          Container(
            padding: const EdgeInsets.all(14), decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: PC.line2, width: 1.5)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Expanded(child: Text(me, style: hs(13.5, w: w8))), Text('${sale['code']}', style: hs(11.5, color: PC.faint))]),
              Text('দোকান: $name', style: hs(12, color: PC.faint)),
              const SizedBox(height: 6),
              for (final l in lines) PKv('${l.name} · ${l.qty}', tkp(l.value), size: 12.5, vpad: 4, dashed: true),
              PKv('মোট বিল', tkp(total), bold: true),
              PKv('জমা দিল', tkp(sale['paid']), size: 13, vpad: 2),
              if (!home) ...[
                PKv('এই বিলের বাকি', tkp(due), size: 13, vpad: 2),
                PKv('আগের বাকি', tkp(before), size: 13, vpad: 2),
                PKv('মোট বাকি এখন', tkp(before + due), bold: true, color: PC.red),
              ],
            ]),
          ),
          Row(children: [
            Expanded(child: PBig.soft('＋ নতুন বিক্রি', onTap: () => Navigator.pop(s))),
            const SizedBox(width: 10),
            Expanded(child: PBig('🧾 ইনভয়েস প্রিন্ট', height: 56, size: 15, onTap: () => pPrint(s, [...copy('অফিস কপি'), ReceiptLine(''), ReceiptLine('✂ - - - - - - - - - - - -', center: true), ReceiptLine(''), ...copy('কাস্টমার কপি')]))),
          ]),
        ]));
  }

  Future<void> _pickShop() async {
    final s = await showHSheet<Map<String, dynamic>>(context, builder: (_) => _ShopPicker(first: pl(data?['shops']), markets: [for (final m in (data?['markets'] as List? ?? [])) '$m']));
    if (s != null && mounted) setState(() => _shop = s);
  }

  @override
  Widget build(BuildContext context) {
    final cos = {for (final p in _products) int0(p['company_id']): '${p['company']}'};
    final q = _q.text.trim().toLowerCase();
    // picked products stay on top so the bill is easy to check
    final list = _products.where((p) => (_co == 0 || int0(p['company_id']) == _co) && (q.isEmpty || '${p['name']}'.toLowerCase().contains(q))).toList();
    final total = _total, pay = _pay, due = ((total - pay) * 100).round() / 100, n = _picked.length;
    final bad = pay > total + .004, noShop = !_home && _shop == null;
    return PPage(
      title: 'রেডি সেল', sub: 'গুদাম থেকে সরাসরি বিক্রি',
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      foot: PBig(noShop ? 'আগে দোকান বাছুন' : n == 0 ? 'পণ্য যোগ করুন' : '✓ বিক্রি করুন · ${tkp(total)}', onTap: noShop ? _pickShop : n == 0 || bad ? null : _sell),
      children: () => [
        PSeg(solid: true, items: const ['🏪 দোকানে', '🏠 বাসার জন্য'], index: _home ? 1 : 0, onTap: (i) => _change(() => _home = i == 1)),
        if (!_home)
          PCard(
            onTap: _pickShop,
            child: Row(children: [
              PAvatar(_shop == null ? '?' : ini(_shop!['name']), size: 44, bg: PC.blue),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_shop == null ? 'কোন দোকান?' : '${_shop!['name']}', style: hs(16, w: w7)),
                Text(_shop == null ? 'চাপ দিয়ে দোকান বাছুন' : _shopSub(_shop!), maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(12, color: PC.mut)),
              ])),
              Text(_shop == null ? 'বাছুন ›' : 'বদলান ›', style: hs(13, w: w7, color: PC.blue)),
            ]),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: PC.shadow),
          child: TextField(controller: _q, onChanged: (_) => setState(() {}), style: hs(15), decoration: const InputDecoration(hintText: '🔍 পণ্য খুঁজুন', filled: false, isDense: true, contentPadding: EdgeInsets.zero, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none)),
        ),
        if (cos.length > 1) PPills<int>(items: [(0, 'সব'), for (final e in cos.entries) (e.key, e.value)], value: _co, onTap: (v) => setState(() => _co = v)),
        if (list.isEmpty) const PEmpty('বিক্রির মতো পণ্য নেই।') else PRows([for (final p in list) _row(p)]),
        PCard(child: PCol(gap: 10, [
          PKv('$nটি পণ্য · মোট', tkp(total), size: 18, vpad: 0),
          if (!_home)
            Row(children: [
              Expanded(child: Text('জমা দিল', style: hs(14, w: w7))),
              SizedBox(width: 150, child: PInput(_paid, '৳', number: true, onChanged: (_) => setState(() => _typedPaid = true))),
            ]),
          if (_home) const PNote.ok('🏠 বাসার জন্য · বাকি হয় না', center: false) else if (bad) const PNote.bad('মোট বিলের বেশি জমা হতে পারে না', center: false) else if (due > 0) PNote('বাকি ${tkp(due)} · দোকানের বাকি খাতায় উঠবে') else const PNote.ok('✓ পুরো টাকা জমা', center: false),
        ])),
      ],
    );
  }

  Widget _row(Map<String, dynamic> p) {
    final id = int0(p['id']), have = int0(p['available']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(children: [
        Row(children: [
          PImg(p),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${p['name']}', style: hs(14.5, w: w7)),
            GestureDetector(
              onTap: () async {
                final v = await askNumber(context, '${p['name']} · প্রতি পিস কত?', _r(p), decimal: true);
                if (v != null && v > 0) _change(() => _rate[id] = v.toDouble());
              },
              child: Text.rich(TextSpan(style: hs(11.5, color: PC.mut), children: [
                TextSpan(text: '${tkp(_r(p))}/পিস ✎', style: hs(11.5, w: w7, color: PC.blue)),
                TextSpan(text: ' · 1 ${unitBn('${p['unit_type']}')} = ${bn(p['qty_per_unit'])} · স্টক ${lk(have)}'),
              ])),
            ),
          ])),
          if (_v(p) > 0) Text(tkp(_v(p)), style: nt(14)),
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 50, top: 8),
          child: have <= 0 ? const Align(alignment: Alignment.centerLeft, child: PTag.warn('স্টক নেই')) : PBoxPcs(p: p, pcs: _qty[id] ?? 0, max: have, onChange: (v) => _change(() => _qty[id] = v)),
        ),
      ]),
    );
  }
}

String _shopSub(Map s) => [if (s['owner'] != null) '${s['owner']}', if (s['phone'] != null) '${s['phone']}', if (s['address'] != null) '${s['address']}', if (num0(s['due']) > 0) 'বাকি ${tkp(s['due'])}'].join(' · ');

class _ShopPicker extends StatefulWidget {
  const _ShopPicker({required this.first, required this.markets});
  final List<Map<String, dynamic>> first;
  final List<String> markets;
  @override
  State<_ShopPicker> createState() => _ShopPickerState();
}

class _ShopPickerState extends State<_ShopPicker> {
  late List<Map<String, dynamic>> _list = widget.first;
  bool _new = false, _busy = false;
  Timer? _t;
  int _seq = 0;
  final _q = TextEditingController(), _name = TextEditingController(), _owner = TextEditingController(), _phone = TextEditingController(), _place = TextEditingController();

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _search(String q) {
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 350), () async {
      final n = ++_seq;
      setState(() => _busy = true);
      try {
        final r = await ApiClient.get('/partner/ready-sell/shops', query: {'q': bn(q.trim())});
        if (mounted && n == _seq) setState(() => _list = pl(r['shops']));
      } on ApiException catch (e) {
        if (mounted) pToast(context, e.message, error: true);
      }
      if (mounted && n == _seq) setState(() => _busy = false);
    });
  }

  @override
  Widget build(BuildContext context) => _new
      ? PCol([
          const PSheetHead(title: 'নতুন দোকান'),
          PInput(_name, '🏪 দোকানের নাম *', onChanged: (_) => setState(() {})),
          PInput(_owner, '👤 দোকানদার'),
          PInput(_phone, '📞 ফোন', phone: true),
          Text('📍 কোন মার্কেট?', style: hs(13, w: w7)),
          if (widget.markets.isNotEmpty) PPick<String>(items: [for (final m in widget.markets) (m, m)], value: _place.text, onTap: (v) => setState(() => _place.text = v)),
          PInput(_place, 'মার্কেট / ঠিকানা *', onChanged: (_) => setState(() {})),
          Row(children: [
            SizedBox(width: 110, child: PBig.soft('‹ পেছনে', onTap: () => setState(() => _new = false))),
            const SizedBox(width: 10),
            Expanded(child: PBig('✓ যোগ করে বাছুন', height: 56, size: 15.5, onTap: _name.text.trim().isEmpty || _place.text.trim().isEmpty ? null : () async {
              final r = await pAct(context, () => pSend('POST', '/ready-sell/shops', {'name': _name.text.trim(), 'owner': _owner.text.trim(), 'phone': bn(_phone.text.trim()), 'address': _place.text.trim()}));
              if (r != null && context.mounted) Navigator.pop(context, pm(r['shop']));
            })),
          ]),
        ])
      : PCol([
          const PSheetHead(title: 'দোকান বাছুন'),
          PInput(_q, '🔍 দোকানের নাম বা ফোন', onChanged: _search),
          if (_busy) const LinearProgressIndicator(minHeight: 2, color: PC.blue),
          if (!_busy && _list.isEmpty) PEmpty('“${_q.text}” পাওয়া যায়নি'),
          for (final s in _list)
            POption(
              on: false, onTap: () => Navigator.pop(context, s),
              child: Row(children: [
                PAvatar(ini(s['name']), size: 40, bg: PC.tile, fg: PC.ink),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${s['name']}', style: hs(15, w: w7)), Text(_shopSub(s), style: hs(12, color: PC.mut))])),
              ]),
            ),
          PDashed('＋ নতুন দোকান হিসেবে যোগ করুন', height: 48, onTap: () => setState(() {
                _new = true;
                _name.text = _q.text.trim();
              })),
        ]);
}
