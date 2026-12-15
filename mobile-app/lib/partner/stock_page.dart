import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../ui/hkit.dart';
import 'pkit.dart';
import 'trips_page.dart' show pickProduct;

/// Pieces that count as "running low": under 3 boxes.
bool _low(Map p) => int0(p['stock_pcs']) < int0(p['qty_per_unit']) * 3;

/// PMStock — স্টক: what is in the godown + each product's stock book.
class StockPage extends StatefulWidget {
  const StockPage({super.key});
  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> with PLoad {
  int _co = 0;
  @override
  String get cacheKey => 'products';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/products');

  @override
  Widget build(BuildContext context) {
    final all = pl(data?['products']).where((p) => p['status_key'] == 'active' || int0(p['stock_pcs']) > 0).toList();
    final list = all.where((p) => _co == 0 || int0(p['company_id']) == _co).toList();
    Widget stat(int flex, String l, String v, {Color bg = Colors.white, Color fg = PC.ink, double size = 22}) => Expanded(
          flex: flex,
          child: Container(
            height: 70, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22), boxShadow: bg == Colors.white ? PC.shadow : null),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l, style: hs(12, color: fg == PC.ink ? PC.mut : fg)),
              Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(v, style: nt(size, color: fg, w: w8)))),
            ]),
          ),
        );
    return PPage(
      title: 'স্টক', sub: 'গুদামে কত আছে', nav: 0,
      trailing: PHeadBtn('+ মাল এসেছে', onTap: () async {
        await pPush(context, const LotsPage(open: true));
        reload();
      }),
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      children: () => [
        Row(children: [
          stat(10, 'মোট পণ্য', '${list.length}'),
          const SizedBox(width: 8),
          stat(10, 'কমে গেছে', '${list.where(_low).length}', bg: PC.amberSoft, fg: PC.amber),
          const SizedBox(width: 8),
          stat(14, 'মালের দাম', tkp(list.fold<double>(0, (a, p) => a + int0(p['stock_pcs']) * num0(p['company_price_pc'])).roundToDouble()), size: 20),
        ]),
        PPills<int>(items: [(0, 'সব'), for (final c in pl(data?['companies'])) (int0(c['id']), '${c['name']}')], value: _co, onTap: (v) => setState(() => _co = v)),
        if (list.isEmpty) const PEmpty('কোনো পণ্য নেই।') else PRows([
          for (final p in list)
            PRow(
              lead: PImg(p, size: 42), title: '${p['name']}', sub: '${p['company']} · 1 ${unitBn('${p['unit_type']}')} = ${p['qty_per_unit']}', chevron: true, onTap: () => _book(p),
              end: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(qtyOf(p, p['stock_pcs']), style: nt(14)),
                const SizedBox(height: 3),
                _low(p) ? const PTag.warn('⚠ কমে গেছে', size: 11) : const PTag.ok('✓ আছে', size: 11),
              ]),
            ),
        ]),
      ],
    );
  }

  Future<void> _book(Map<String, dynamic> p) async {
    final r = await pAct(context, () => ApiClient.get('/partner/products/${p['id']}/stock'), quiet: true);
    if (r == null || !mounted) return;
    // one line per day; "bal" = balance after the day's last movement (rows are newest first)
    final days = <String, Map<String, int>>{};
    for (final e in pl(r['rows'])) {
      final d = days.putIfAbsent('${e['date']}', () => {'in': 0, 'out': 0, 'rs': 0, 'ret': 0, 'dmg': 0, 'bal': int0(e['bal'])});
      for (final k in ['in', 'out', 'rs', 'ret', 'dmg']) {
        d[k] = d[k]! + int0(e[k]);
      }
    }
    await pSheet(context, (s, _) {
      Widget cell(String t, {Color c = PC.ink, int flex = 10, bool end = false, bool head = false}) => Expanded(
          flex: flex, child: FittedBox(fit: BoxFit.scaleDown, alignment: end ? Alignment.centerRight : Alignment.centerLeft, child: Text(t, style: head ? hs(10.5, w: w7, color: PC.faint) : nt(12.5, color: c, w: w6))));
      String v(int n) => n == 0 ? '—' : lk(n);
      return PCol([
        PSheetHead(lead: PImg(p, size: 46), title: '${p['name']}', sub: 'পণ্যের স্টক খাতা · এখন ${qtyOf(p, p['stock_pcs'])}'),
        Row(children: [cell('তারিখ', flex: 13, head: true), for (final h in ['এলো', 'গেল', 'রেডি', 'ফেরত', 'ড্যামেজ']) cell(h, head: true), cell('রইলো', flex: 12, end: true, head: true)]),
        if (days.isEmpty) const PEmpty('এখনো কোনো মাল আসা-যাওয়া হয়নি।'),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            for (final e in days.entries)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 9), decoration: const BoxDecoration(border: Border(top: BorderSide(color: PC.line))),
                child: Row(children: [
                  Expanded(flex: 13, child: Text(dShort(e.key), style: hs(12, color: PC.mut))),
                  cell(v(e.value['in']!), c: PC.green), cell(v(e.value['out']!), c: PC.red), cell(v(e.value['rs']!), c: const Color(0xFFD97706)), cell(v(e.value['ret']!), c: PC.blue), cell(v(e.value['dmg']!), c: PC.red),
                  cell(lk(e.value['bal']), flex: 12, end: true),
                ]),
              ),
          ]),
        ),
        const PNote.plain('রইলো = আগের দিন + এলো − গেল − রেডি সেল + ফেরত · হিসাব পিসে। ড্যামেজ শুধু দেখার জন্য, ভাঙা মাল বিক্রির স্টকে ঢোকে না।'),
      ]);
    });
  }
}

