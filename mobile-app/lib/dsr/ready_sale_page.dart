import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../core/tracker.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

/// DMReady — sell van stock on the spot at the loaded price (the DSR cannot change it):
/// pick a shop (or add a new one), tap products to set cartons + loose pieces, sell.
class ReadySalePage extends StatefulWidget {
  const ReadySalePage({super.key, required this.vanStock, this.shop});
  final List<Map<String, dynamic>> vanStock;
  /// Pre-selected shop (opened from a stop's delivery sheet): {id, name, ...}.
  final Map<String, dynamic>? shop;
  @override
  State<ReadySalePage> createState() => _ReadySalePageState();
}

class _ReadySalePageState extends State<ReadySalePage> {
  String? _opId;
  bool _newShop = false;
  Map<String, dynamic>? _shop;
  List<Map<String, dynamic>> _directory = [];
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  double? _lat, _lng;
  final Map<int, int> _q = {};

  @override
  void initState() {
    super.initState();
    _shop = widget.shop;
    _loadDirectory();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _loadDirectory() async {
    try {
      final l = await loadCached('dsr_retailers', () => ApiClient.get('/dsr/retailers'));
      if (mounted) setState(() => _directory = (l.data['retailers'] as List).map(_m).toList());
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _stock => widget.vanStock.where((p) => int0(p['available_pcs']) > 0).toList();
  int _qpu(Map<String, dynamic> p) => int0(p['qty_per_unit']) < 1 ? 1 : int0(p['qty_per_unit']);
  String _fq(Map<String, dynamic> p, int pcs) => qtyBn(pcs, _qpu(p), unitBn('${p['unit_type'] ?? ''}'));
  double get _total => _stock.fold(0.0, (a, p) => a + (_q[int0(p['id'])] ?? 0) * num0(p['base_rate']));
  int get _count => _q.values.where((v) => v > 0).length;
  bool get _hasShop => _newShop ? _name.text.trim().isNotEmpty : _shop != null;
  String get _shopName => _newShop ? (_name.text.trim().isEmpty ? 'নতুন দোকান' : _name.text.trim()) : (_shop == null ? 'দোকান বাছুন' : '${_shop!['name']}');

  Future<void> _locate() async {
    final p = await Tracker.currentOnce();
    if (!mounted) return;
    setState(() {
      _lat = p?.latitude;
      _lng = p?.longitude;
    });
    if (p == null) toast(context, 'লোকেশন পাওয়া যায়নি।', error: true);
  }

  Future<void> _pickShop() async {
    final picked = await showHSheet<Map<String, dynamic>>(context, scroll: false, builder: (c) => _ShopPicker(directory: _directory, current: _shop));
    if (picked == null || !mounted) return;
    setState(() {
      if (picked['new'] == true) {
        _newShop = true;
        _shop = null;
      } else {
        _newShop = false;
        _shop = picked;
      }
    });
  }

  Future<void> _edit(Map<String, dynamic> p) async {
    final id = int0(p['id']), max = int0(p['available_pcs']), k = _qpu(p);
    final unit = unitBn('${p['unit_type'] ?? ''}');
    var n = _q[id] ?? 0;
    final ok = await showHSheet<bool>(context, builder: (c) => StatefulBuilder(builder: (c, set) {
      void step(int d) {
        HapticFeedback.selectionClick();
        set(() => n = (n + d).clamp(0, max));
      }

      Widget b(String t, bool plus, VoidCallback on) => GestureDetector(
            onTap: on,
            child: Container(
              width: 46, height: 46, alignment: Alignment.center,
              decoration: BoxDecoration(color: plus ? HC.sky : Colors.white, borderRadius: BorderRadius.circular(14),
                  border: plus ? null : Border.all(color: const Color(0xFFDDE5F7), width: 1.5)),
              child: Text(t, style: hs(22, w: w7, color: plus ? Colors.white : HC.sky, h: 1)),
            ),
          );
      Widget row(String label, String? sub, int v, int d) => Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: hs(16, w: w7)),
                if (sub != null) Text(sub, style: hs(12, color: const Color(0xFF6B7486), num: true)),
              ])),
              b('−', false, () => step(-d)),
              SizedBox(width: 44, child: Text(bn(v), textAlign: TextAlign.center, style: hs(24, w: w8, num: true))),
              b('+', true, () => step(d)),
            ]),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          _tile('${p['name']}', 56),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(17, w: w8)),
            Text('ভ্যানে আছে ${_fq(p, max)} · ${tk(p['base_rate'])}/পিস', style: hs(12.5, color: const Color(0xFF6B7486), num: true)),
          ])),
        ]),
        gap16,
        if (k > 1 && max >= k) ...[row(unit, '${bn(1)} = ${bn(k)} পিস', n ~/ k, k), gap12],
        row(k > 1 ? 'খোলা পিস' : 'পিস', null, k > 1 ? n % k : n, 1),
        if (n >= max) ...[
          gap12,
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFFFFF4E5), borderRadius: BorderRadius.circular(999)),
              child: Text('ভ্যানে এর বেশি নেই', style: hs(12.5, w: w7, color: const Color(0xFFB45309))),
            ),
          ),
        ],
        gap16,
        HBtn('ঠিক আছে · ${_fq(p, n)} · ${tk(n * num0(p['base_rate']))}', kind: HBtnKind.sky, height: 56, radius: 18, onTap: () => Navigator.pop(c, true)),
      ]);
    }));
    if (ok == true && mounted) setState(() => n > 0 ? _q[id] = n : _q.remove(id));
  }

  Future<void> _save() async {
    if (!_hasShop) {
      if (_newShop) return toast(context, 'দোকানের নাম দিন।', error: true);
      return _pickShop();
    }
    final items = [
      for (final p in _stock)
        if ((_q[int0(p['id'])] ?? 0) > 0) {'product_id': int0(p['id']), 'pcs': _q[int0(p['id'])]}
    ];
    if (items.isEmpty) return toast(context, 'কমপক্ষে একটি পণ্য দিন।', error: true);
    final Map<String, dynamic> body;
    if (_newShop) {
      if (_lat == null) return toast(context, 'দোকানের লোকেশন নিন।', error: true);
      body = {'mode': 'new', 'name': _name.text.trim(), 'phone': _phone.text.trim(), 'address': _address.text.trim(), 'lat': _lat, 'lng': _lng, 'items': items};
    } else {
      body = {'mode': 'existing', 'retailer_id': int0(_shop!['id']), 'items': items};
    }
    final total = _total;
    // Online only: a sale parked on the phone would leave the van stock wrong and could sell the same goods twice.
    // The same op id is reused on a retry, so a sale that reached the server before the network dropped is not made twice.
    _opId ??= ApiClient.newOpId();
    final data = await busy(context, () async {
      try {
        return await ApiClient.send('POST', '/dsr/ready-sales', body: body, opId: _opId);
      } on ApiException catch (e) {
        if (e.network) throw ApiException('ইন্টারনেট নেই, তাই রেডি সেল হয়নি। নেট এলে আবার "বিক্রি করুন" চাপুন।', network: true);
        rethrow;
      }
    });
    if (data == null || !mounted) return;
    _opId = null;
    HapticFeedback.heavyImpact();
    final receipt = data['receipt'] == null ? null : _m(data['receipt']);
    toast(context, '$_shopName-এ ${tk(total)} রেডি সেল হয়েছে');
    if (receipt != null && mounted) {
      final print = await confirm(context, 'রসিদ প্রিন্ট করবেন?', yes: 'প্রিন্ট');
      if (print && mounted) {
        final err = await busy(context, () => PrinterService.print(_receiptLines(receipt)));
        if (mounted && err != null) toast(context, err, error: true);
      }
    }
    if (mounted) Navigator.pop(context, true);
  }

  List<ReceiptLine> _receiptLines(Map<String, dynamic> r) => [
        ReceiptLine('Happy', style: ReceiptStyle.title, center: true),
        ReceiptLine('রেডি সেল', center: true),
        ReceiptLine.rule(),
        ReceiptLine('${r['retailer']}', style: ReceiptStyle.bold),
        ReceiptLine(dateBn(todayYmd()), style: ReceiptStyle.small),
        ReceiptLine.rule(),
        for (final it in (r['items'] as List? ?? []).map(_m)) ...[
          ReceiptLine('${it['name']}'),
          ReceiptLine('  ${bn(it['pcs'] ?? it['qty'])} × ${num2(it['rate'] ?? it['base_rate'])}', right: money(it['amount'] ?? it['total']), style: ReceiptStyle.small),
        ],
        ReceiptLine.rule(),
        ReceiptLine('মোট', right: money(r['total']), style: ReceiptStyle.bold),
        ReceiptLine.rule(),
        ReceiptLine('ধন্যবাদ', center: true),
      ];

  static Widget _tile(String name, double size) {
    const tints = [(Color(0xFFFBEEDD), Color(0xFFD9480F)), (Color(0xFFE8F1FD), Color(0xFF1E6FD9)), (Color(0xFFFFF6DB), Color(0xFFA35A00)), (Color(0xFFE3F5EA), Color(0xFF15803D))];
    final t = tints[name.runes.fold<int>(7, (a, r) => (a * 31 + r) & 0x7fffffff) % tints.length];
    return Container(
      width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(color: t.$1, borderRadius: BorderRadius.circular(size * .32)),
      child: Text(String.fromCharCodes(name.trim().runes.take(1)), style: hs(size * .4, w: w8, color: t.$2, h: 1)),
    );
  }

  Widget _field(TextEditingController c, String hint, {TextInputType? type}) => TextField(
        controller: c, keyboardType: type, onChanged: (_) => setState(() {}), style: hs(14.5),
        decoration: InputDecoration(
          hintText: hint, hintStyle: hs(14, color: HC.faint), filled: true, fillColor: Colors.white, isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: HC.line)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: HC.line)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final has = _hasShop;
    final count = _count;
    final ready = has && count > 0;
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: Stack(children: [
          ListView(padding: EdgeInsets.fromLTRB(18, top + 14, 18, count > 0 ? 170 : 30), children: [
            SkyBox(
              height: 170,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Semantics(
                    button: true, label: 'ফিরে যান',
                    child: GestureDetector(
                      onTap: () => Navigator.maybePop(context),
                      child: Container(width: 44, height: 44, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x26FFFFFF)),
                          child: const Center(child: Svg('<path d="M15 5l-7 7 7 7"/>', size: 20, color: Colors.white, stroke: 2))),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('রেডি সেল', style: hs(20, w: w8, color: Colors.white)),
                    Text('ভ্যানের মাল · নির্ধারিত দামে বিক্রি', style: hs(12.5, color: HC.onSky)),
                  ])),
                  Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFFFD27A), borderRadius: BorderRadius.circular(14)),
                      child: const Center(child: Icon(Icons.bolt_rounded, size: 24, color: HC.ink))),
                ]),
                gap12,
                GestureDetector(
                  onTap: _pickShop,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
                        boxShadow: const [BoxShadow(color: Color(0x660A1640), blurRadius: 30, offset: Offset(0, 14), spreadRadius: -16)]),
                    child: Row(children: [
                      Container(
                        width: 44, height: 44, alignment: Alignment.center,
                        decoration: BoxDecoration(color: has ? HC.sky : HC.redSoft2, borderRadius: BorderRadius.circular(14)),
                        child: Text(has ? String.fromCharCodes(_shopName.runes.take(1)) : '?', style: hs(18, w: w8, color: has ? Colors.white : HC.red2, h: 1)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_newShop ? 'নতুন দোকান · ক্যাশ বিক্রি' : 'কোন দোকানে বিক্রি?', style: hs(12, color: const Color(0xFF6B7486))),
                        Text(_shopName, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(16, w: w7, color: has ? HC.ink : HC.red2)),
                      ])),
                      Container(
                        height: 32, padding: const EdgeInsets.symmetric(horizontal: 12), alignment: Alignment.center,
                        decoration: BoxDecoration(color: HC.soft, borderRadius: BorderRadius.circular(999)),
                        child: Text('বদলান', style: hs(12.5, w: w7, color: HC.sky)),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
            if (_newShop) ...[
              gap12,
              _field(_name, 'দোকানের নাম *'),
              gap8,
              _field(_phone, 'মোবাইল (ঐচ্ছিক)', type: TextInputType.phone),
              gap8,
              _field(_address, 'ঠিকানা (ঐচ্ছিক)'),
              gap8,
              GestureDetector(
                onTap: _locate,
                child: Container(
                  height: 48, padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: _lat == null ? Colors.white : const Color(0xFFE3F5EA), borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _lat == null ? HC.line2 : const Color(0xFFA7DDBE), width: 1.5)),
                  child: Row(children: [
                    Svg('<path d="M12 21s7-6.2 7-12a7 7 0 0 0-14 0c0 5.8 7 12 7 12z"/><circle cx="12" cy="9" r="2.5"/>', size: 18, color: _lat == null ? HC.sky : HC.green, stroke: 2),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_lat == null ? 'দোকানের লোকেশন নিন' : '✓ লোকেশন নেওয়া হয়েছে', style: hs(14, w: w7, color: _lat == null ? HC.sky : HC.green))),
                  ]),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
              child: Text('ভ্যানে যা আছে · চাপ দিয়ে যোগ করুন', style: hs(13, w: w7, color: const Color(0xFF8A93A6))),
            ),
            if (_stock.isEmpty) const HEmpty('ভ্যানে বিক্রির মতো মাল নেই'),
            for (final p in _stock) ...[_row(p), gap8],
          ]),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 380), curve: Curves.easeOutBack,
            left: 0, right: 0, bottom: count > 0 ? 0 : -200,
            child: Container(
              padding: EdgeInsets.fromLTRB(18, 14, 18, 14 + MediaQuery.of(context).padding.bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [BoxShadow(color: Color(0x330A1640), blurRadius: 30, offset: Offset(0, -12), spreadRadius: -10)],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${bn(count)}টি পণ্য', style: hs(12.5, color: const Color(0xFF6B7486))),
                    Text(tk(_total), style: hs(26, w: w8, color: HC.sky, num: true, h: 1.15)),
                  ])),
                  Flexible(child: Text(_shopName, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: hs(12, color: const Color(0xFF6B7486)))),
                ]),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: _save,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 56, alignment: Alignment.center,
                    decoration: BoxDecoration(color: ready ? HC.sky : const Color(0xFFE3E8F2), borderRadius: BorderRadius.circular(18)),
                    child: Text(has ? 'বিক্রি করুন · ${tk(_total)}' : 'আগে দোকান বাছুন', style: hs(16, w: w8, color: ready ? Colors.white : const Color(0xFF8A93A6), num: true)),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _row(Map<String, dynamic> p) {
    final n = _q[int0(p['id'])] ?? 0;
    return GestureDetector(
      onTap: () => _edit(p),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: n > 0 ? const Color(0xFFF5F8FF) : Colors.white, borderRadius: BorderRadius.circular(18),
          border: Border.all(color: n > 0 ? HC.sky : Colors.transparent, width: 1.5),
          boxShadow: n > 0 ? null : const [BoxShadow(color: Color(0x660A1640), blurRadius: 20, offset: Offset(0, 8), spreadRadius: -16)],
        ),
        child: Row(children: [
          _tile('${p['name']}', 44),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(14, w: w7)),
            Text.rich(TextSpan(style: hs(11.5, color: const Color(0xFF6B7486), num: true), children: [
              TextSpan(text: 'ভ্যানে ${_fq(p, int0(p['available_pcs']))} · '),
              TextSpan(text: tk(p['base_rate']), style: hs(11.5, w: w7, num: true)),
              const TextSpan(text: '/পিস'),
            ])),
          ])),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: n > 0 ? HC.sky : HC.soft, borderRadius: BorderRadius.circular(12)),
            child: Text(n > 0 ? _fq(p, n) : '+ যোগ', style: hs(12.5, w: w8, color: n > 0 ? Colors.white : HC.sky, num: true)),
          ),
        ]),
      ),
    );
  }
}

