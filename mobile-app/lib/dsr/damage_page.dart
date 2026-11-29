import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/offline.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';

/// ড্যামেজ সংগ্রহ (design DMD): damaged goods taken back from a shop, deducted from its bill at the dealer price.
class DamagePage extends StatefulWidget {
  const DamagePage({super.key, required this.products, required this.stops, this.selectedId});
  final List<Map<String, dynamic>> products;
  final List<Map<String, dynamic>> stops;
  final int? selectedId; // open straight on this shop (from the shop's delivery screen)
  @override
  State<DamagePage> createState() => _DamagePageState();
}

class _DamagePageState extends State<DamagePage> {
  int? _retailer;
  final Map<int, int> _qty = {};
  String _q = '';

  @override
  void initState() {
    super.initState();
    if (widget.selectedId != null) _pick(widget.selectedId!, notify: false);
  }

  void _pick(int id, {bool notify = true}) {
    _retailer = id;
    _qty.clear();
    final stop = widget.stops.firstWhere((s) => int0(s['id']) == id, orElse: () => {});
    for (final d in (stop['damages'] as List? ?? [])) {
      final m = Map<String, dynamic>.from(d as Map);
      final pid = int0(m['product_id']);
      _qty[pid] = (_qty[pid] ?? 0) + int0(m['pcs']);
    }
    if (notify) setState(() {});
  }

  double get _total => widget.products.fold(0.0, (a, p) => a + (_qty[int0(p['id'])] ?? 0) * num0(p['rate']));
  int get _pcs => _qty.values.fold(0, (a, v) => a + v);

  Future<void> _save() async {
    if (_retailer == null) {
      toast(context, 'আগে দোকান বাছুন।', error: true);
      return;
    }
    final items = [
      for (final e in _qty.entries)
        if (e.value > 0) {'product_id': e.key, 'pcs': e.value}
    ];
    final name = widget.stops.firstWhere((s) => int0(s['id']) == _retailer)['retailer_name'];
    final r = await busy(context, () => OfflineQueue.write('POST', '/dsr/damages', body: {'retailer_id': _retailer, 'items': items}, label: '$name-এর ড্যামেজ'));
    if (r != null && mounted) {
      toast(context, r.queued ? 'ফোনে সংরক্ষিত, নেট এলে পাঠানো হবে।' : (r.data['message'] ?? 'ড্যামেজ সাবমিট হয়েছে।').toString());
      Navigator.pop(context, true);
    }
  }

  Future<void> _type(Map<String, dynamic> p) async {
    final id = int0(p['id']);
    final c = TextEditingController(text: '${_qty[id] ?? 0}');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${p['name']}', style: hs(15, w: w7)),
        content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: hs(22, w: w8, num: true)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text) ?? 0), child: const Text('ঠিক আছে')),
        ],
      ),
    );
    if (v != null && mounted) setState(() => _qty[id] = v);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final q = _q.trim().toLowerCase();
    final products = widget.products.where((p) => q.isEmpty || '${p['name']}'.toLowerCase().contains(q)).toList()
      ..sort((a, b) => (_qty[int0(b['id'])] ?? 0).compareTo(_qty[int0(a['id'])] ?? 0));
    final shop = _retailer == null ? null : widget.stops.firstWhere((s) => int0(s['id']) == _retailer, orElse: () => {});
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: Column(children: [
          Expanded(
            child: ListView(padding: EdgeInsets.fromLTRB(18, top + 14, 18, 16), children: [
              SkyBox(
                height: 170,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SkyHead(
                    leading: const SkyBack(),
                    kicker: shop == null ? 'কোন দোকানের?' : '${shop['retailer_name']}',
                    title: 'ড্যামেজ সংগ্রহ',
                  ),
                  const SizedBox(height: 14),
                  if (widget.selectedId == null)
                    SizedBox(
                      height: 38,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: widget.stops.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final s = widget.stops[i];
                          final on = int0(s['id']) == _retailer;
                          return GestureDetector(
                            onTap: () => _pick(int0(s['id'])),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14), alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: on ? Colors.white : const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: on ? Colors.white : const Color(0x3DFFFFFF)),
                              ),
                              child: Text('${s['retailer_name']}', style: hs(13, w: w7, color: on ? HC.ink : Colors.white)),
                            ),
                          );
                        },
                      ),
                    ),
                  if (widget.selectedId == null) const SizedBox(height: 12),
                  Container(
                    height: 44, padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: HC.liftSm),
                    child: Row(children: [
                      const Svg('<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>', size: 17, color: HC.muted, stroke: 2),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          onChanged: (v) => setState(() => _q = v),
                          style: hs(14),
                          decoration: InputDecoration(
                            hintText: 'পণ্য খুঁজুন', hintStyle: hs(14, color: HC.faint), isDense: true, filled: false,
                            border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              if (_retailer == null)
                const HEmpty('উপরে দোকান বাছুন', body: 'যে দোকান নষ্ট মাল ফেরত দিচ্ছে সেটি বাছুন।')
              else if (products.isEmpty)
                const HEmpty('কোনো পণ্য পাওয়া যায়নি')
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFC9D4EA), width: 1.5)),
                  child: Column(children: [
                    for (var i = 0; i < products.length; i++) _row(products[i], i == 0),
                  ]),
                ),
              const SizedBox(height: 8),
              Text('নষ্ট মাল ভ্যানে নিন · বিল থেকে নিজে বাদ যাবে', textAlign: TextAlign.center, style: hs(11.5, color: HC.muted)),
            ]),
          ),
          if (_retailer != null)
            Container(
              padding: EdgeInsets.fromLTRB(18, 14, 18, 12 + MediaQuery.of(context).padding.bottom),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [BoxShadow(color: Color(0x1A0A1640), blurRadius: 24, offset: Offset(0, -8))],
              ),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('বিল থেকে বাদ যাবে · ${bn(_pcs)} পিস', style: hs(12, color: HC.muted, num: true)),
                  Text(tk(_total), style: hs(22, w: w8, color: HC.red, num: true, h: 1.2)),
                ])),
                HBtn('সংরক্ষণ', kind: HBtnKind.dark, expand: false, height: 50, onTap: _save),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _row(Map<String, dynamic> p, bool first) {
    final id = int0(p['id']);
    final n = _qty[id] ?? 0;
    Widget b(String t, bool plus) => Semantics(
          button: true, label: plus ? 'বাড়ান' : 'কমান',
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _qty[id] = (n + (plus ? 1 : -1)).clamp(0, 9999));
            },
            child: Container(
              width: 30, height: 30, alignment: Alignment.center,
              decoration: BoxDecoration(color: plus ? HC.red : Colors.white, borderRadius: BorderRadius.circular(9)),
              child: Text(t, style: hs(16, color: plus ? Colors.white : HC.ink, h: 1)),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: HC.line))),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(13.5, w: w6)),
          Text('${p['company'] ?? ''} · ${tk(p['rate'])}/পিস${n > 0 ? ' · ${tk(n * num0(p['rate']))}' : ''}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(11.5, color: n > 0 ? HC.red : HC.muted, num: true)),
        ])),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            b('−', false),
            GestureDetector(
              onTap: () => _type(p),
              child: SizedBox(width: 32, child: Text(bn(n), textAlign: TextAlign.center, style: hs(14, w: w8, color: n > 0 ? HC.red : HC.ink2, num: true))),
            ),
            b('+', true),
          ]),
        ),
      ]),
    );
  }
}