/// PMProducts — পণ্য ও দাম: price, profit, on / off, new product.
class ProductsPage extends StatefulWidget {
  const ProductsPage({super.key});
  @override
  State<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<ProductsPage> with PLoad {
  int _co = 0;
  final _q = TextEditingController();
  @override
  String get cacheKey => 'products';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/products');

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim().toLowerCase();
    final list = pl(data?['products']).where((p) => (_co == 0 || int0(p['company_id']) == _co) && (q.isEmpty || '${p['name']}'.toLowerCase().contains(q))).toList();
    return PPage(
      title: 'পণ্য ও দাম', sub: 'দাম · লাভ · চালু / বন্ধ', trailing: PHeadBtn('＋ নতুন পণ্য', onTap: _new),
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      children: () => [
        Container(
          height: 50, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 16), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: PC.shadow),
          child: Row(children: [
            const Text('🔍', style: TextStyle(fontSize: 17)),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: _q, onChanged: (_) => setState(() {}), style: hs(15), decoration: const InputDecoration(hintText: 'পণ্য খুঁজুন', filled: false, isDense: true, contentPadding: EdgeInsets.zero, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none))),
          ]),
        ),
        PPills<int>(items: [(0, 'সব'), for (final c in pl(data?['companies'])) (int0(c['id']), '${c['name']}')], value: _co, onTap: (v) => setState(() => _co = v)),
        if (list.isEmpty) const PEmpty('কোনো পণ্য পাওয়া যায়নি।') else PRows([for (final p in list) _row(p)]),
        const PHint('ℹ বন্ধ করা পণ্য SR-এর অর্ডার তালিকায় দেখাবে না · স্টক বাড়ে লট (মাল আসা) থেকে'),
      ],
    );
  }

  Widget _row(Map<String, dynamic> p) {
    final on = p['status_key'] == 'active', buy = num0(p['company_price_pc']), sell = num0(p['dealer_price_pc']), profit = sell - buy;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque, onTap: () => _price(p),
            child: Opacity(
              opacity: on ? 1 : .45,
              child: Row(children: [
                PImg(p),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${p['name']}', style: hs(14.5, w: w7)),
                  if (buy <= 0 && sell <= 0)
                    Text('এখনো দাম নেই · লট আনলে কেনা দর বসবে', style: hs(12, color: PC.amber))
                  else
                    Text.rich(TextSpan(style: hs(12, color: PC.mut), children: [
                      TextSpan(text: 'কেনা ${tkp(buy)} · বিক্রি '),
                      TextSpan(text: tkp(sell), style: nt(12)),
                      if (p['mrp'] != null) TextSpan(text: ' · MRP ${tkp(p['mrp'])}'),
                      const TextSpan(text: ' · '),
                      TextSpan(text: 'লাভ ${tkp(profit)}', style: hs(12, w: w7, color: profit >= 0 ? PC.green : PC.red)),
                    ])),
                ])),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 10),
        PSwitch(on, label: '${p['name']}', onTap: () => act(() => pSend('POST', '/products/${p['id']}/toggle'))),
      ]),
    );
  }

  Map<String, dynamic> _payload(Map p, {required num sellPc, num? mrp}) => {
        'name': p['name'], 'company_id': p['company_id'], 'category_id': p['category_id'], 'unit_type': p['unit_type'], 'quantity_per_unit': p['qty_per_unit'],
        'price_mode': 'price', 'sell_price_unit': ((sellPc * int0(p['qty_per_unit'])) * 100).round() / 100, 'mrp': mrp == null || mrp <= 0 ? null : mrp, 'status': 'active',
      };

  Future<void> _price(Map<String, dynamic> p) {
    final buy = num0(p['company_price_pc']);
    final sell = TextEditingController(text: plain(num0(p['dealer_price_pc']))), mrp = TextEditingController(text: p['mrp'] == null ? '' : plain(num0(p['mrp'])));
    return pSheet(context, (s, set) {
      final v = typed(sell.text), profit = ((v - buy) * 100).round() / 100;
      return PCol([
        PSheetHead(lead: PImg(p, size: 46), title: '${p['name']}', sub: 'কেনা দাম ${tkp(buy)} · প্রতি পিস'),
        PMoneyBox(controller: sell, label: 'বিক্রির দাম (প্রতি পিস)', onChanged: (_) => set(() {})),
        if (int0(p['qty_per_unit']) > 1) PNote.plain('1 ${unitBn('${p['unit_type']}')} (${p['qty_per_unit']} পিস) = ${tkp(v * int0(p['qty_per_unit']))}', center: true),
        profit >= 0 ? PNote.ok('প্রতি পিসে লাভ ${tkp(profit)}') : const PNote.bad('⚠ কেনা দামের চেয়ে কম!'),
        PInput(mrp, 'MRP (প্রতি পিস)', number: true),
        PBig('দাম সেভ করুন', onTap: v <= 0 ? null : () async {
          final r = await pAct(s, () => pSend('POST', '/products/${p['id']}', _payload(p, sellPc: v, mrp: typed(mrp.text))..['status'] = p['status_key']), ok: 'দাম আপডেট হলো');
          if (r == null) return;
          if (s.mounted) Navigator.pop(s);
          reload();
        }),
      ]);
    });
  }

  Future<void> _new() {
    final name = TextEditingController(), qty = TextEditingController(), sell = TextEditingController(), mrp = TextEditingController();
    final cos = pl(data?['companies']), cats = pl(data?['categories']);
    int? co = cos.length == 1 ? int0(cos.first['id']) : null, cat;
    var unit = 'Carton';
    return pSheet(context, (s, set) {
      final ok = name.text.trim().isNotEmpty && co != null && cat != null && typed(qty.text) >= 1 && typed(sell.text) > 0;
      Text h(String t) => Text(t, style: hs(13, w: w7));
      return PCol([
        const PSheetHead(title: 'নতুন পণ্য যোগ', sub: 'কেনা দর পরে লট (মাল আসা) থেকে বসবে'),
        PInput(name, 'পণ্যের নাম *', onChanged: (_) => set(() {})),
        h('কোম্পানি'),
        PPick<int>(items: [for (final c in cos) (int0(c['id']), '${c['name']}')], value: co, onTap: (v) => set(() => co = v)),
        h('ক্যাটাগরি'),
        PPick<int>(items: [for (final c in cats) (int0(c['id']), '${c['name']}')], value: cat, onTap: (v) => set(() => cat = v)),
        h('ইউনিট'),
        PPick<String>(items: [for (final u in (data?['unit_types'] as List? ?? [])) ('$u', unitBn('$u'))], value: unit, onTap: (v) => set(() => unit = v)),
        PInput(qty, '1 ${unitBn(unit)}-এ কত পিস *', number: true, onChanged: (_) => set(() {})),
        Row(children: [
          Expanded(child: PInput(sell, 'বিক্রি দর (পিস) *', number: true, onChanged: (_) => set(() {}))),
          const SizedBox(width: 8),
          Expanded(child: PInput(mrp, 'MRP (পিস)', number: true)),
        ]),
        PBig('পণ্য যোগ করুন', onTap: !ok ? null : () async {
          final p = {'name': name.text.trim(), 'company_id': co, 'category_id': cat, 'unit_type': unit, 'qty_per_unit': typed(qty.text).round()};
          final r = await pAct(s, () => pSend('POST', '/products', _payload(p, sellPc: typed(sell.text), mrp: typed(mrp.text))), ok: '${name.text.trim()} যোগ হলো');
          if (r == null) return;
          if (s.mounted) Navigator.pop(s);
          reload();
        }),
      ]);
    });
  }
}