/// দোকান বাছুন — search the shop directory, or start a new shop.
class _ShopPicker extends StatefulWidget {
  const _ShopPicker({required this.directory, this.current});
  final List<Map<String, dynamic>> directory;
  final Map<String, dynamic>? current;
  @override
  State<_ShopPicker> createState() => _ShopPickerState();
}

class _ShopPickerState extends State<_ShopPicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final rows = (q.isEmpty ? widget.directory.take(8) : widget.directory.where((r) => '${r['name']} ${r['phone']} ${r['address']}'.toLowerCase().contains(q)).take(40)).toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('দোকান বাছুন', style: hs(18, w: w8)),
          gap12,
          TextField(
            onChanged: (v) => setState(() => _q = v), style: hs(14.5),
            decoration: InputDecoration(
              hintText: 'দোকানের নাম বা ফোন লিখুন', hintStyle: hs(14, color: HC.faint), filled: true, fillColor: HC.bg, isDense: true,
              prefixIcon: const Padding(padding: EdgeInsets.all(12), child: Svg('<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>', size: 18, color: HC.muted, stroke: 2)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
          gap12,
          Expanded(
            child: ListView(children: [
              for (final r in rows)
                Builder(builder: (_) {
                  final on = widget.current != null && '${widget.current!['id']}' == '${r['id']}';
                  return GestureDetector(
                    onTap: () => Navigator.pop(context, r),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: on ? const Color(0xFFEEF2FF) : Colors.white, borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: on ? HC.sky : const Color(0xFFEEF1F6), width: 1.5)),
                      child: Row(children: [
                        Container(width: 38, height: 38, alignment: Alignment.center, decoration: const BoxDecoration(color: HC.soft, shape: BoxShape.circle),
                            child: Text(String.fromCharCodes('${r['name']} '.runes.take(1)), style: hs(15, w: w8, color: HC.sky, h: 1))),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${r['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w7)),
                          Text('${r['address'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(11.5, color: const Color(0xFF6B7486))),
                        ])),
                        if (on)
                          Container(width: 26, height: 26, alignment: Alignment.center, decoration: const BoxDecoration(color: HC.sky, shape: BoxShape.circle),
                              child: Text('✓', style: hs(13, w: w8, color: Colors.white, h: 1))),
                      ]),
                    ),
                  );
                }),
              if (rows.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Text('কোনো দোকান মেলেনি', textAlign: TextAlign.center, style: hs(13, color: HC.muted))),
            ]),
          ),
          GestureDetector(
            onTap: () => Navigator.pop(context, {'new': true}),
            child: Container(
              height: 50, alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFC9D6FF), width: 1.5)),
              child: Text('+ নতুন দোকান', style: hs(14, w: w7, color: HC.sky)),
            ),
          ),
        ]),
      ),
    );
  }
}
