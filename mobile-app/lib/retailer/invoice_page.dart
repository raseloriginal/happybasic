import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../core/printer.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

enum InvoiceMode { order, delivery }

/// R2 · ইনভয়েস: one paper invoice per company (pills), অর্ডার / ডেলিভারি switch, profit at MRP.
class InvoicePage extends StatefulWidget {
  const InvoicePage({super.key, required this.date, required this.orders, required this.selectedId, this.mode = InvoiceMode.order});
  final String date;
  final List<Map<String, dynamic>> orders;
  final int selectedId;
  final InvoiceMode mode;
  @override
  State<InvoicePage> createState() => _InvoicePageState();
}

class _InvoicePageState extends State<InvoicePage> {
  late int _cur = _indexOf(widget.selectedId);
  late InvoiceMode _mode = widget.mode;

  int _indexOf(int id) {
    final i = widget.orders.indexWhere((o) => int0(o['id']) == id);
    return i < 0 ? 0 : i;
  }

  List<ReceiptLine> _receipt(Map<String, dynamic> o) {
    final shop = _m(o['shop']);
    final partner = _m(o['partner']);
    return [
      ReceiptLine('HAPPY BANGLADESH', style: ReceiptStyle.title, center: true),
      ReceiptLine('${partner['name']}', center: true, style: ReceiptStyle.bold),
      if ('${partner['phone'] ?? ''}'.isNotEmpty) ReceiptLine('${partner['phone']}', center: true, style: ReceiptStyle.small),
      ReceiptLine.rule(),
      ReceiptLine('ইনভয়েস ${o['code']}', right: dateBn(widget.date)),
      ReceiptLine('${shop['name']}', style: ReceiptStyle.bold),
      ReceiptLine('${o['company']} · SR ${o['sr']}', style: ReceiptStyle.small),
      ReceiptLine.rule(),
      for (final it in (o['items'] as List).map(_m)) ...[
        ReceiptLine('${it['name']}'),
        ReceiptLine('  ${bn(it['pcs'])} × ${numTrim(it['rate'])}', right: money(it['amount']), style: ReceiptStyle.small),
      ],
      ReceiptLine.rule(),
      if (num0(o['damage']) > 0) ReceiptLine('ড্যামেজ কর্তন', right: money(o['damage'])),
      ReceiptLine('মোট বিল', right: money(o['total']), style: ReceiptStyle.bold),
      if (num0(o['paid']) > 0) ReceiptLine('নগদ পরিশোধ', right: money(o['paid'])),
      if (num0(o['due']) > 0) ReceiptLine('বাকি', right: money(o['due']), style: ReceiptStyle.bold),
      ReceiptLine.rule(),
      ReceiptLine('ধন্যবাদ', center: true),
    ];
  }

  String _text(Map<String, dynamic> o) => [
        'HAPPY BANGLADESH · ${_m(o['partner'])['name']}',
        'ইনভয়েস ${o['code']} · ${o['company']} · ${dateBn(widget.date)}',
        'দোকান: ${_m(o['shop'])['name']}',
        '----------------',
        for (final it in (o['items'] as List).map(_m)) '${it['name']}: ${bn(it['pcs'])} × ${tk(it['rate'])} = ${tk(it['amount'])}',
        '----------------',
        'মোট বিল: ${tk(o['total'])}',
        if (num0(o['paid']) > 0) 'নগদ পরিশোধ: ${tk(o['paid'])}',
        if (num0(o['due']) > 0) 'বাকি: ${tk(o['due'])}',
      ].join('\n');