/// PMLots — লট: goods received from the companies.
class LotsPage extends StatefulWidget {
  const LotsPage({super.key, this.open = false});
  /// Opens the "new lot" sheet as soon as the page is loaded.
  final bool open;
  @override
  State<LotsPage> createState() => _LotsPageState();
}

class _LotsPageState extends State<LotsPage> with PLoad {
  int? _openLot;
  late bool _auto = widget.open;
  @override
  String get cacheKey => 'lots';
  @override
  Future<Map<String, dynamic>> fetch() async {
    final r = await ApiClient.get('/partner/lots');
    if (_auto) {
      _auto = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _new();
      });
    }
    return r;
  }

  Future<void> _new() async {
    final r = await pAct(context, () => ApiClient.get('/partner/products'), quiet: true);
    if (r == null || !mounted) return;
    final ok = await showHSheet<bool>(context, builder: (_) => _NewLot(companies: pl(data?['companies']), products: pl(r['products']).where((p) => p['status_key'] == 'active').toList()));
    if (ok == true) reload();
  }

  static const _from = {'company': 'কোম্পানি', 'dealer': 'ডিলার', 'hub': 'হাব'};

  @override
  Widget build(BuildContext context) {
    final lots = pl(data?['lots']);
    return PPage(
      title: 'লট', sub: 'কোম্পানি থেকে মাল আসা',
      loading: data == null, error: err, stale: stale, onRefresh: reload, foot: PBig('+ নতুন লট (মাল এসেছে)', onTap: _new),
      children: () => [
        if (lots.isEmpty) const PEmpty('এখনো কোনো লট আসেনি।'),
        for (final l in lots) _lot(l),
      ],
    );
  }

  Widget _lot(Map<String, dynamic> l) {
    final id = int0(l['id']), on = _openLot == id, short = int0(l['short_pcs']) > 0;
    final photo = ApiClient.asset(l['challan_photo']);
    return PCard(
      onTap: () => setState(() => _openLot = on ? null : id),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const PEmoji('📦', size: 42),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${l['company']}', style: hs(15, w: w7)),
            Text('${l['code']} · ${dayName('${l['date']}')} · ${_from[l['source']] ?? ''}', style: hs(12, color: PC.mut)),
          ])),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(tkp(l['total_value']), style: nt(15)), const SizedBox(height: 3), short ? const PTag.warn('⚠ কম এসেছে', size: 11) : const PTag.ok('✓ মিলেছে', size: 11)]),
        ]),
        if (on) ...[
          const SizedBox(height: 12),
          for (final i in pl(l['rows']))
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9), decoration: const BoxDecoration(border: Border(top: BorderSide(color: PC.line))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${i['product']}', style: hs(13.5, w: w7)),
                Row(children: [
                  Expanded(child: Text('চালানে ${qtyOf(i, i['invoice_pcs'])}', style: hs(12, color: PC.mut))),
                  Text('পেলাম ${qtyOf(i, i['pcs'])}', style: hs(12.5, w: w7, color: int0(i['pcs']) < int0(i['invoice_pcs']) ? PC.red : PC.green)),
                ]),
                Text('${i['batch_no'] == null ? '' : 'ব্যাচ ${i['batch_no']} · '}মেয়াদ ${dateBn('${i['expire_date']}')} · দর ${tkp(i['company_price'])} · এখন আছে ${bn(i['remaining_pcs'])} পিস', style: hs(11, color: PC.faint)),
              ]),
            ),
          Text([if (l['challan_no'] != null) 'চালান ${l['challan_no']}', if (l['vehicle'] != null) 'গাড়ি ${l['vehicle']}', if (l['received_by'] != null) 'গ্রহণ ${l['received_by']}'].join(' · '), style: hs(11.5, color: PC.mut)),
          if (photo != null)
            Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => showDialog<void>(context: context, builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(photo)))), child: const Text('📷 চালানের ছবি দেখুন'))),
        ],
      ]),
    );
  }
}

