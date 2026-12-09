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
        Widget tile(String label, int v, Color fg, Color bg) => Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: hs(11, color: fg == HC.ink ? const Color(0xFF6B7486) : fg)),
                  Text(bn(v), style: hs(16, w: w8, color: fg, num: true, h: 1.2)),
                ]),
              ),
            );
        int pct(int v) => load == 0 ? 0 : (v * 1000 ~/ load);
        return SkyBox(
          height: 250,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('ভ্যানের মাল', style: hs(20, w: w7, color: Colors.white)),
                Text(date == todayYmd() ? 'আজকের লোডের হিসাব' : '${dateBn(date)} · ${trip == null ? 'ট্রিপ নেই' : 'ট্রিপ ${bn('${trip['code']}')}'}',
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
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), boxShadow: HC.lift),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('এখন ভ্যানে আছে', style: hs(12.5, w: w6, color: const Color(0xFF6B7486))),
                    Text.rich(TextSpan(children: [
                      TextSpan(text: bn(left), style: hs(34, w: w8, color: HC.green, num: true, h: 1.1)),
                      TextSpan(text: ' পিস', style: hs(14, w: w6, color: const Color(0xFF6B7486))),
                    ])),
                  ])),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: balanced ? const Color(0xFFE3F5EA) : HC.redSoft, borderRadius: BorderRadius.circular(999)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Svg(balanced ? '<path d="M5 12l5 5 9-10"/>' : '<path d="M12 8v5M12 17h.01"/>', size: 13, color: balanced ? HC.green : HC.red, stroke: 3),
                      const SizedBox(width: 5),
                      Text(balanced ? 'হিসাব মিলছে' : 'হিসাব মিলছে না', style: hs(12, w: w7, color: balanced ? HC.green : HC.red)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: SizedBox(
                    height: 10,
                    child: load == 0
                        ? Container(color: const Color(0xFFEEF1F6))
                        : TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 900), curve: Curves.easeOutCubic,
                            builder: (_, t, _) => Row(children: [
                              if (sold > 0) Expanded(flex: (pct(sold) * t).round() + 1, child: Container(color: HC.sky)),
                              if (back > 0) Expanded(flex: (pct(back) * t).round() + 1, child: Container(color: const Color(0xFFF59E0B))),
                              if (left > 0) Expanded(flex: (pct(left) * t).round() + 1, child: Container(color: const Color(0xFF4CC38A))),
                              Expanded(flex: ((1000 - pct(sold) - pct(back) - pct(left)) + (1 - t) * 1000).round().clamp(0, 2000) + 1, child: Container(color: const Color(0xFFEEF1F6))),
                            ]),
                          ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(children: [
                  tile('লোড', load, HC.ink, HC.bg),
                  const SizedBox(width: 6),
                  tile('● বিক্রি', sold, HC.sky, const Color(0xFFEEF2FF)),
                  const SizedBox(width: 6),
                  tile('● ফেরত', back, const Color(0xFFB45309), const Color(0xFFFFF7EB)),
                  const SizedBox(width: 6),
                  tile('ড্যামেজ', dmg, HC.red2, const Color(0xFFFDF0F0)),
                ]),
              ]),
            ),
            if (trip == null) ...[gap12, const HEmpty('কোনো ডিসপ্যাচ করা ট্রিপ নেই', body: 'অন্য তারিখ বাছুন।')],
            if (all.isNotEmpty) ...[
              const SizedBox(height: 16),
              Padding(padding: const EdgeInsets.only(left: 4, bottom: 8), child: Text('পণ্য অনুযায়ী', style: hs(13, w: w7, color: const Color(0xFF8A93A6)))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22),
                    boxShadow: const [BoxShadow(color: Color(0x660A1640), blurRadius: 22, offset: Offset(0, 8), spreadRadius: -16)]),
                child: Column(children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(2, 12, 0, 8),
                    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFEEF1F6), width: 1.5))),
                    child: Row(children: [
                      Expanded(flex: 17, child: Text('পণ্য', style: hs(11, w: w7, color: const Color(0xFF8A93A6)))),
                      for (final (h, c) in [('লোড', HC.ink), ('বিক্রি', HC.sky), ('ফেরত', const Color(0xFFB45309)), ('ভ্যানে', HC.green)])
                        Expanded(flex: 10, child: Text(h, textAlign: TextAlign.center, style: hs(11, w: w7, color: c))),
                    ]),
                  ),
                  for (var i = 0; i < all.length; i++) _row(all[i], i),
                ]),
              ),
            ],
          ]),
        );
      },
    );
  }

  Widget _row(Map<String, dynamic> p, int index) {
    final a = int0(p['dispatched_pcs']), b = int0(p['delivered_pcs']), r = int0(p['returned_pcs']);
    final left = (a - b - r) < 0 ? 0 : a - b - r;
    final img = '${p['image'] ?? ''}';
    final q = int0(p['qty_per_unit']) < 1 ? 1 : int0(p['qty_per_unit']);
    final unit = unitBn('${p['unit_type'] ?? ''}');
    String short(String w) => w.runes.length > 2 ? String.fromCharCodes(w.runes.take(2)) : w;
    Widget cell(int v, Color c, {bool tint = false}) {
      final boxes = q > 1 ? v ~/ q : 0, loose = q > 1 ? v % q : v;
      return Expanded(
        flex: 10,
        child: Container(
          constraints: const BoxConstraints(minHeight: 38),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: tint ? BoxDecoration(color: v > 0 ? const Color(0xFFE3F5EA) : HC.bg, borderRadius: BorderRadius.circular(10)) : null,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(v == 0 ? '0' : boxes > 0 ? '${bn(boxes)} ${short(unit)}' : '${bn(loose)} পি', maxLines: 1,
                style: hs(12, w: w8, color: v == 0 ? const Color(0xFFC3CAD6) : c, num: true)),
            if (boxes > 0 && loose > 0) Text('+${bn(loose)} পি', style: hs(9.5, w: w6, color: const Color(0xFF6B7486), num: true, h: 1.1)),
          ]),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showShops(p),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(color: index.isOdd ? Colors.white : const Color(0xFFFAFBFD), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Expanded(
            flex: 17,
            child: Row(children: [
              Container(
                width: 32, height: 32, clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: const Color(0xFFEEF2FF)),
                child: img.isEmpty
                    ? Center(child: Text(String.fromCharCodes('${p['name']} '.runes.take(1)), style: hs(14, w: w7, color: HC.sky)))
                    : NetImage(ApiClient.asset(img)),
              ),
              const SizedBox(width: 7),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12.5, w: w7)),
                if (q > 1) Text('${bn(q)}/$unit', style: hs(10, color: const Color(0xFF9AA3B5), num: true)),
              ])),
            ]),
          ),
          cell(a, HC.ink),
          cell(b, HC.sky),
          cell(r, const Color(0xFFB45309)),
          cell(left, HC.green, tint: true),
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