  void _share(Map<String, dynamic> o) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('শেয়ার / PDF', style: hs(17, w: w7)),
              gap12,
              HBtn('ব্লুটুথ প্রিন্টারে প্রিন্ট', icon: Ic.print, onTap: () async {
                Navigator.pop(c);
                final err = await busy(context, () => PrinterService.print(_receipt(o)));
                if (mounted) toast(context, err ?? 'প্রিন্ট হয়েছে।', error: err != null);
              }),
              gap8,
              HBtn('লেখা কপি করুন', kind: HBtnKind.line, onTap: () async {
                Navigator.pop(c);
                await Clipboard.setData(ClipboardData(text: _text(o)));
                if (mounted) toast(context, 'ইনভয়েস কপি হয়েছে — যেকোনো অ্যাপে পেস্ট করে পাঠান।');
              }),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final orders = widget.orders;
    final o = orders.isEmpty ? null : orders[_cur.clamp(0, orders.length - 1)];
    final delivery = _mode == InvoiceMode.delivery;
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: Frame(
          color: HC.outer,
          child: ColoredBox(
            color: HC.bg,
            child: HScroll(children: [
              SkyBox(
                height: 190,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SkyHead(leading: const SkyBack(), kicker: 'প্রতিটা কোম্পানির আলাদা ইনভয়েস · লাভসহ', title: 'ইনভয়েস'),
                  gap12,
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
                        boxShadow: const [BoxShadow(color: Color(0x240A1640), blurRadius: 30, offset: Offset(0, 12))]),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (orders.length > 1) ...[
                        SizedBox(
                          height: 34,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: orders.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 8),
                            itemBuilder: (_, i) => GestureDetector(
                              onTap: () => setState(() => _cur = i),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 13), alignment: Alignment.center,
                                decoration: BoxDecoration(color: i == _cur ? HC.ink : HC.bg, borderRadius: BorderRadius.circular(999)),
                                child: Text('${orders[i]['company']} · ${orders[i]['sr']}',
                                    style: hs(13, w: w7, color: i == _cur ? Colors.white : HC.ink)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(12)),
                        child: Row(children: [
                          for (final (i, t) in const ['অর্ডার ইনভয়েস', 'ডেলিভারি ইনভয়েস'].indexed)
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => setState(() => _mode = i == 1 ? InvoiceMode.delivery : InvoiceMode.order),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  height: 36, alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: (i == 1) == delivery ? Colors.white : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: (i == 1) == delivery ? const [BoxShadow(color: Color(0x1A0A1640), blurRadius: 6, offset: Offset(0, 2))] : null,
                                  ),
                                  child: Text(t, style: hs(13, w: w7, color: (i == 1) == delivery ? HC.ink : HC.muted)),
                                ),
                              ),
                            ),
                        ]),
                      ),
                    ]),
                  ),
                  gap12,
                  if (o == null)
                    const HEmpty('এই দিনে কোনো ইনভয়েস নেই')
                  else ...[
                    if (delivery && '${o['stage']}' != 'arrived')
                      HCard(lift: true, padding: const EdgeInsets.fromLTRB(18, 26, 18, 26), child: Column(children: [
                        const Svg('<path d="M3 6h11v10H3zM14 10h4l3 3v3h-7"/><circle cx="7" cy="18" r="2"/><circle cx="17" cy="18" r="2"/>', size: 30, color: HC.faint, stroke: 1.6),
                        gap8,
                        Text('মাল এখনো আসেনি', style: hs(16, w: w7)),
                        Text('${o['status']} · মাল পৌঁছালে ডেলিভারি ইনভয়েস এখানে দেখা যাবে।', textAlign: TextAlign.center, style: hs(13, color: HC.muted)),
                      ]))
                    else
                      _Paper(o: o, date: widget.date, delivery: delivery),
                    gap12,
                    Row(children: [
                      Expanded(child: HBtn('সমস্যা জানান', kind: HBtnKind.line, height: 50, onTap: () => showDialog<void>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('সমস্যা জানান'),
                              content: const Text('মাল কম, নষ্ট বা দাম ভুল হলে আপনার ডেলিভারি ম্যান বা SR-কে ফোন করুন। ২৪ ঘণ্টার মধ্যে জানালে ঠিক করা হবে।'),
                              actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('ঠিক আছে'))],
                            ),
                          ))),
                      const SizedBox(width: 10),
                      Expanded(child: HBtn('শেয়ার / PDF', height: 50, onTap: () => _share(o))),
                    ]),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Thermal-paper invoice: scalloped edges, logo + HAPPY BANGLADESH, meta, 5-column table, totals, profit box.
class _Paper extends StatelessWidget {
  const _Paper({required this.o, required this.date, required this.delivery});
  final Map<String, dynamic> o;
  final String date;
  final bool delivery;

  static const _dash = Color(0xFF9AA3BC);