class _LotRow {
  _LotRow(this.p) : price = TextEditingController(text: num0(p['company_price_pc']) > 0 ? plain(num0(p['company_price_pc'])) : '');
  final Map<String, dynamic> p;
  int invoice = 0;
  int? got; // null = same as the invoice
  String? expire;
  final batch = TextEditingController();
  final TextEditingController price;
  int get pcs => got ?? invoice;
  bool get ok => pcs > 0 && expire != null && typed(price.text) > 0;
}

class _NewLot extends StatefulWidget {
  const _NewLot({required this.companies, required this.products});
  final List<Map<String, dynamic>> companies, products;
  @override
  State<_NewLot> createState() => _NewLotState();
}

class _NewLotState extends State<_NewLot> {
  late int? _co = widget.companies.length == 1 ? int0(widget.companies.first['id']) : null;
  String _src = 'company';
  String _date = todayYmd();
  final _rows = <_LotRow>[];
  final _challan = TextEditingController(), _car = TextEditingController(), _by = TextEditingController();
  List<int>? _photo;

  double get _total => _rows.fold(0, (a, r) => a + r.pcs * typed(r.price.text));

  Future<void> _add() async {
    final have = _rows.map((r) => r.p['id']).toSet();
    final p = await pickProduct(context, widget.products.where((p) => int0(p['company_id']) == _co && !have.contains(p['id'])).toList(), title: 'কোন পণ্য এসেছে?');
    if (p != null && mounted) setState(() => _rows.add(_LotRow(p)));
  }

