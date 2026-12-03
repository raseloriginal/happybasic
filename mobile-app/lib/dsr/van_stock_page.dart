import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';
import 'ready_sale_page.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

/// DM5 — ভ্যানের মাল: load = sold + still on the van, per-product table, রেডি সেল.
class VanStockPage extends StatefulWidget {
  const VanStockPage({super.key});
  @override
  State<VanStockPage> createState() => _VanStockPageState();
}

class _VanStockPageState extends State<VanStockPage> {
  String? _date;

  @override
  Widget build(BuildContext context) {
    return AsyncBody(
      key: ValueKey(_date),
      sky: true,
      load: () => loadCached('dsr_van_${_date ?? 'open'}', () => ApiClient.get('/dsr/van-stock', query: {'date': _date})),
      builder: (context, d, reload) {
        final all = ((d['products'] as List?) ?? const []).map(_m).toList();
        final trip = d['trip'] == null ? null : _m(d['trip']);
        final editable = trip != null && trip['editable'] == true;
        var load = 0, sold = 0, back = 0, dmg = 0, left = 0;
        for (final p in all) {
          final a = int0(p['dispatched_pcs']), b = int0(p['delivered_pcs']), r = int0(p['returned_pcs']);
          load += a;
          sold += b;
          back += r;
          dmg += int0(p['damage_pcs']);
          left += (a - b - r) < 0 ? 0 : a - b - r;
        }
        final date = d['selectedDate'].toString();
        final balanced = load == sold + back + left;
        Widget stat(int v, String label, Color c, bool first) => Expanded(
              child: Container(
                decoration: BoxDecoration(border: first ? null : const Border(left: BorderSide(color: HC.line))),
                child: Column(children: [
                  Text(bn(v), style: hs(20, w: w8, color: c, num: true, h: 1.2)),
                  const SizedBox(height: 2),
                  Text(label, style: hs(11, color: HC.muted)),
                ]),
              ),
            );
        return SkyBox(
          height: 250,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('ভ্যানের মাল', style: hs(20, w: w7, color: Colors.white)),
                Text(date == todayYmd() ? 'লোড = বিক্রি + ফেরত + এখনো দেওয়া বাকি' : '${dateBn(date)} · ${trip == null ? 'ট্রিপ নেই' : 'ট্রিপ ${bn('${trip['code']}')}'}',
                    style: hs(12, color: HC.onSky, num: true)),
              ])),
              GlassBtn(
                icon: '<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>', label: 'তারিখ বাছুন',
                onTap: () async {
                  final last = DateTime.now();
                  final init = DateTime.tryParse(date) ?? last;
                  final p = await showDatePicker(context: context, initialDate: init.isAfter(last) ? last : init, firstDate: DateTime(2024), lastDate: last);
                  if (p == null) return;
                  final v = ymd(p);
                  setState(() => _date = v == todayYmd() ? null : v);
                },
              ),
              const SizedBox(width: 8),
              GlassBtn(
                icon: Ic.plus, label: 'রেডি সেল',
                onTap: editable
                    ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReadySalePage(vanStock: all))).then((v) => v == true ? reload() : null)
                    : () => toast(context, 'খোলা ট্রিপ ছাড়া রেডি সেল করা যাবে না।', error: true),
              ),
            ]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: HC.lift),
              child: Row(children: [
                stat(load, 'সকালে লোড', HC.ink, true),
                stat(sold, 'বিক্রি', HC.blue, false),
                stat(back, 'ফেরত', HC.ink2, false),
                stat(dmg, 'ড্যামেজ', HC.ink2, false),
                stat(left, 'বাকি', HC.ink, false),
              ]),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: balanced ? const Color(0xFFE7F6EE) : HC.redSoft, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Svg(balanced ? '<polyline points="20 6 9 17 4 12"/>' : '<path d="M12 8v5M12 17h.01"/>', size: 16, color: balanced ? const Color(0xFF12805C) : HC.red, stroke: 2.6),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  '${balanced ? 'হিসাব মিলছে' : 'হিসাব মিলছে না'} · ${bn(load)} ${balanced ? '=' : '≠'} ${bn(sold)} + ${bn(back)} + ${bn(left)}',
                  style: hs(13, w: w6, color: balanced ? const Color(0xFF12805C) : HC.red, num: true),
                )),
              ]),
            ),
            if (trip == null) ...[gap12, const HEmpty('কোনো ডিসপ্যাচ করা ট্রিপ নেই', body: 'অন্য তারিখ বাছুন।')],
            if (all.isNotEmpty) ...[
              gap12,
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: HC.line)),
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Expanded(flex: 26, child: Text('পণ্য (পিস)', style: hs(11, color: HC.muted))),
                      for (final h in ['লোড', 'বিক্রি', 'ফেরত', 'বাকি']) Expanded(flex: 10, child: Text(h, textAlign: TextAlign.right, style: hs(11, color: HC.muted))),
                    ]),
                  ),
                  for (var i = 0; i < all.length; i++) _row(all[i], i == 0),
                ]),
              ),
            ],
          ]),
        );
      },
    );
  }

  Widget _row(Map<String, dynamic> p, bool first) {
    final a = int0(p['dispatched_pcs']), b = int0(p['delivered_pcs']), r = int0(p['returned_pcs']);
    final left = (a - b - r) < 0 ? 0 : a - b - r;
    final img = '${p['image'] ?? ''}';
    Widget n(int v, TextStyle s) => Expanded(flex: 10, child: Text(bn(v), textAlign: TextAlign.right, style: s));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showShops(p),
      child: Container(
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: HC.line))),
      child: Row(children: [
        Expanded(
          flex: 26,
          child: Row(children: [
            Container(
              width: 40, height: 40, clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF8FAFE), Color(0xFFE9EFFA)])),
              child: img.isEmpty
                  ? Center(child: Text(String.fromCharCodes('${p['name']} '.runes.take(1)), style: hs(14, w: w7, color: HC.muted)))
                  : NetImage(ApiClient.asset(img)),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(13, w: w6))),
          ]),
        ),
        n(a, hs(13, num: true)),
        n(b, hs(13, w: w7, color: HC.blue, num: true)),
        n(r, hs(13, color: HC.ink2, num: true)),
        n(left, hs(13, w: w8, num: true)),
      ]),
    ),
    );
  }

  void _showShops(Map<String, dynamic> p) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (c) {
          final shops = ((p['retailers'] as List?) ?? const []).cast<Map<String, dynamic>>();
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .75),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('${p['name']}', style: hs(17, w: w7)),
                  Text('${p['company'] ?? ''} · অর্ডার ${bn(int0(p['ordered_pcs']))} · পেল ${bn(int0(p['delivered_pcs']))} পিস', style: hs(12, color: HC.muted, num: true)),
                  gap12,
                  Row(children: [
                    Expanded(child: Text('দোকান', style: hs(11, color: HC.muted))),
                    SizedBox(width: 64, child: Text('অর্ডার', textAlign: TextAlign.right, style: hs(11, color: HC.muted))),
                    SizedBox(width: 64, child: Text('পেল', textAlign: TextAlign.right, style: hs(11, color: HC.muted))),
                  ]),
                  if (shops.isEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('এই পণ্যের কোনো দোকানের অর্ডার নেই।', style: hs(13, color: HC.muted))),
                  Flexible(
                    child: ListView(shrinkWrap: true, children: [
                      for (final r in shops) _shopRow(r),
                    ]),
                  ),
                  gap12,
                  HBtn('বন্ধ', kind: HBtnKind.line, height: 46, onTap: () => Navigator.pop(c)),
                ]),
              ),
            ),
          );
        },
      );

  Widget _shopRow(Map<String, dynamic> r) {
    final o = int0(r['ordered_pcs']), d = int0(r['delivered_pcs']);
    final st = '${r['status']}';
    final tag = r['ready_sale'] == true ? 'রেডি সেল' : st == 'cancelled' ? 'বাতিল' : (st == 'assigned' || st == 'pending') ? 'যাওয়া বাকি' : '';
    final wait = tag == 'যাওয়া বাকি';
    final c = d >= o ? const Color(0xFF12805C) : d > 0 ? const Color(0xFFB45309) : HC.red;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.line))),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${r['name']}', style: hs(14, w: w6)),
          if (tag.isNotEmpty) Text(tag, style: hs(11, color: HC.muted)),
        ])),
        SizedBox(width: 64, child: Text(bn(o), textAlign: TextAlign.right, style: hs(14, num: true))),
        SizedBox(width: 64, child: Text(wait ? '—' : bn(d), textAlign: TextAlign.right, style: hs(14, w: w7, color: wait ? HC.muted : c, num: true))),
      ]),
    );
  }
}