  @override
  Widget build(BuildContext context) {
    final shop = _m(o['shop']);
    final partner = _m(o['partner']);
    final items = (o['items'] as List).map(_m).toList();
    final b = hs(11, num: true);
    final mu = hs(11, color: HC.ink2, num: true);
    Widget dash() => const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: HDashed(color: _dash));
    Widget kv(String k, String v, {TextStyle? vs}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: .5),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: mu),
            const SizedBox(width: 10),
            Expanded(child: Text(v, textAlign: TextAlign.right, style: vs ?? mu)),
          ]),
        );
    Widget row(List<Widget> c) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: c[0]),
          SizedBox(width: 30, child: c[1]),
          SizedBox(width: 38, child: c[2]),
          SizedBox(width: 38, child: c[3]),
          SizedBox(width: 54, child: c[4]),
        ]);
    Text r(String t, [TextStyle? s]) => Text(t, textAlign: TextAlign.right, style: s ?? b);
    final head = hs(11, w: w7, color: HC.muted);
    final arrived = '${o['stage']}' == 'arrived';
    final due = num0(o['due']);
    final paid = num0(o['paid']);
    final status = delivery ? 'ডেলিভারি ইনভয়েস${arrived ? ' · ${o['status']}' : ''}' : 'অর্ডার ইনভয়েস';
    final when = delivery
        ? '${o['dm'] != null ? 'DM ${o['dm']}' : '—'} · ${dateBn(date)}${o['time'] != null ? ' ${bn(o['time'])}' : ''}'
        : '${o['sr'] == 'রেডি সেল' ? 'রেডি সেল' : 'SR ${o['sr']}'} · ${dateBn(date)}';

    return DecoratedBox(
      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x2A0A1640), blurRadius: 26, offset: Offset(0, 16))]),
      child: ClipPath(
        clipper: const _Scallop(),
        child: Container(
          color: const Color(0xFFFCFCFA),
          padding: const EdgeInsets.fromLTRB(15, 16, 15, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Image.asset('assets/images/logo_black.jpg', width: 40, height: 40, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox()),
            ),
            const SizedBox(height: 3),
            Text('HAPPY BANGLADESH', textAlign: TextAlign.center, style: hs(13, w: w7, ls: 2)),
            const SizedBox(height: 4),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(border: Border.all(color: HC.ink, width: 1.5), borderRadius: BorderRadius.circular(4)),
                child: Text(status, style: hs(11, w: w7)),
              ),
            ),
            dash(),
            kv('দোকান', '${shop['name']}', vs: hs(11, w: w7)),
            kv('ইনভয়েস', [o['code'], o['company'], partner['name']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · ')),
            kv(delivery ? 'ডেলিভারি' : 'অর্ডার', when),
            dash(),
            row([Text('পণ্য', style: head), r('পিস', head), r('দর', head), r('MRP', head), r('টাকা', head)]),
            dash(),
            for (final it in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: row([
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${it['name']}', style: b),
                    if (it['gain'] != null) Text('লাভ ${sMoney(it['gain']).replaceAll('৳', '')}', style: hs(10, w: w7, color: HC.blue, num: true)),
                    if (delivery && int0(it['short']) > 0)
                      Text('অর্ডার ${bn(int0(it['pcs']) + int0(it['short']))} · ${bn(it['short'])}টি কম এসেছে', style: hs(10, w: w7, color: HC.red, num: true)),
                  ]),
                  r(bn(it['pcs']), delivery && int0(it['short']) > 0 ? hs(11, w: w7, color: HC.red, num: true) : null),
                  r(numTrim(it['rate'])),
                  r(it['mrp'] != null ? numTrim(it['mrp']) : '—', hs(11, color: const Color(0xFF8891AA), num: true)),
                  r(money(it['amount'])),
                ]),
              ),
            Container(
              margin: const EdgeInsets.only(top: 6, bottom: 5),
              padding: const EdgeInsets.symmetric(vertical: 5),
              decoration: const BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: HC.ink, width: 2))),
              child: Row(children: [
                Expanded(child: Text(delivery ? 'মোট বিল' : 'অর্ডারের বিল', style: hs(12, w: w7))),
                Text(tk(o['total']), style: hs(16, w: w7, num: true)),
              ]),
            ),
            if (num0(o['damage']) > 0) kv('ড্যামেজ কর্তন', '−${tk(o['damage'])}'),
            if (o['mrp_total'] != null) kv('MRP-তে বিক্রি করলে', tk(o['mrp_total'])),
            if (delivery) ...[
              kv('নগদ পরিশোধ', tk(paid)),
              if (due > 0) kv('বাকি', tk(due), vs: hs(11, w: w7, color: HC.red, num: true)),
            ] else if (o['dm'] != null)
              kv('ডেলিভারি', '${dateBn(date)} · DM ${o['dm']}', vs: hs(11, w: w7, color: HC.blue)),
            if (o['profit'] != null)
              Container(
                margin: const EdgeInsets.only(top: 7),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(border: Border.all(color: HC.blue, width: 1.5), borderRadius: BorderRadius.circular(6)),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('আমার লাভ · সব MRP-তে বেচলে', style: hs(11, w: w7, color: HC.blue)),
                    if (o['profit_per_100'] != null)
                      Text('প্রতি ৳১০০ কেনায় ${sMoney(o['profit_per_100'])}', style: hs(10, color: HC.blue, num: true)),
                  ])),
                  Text(sMoney(o['profit']), style: hs(15, w: w7, color: HC.blue, num: true)),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Paper edge: half-circle bites along the top and bottom.
class _Scallop extends CustomClipper<Path> {
  const _Scallop();
  @override
  Path getClip(Size s) {
    const step = 14.0, r = 6.0;
    final p = Path()..fillType = PathFillType.evenOdd;
    p.addRect(Offset.zero & s);
    for (var x = step / 2; x < s.width; x += step) {
      p.addOval(Rect.fromCircle(center: Offset(x, 0), radius: r));
      p.addOval(Rect.fromCircle(center: Offset(x, s.height), radius: r));
    }
    return p;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}