  Future<void> _save() async {
    final bad = _rows.where((r) => !r.ok).firstOrNull;
    if (bad != null) return pToast(context, '${bad.p['name']}: পরিমাণ, কেনা দর ও মেয়াদ দিন।', error: true);
    final f = <String, String>{'company_id': '$_co', 'source': _src, 'lot_date': _date, 'challan_no': _challan.text.trim(), 'vehicle': _car.text.trim(), 'received_by': _by.text.trim()};
    for (var i = 0; i < _rows.length; i++) {
      final r = _rows[i];
      f['items[$i][product_id]'] = '${r.p['id']}';
      f['items[$i][pcs]'] = '${r.pcs}';
      f['items[$i][invoice_pcs]'] = '${r.invoice > 0 ? r.invoice : r.pcs}';
      f['items[$i][batch_no]'] = r.batch.text.trim();
      f['items[$i][price_pc]'] = '${typed(r.price.text)}';
      f['items[$i][expire_date]'] = r.expire!;
    }
    final r = await pAct(context, () => pForm('/lots', f, fileField: _photo == null ? null : 'challan_photo', bytes: _photo, filename: 'challan.jpg'));
    if (r != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => PCol([
        PSheetHead(title: 'নতুন লট', sub: 'মাল এসেছে ${dayName(_date)}'),
        PPick<int>(items: [for (final c in widget.companies) (int0(c['id']), '${c['name']}')], value: _co, onTap: (v) => setState(() {
              if (_co != v) _rows.clear();
              _co = v;
            })),
        Text('মাল কোথা থেকে এলো?', style: hs(13, w: w7)),
        PPick<String>(cols: 3, items: const [('company', '🏭 কোম্পানি'), ('dealer', '🏪 ডিলার'), ('hub', '🏢 হাব')], value: _src, onTap: (v) => setState(() => _src = v)),
        Row(children: [
          Expanded(child: PInput(_challan, 'চালান নম্বর', height: 44)),
          const SizedBox(width: 8),
          Expanded(child: PInput(_car, 'গাড়ি / ড্রাইভার', height: 44)),
        ]),
        Row(children: [
          Expanded(child: PInput(_by, 'গ্রহণ করছেন', height: 44)),
          const SizedBox(width: 8),
          Expanded(child: PBig.line('📅 ${dShort(_date)}', height: 46, size: 13.5, onTap: () async {
            final d = await pickDate(context, _date);
            if (d != null && mounted) setState(() => _date = d);
          })),
        ]),
        Text('চালানে কত · গুনে কত পেলেন', style: hs(13, w: w7)),
        for (final r in _rows) _item(r),
        PDashed(_co == null ? 'আগে কোম্পানি বাছুন' : '＋ পণ্য যোগ করুন', height: 44, onTap: _co == null ? null : _add),
        PDashed(_photo == null ? '📷 চালানের ছবি তুলুন' : '✓ ছবি নেওয়া হয়েছে · আবার তুলুন', height: 48, onTap: () async {
          final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 80);
          final b = await x?.readAsBytes();
          if (b != null && mounted) setState(() => _photo = b);
        }),
        PBig(_rows.isEmpty ? 'পণ্য যোগ করুন' : 'গ্রহণ করুন · ${tkp(_total)}', onTap: _rows.isEmpty ? null : _save),
      ]);

  Widget _item(_LotRow r) => Container(
        padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: PC.tile, borderRadius: BorderRadius.circular(14)),
        child: PCol(gap: 8, [
          Row(children: [
            PImg(r.p, size: 34),
            const SizedBox(width: 10),
            Expanded(child: Text('${r.p['name']}', style: hs(14, w: w7))),
            GestureDetector(onTap: () => setState(() => _rows.remove(r)), child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.close, size: 18, color: PC.faint))),
          ]),
          Text('চালানে', style: hs(11.5, color: PC.mut)),
          PBoxPcs(bg: Colors.white, p: r.p, pcs: r.invoice, onChange: (v) => setState(() => r.invoice = v)),
          Row(children: [
            Expanded(child: Text('গুনে পেলাম', style: hs(11.5, color: PC.mut))),
            if (r.pcs < r.invoice) PTag.bad('${qtyOf(r.p, r.invoice - r.pcs)} কম', size: 11) else if (r.pcs > r.invoice) PTag('${qtyOf(r.p, r.pcs - r.invoice)} বেশি', size: 11),
          ]),
          PBoxPcs(bg: Colors.white, p: r.p, pcs: r.pcs, onChange: (v) => setState(() => r.got = v)),
          Row(children: [
            Expanded(child: PInput(r.price, 'কেনা দর (পিস) *', number: true, height: 42, onChanged: (_) => setState(() {}))),
            const SizedBox(width: 8),
            Expanded(child: PInput(r.batch, 'ব্যাচ', height: 42)),
          ]),
          PBig.line(r.expire == null ? '📅 মেয়াদ শেষের তারিখ দিন *' : 'মেয়াদ ${dateBn(r.expire)}', height: 42, size: 13, fg: r.expire == null ? PC.amber : PC.ink, onTap: () async {
            final d = await pickDate(context, r.expire ?? addDays(todayYmd(), 180), last: addDays(todayYmd(), 3650));
            if (d != null && mounted) setState(() => r.expire = d);
          }),
        ]),
      );
}
