import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../core/session.dart';
import '../ui/common.dart' show confirm;
import '../ui/hkit.dart';
import 'pkit.dart';

/// PMBaki — বাকি: requests from the road, shops by risk, shop ledger, take money.
class DuesPage extends StatefulWidget {
  const DuesPage({super.key});
  @override
  State<DuesPage> createState() => _DuesPageState();
}

class _DuesPageState extends State<DuesPage> with PLoad {
  @override
  String get cacheKey => 'dues';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/dues');

  int get _days => int0(pm(data?['settings'])['days']);

  Future<void> _reject(Map<String, dynamic> q) async {
    if (!await confirm(context, '${q['shop']}-কে বাকি দেবেন না?', body: 'অর্ডারটি বাতিল হবে, DM সব মাল ফেরত আনবে।', danger: true, yes: 'বাকি না')) return;
    await act(() => pSend('POST', '/due-requests/${q['id']}/reject', {'note': ''}));
  }

  Widget _request(Map<String, dynamic> q) {
    final why = [
      if (q['over_limit'] == true) 'সীমা পার হবে (${tkp(q['limit'])})',
      if (q['too_old'] == true) '${bn(q['oldest'])} দিনের পুরনো বাকি আছে',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: PCol(gap: 8, [
        Row(children: [
          PAvatar(ini(q['shop']), size: 38, bg: PC.amberSoft, fg: PC.amber),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${q['shop']} চাইছে ${tkp(q['due'])} বাকি', style: hs(14.5, w: w7)),
            Text('🚚 ${q['dsr']} · বিল ${tkp(q['bill'])} · আগের বাকি ${tkp(q['prev_due'])}', style: hs(12, color: PC.mut)),
            if (why.isNotEmpty) Text('⚠ $why', style: hs(12, color: PC.red)),
          ])),
        ]),
        Row(children: [
          Expanded(flex: 10, child: PBig.line('✕ না', fg: PC.red, height: 42, size: 14, onTap: () => _reject(q))),
          const SizedBox(width: 8),
          Expanded(flex: 14, child: PBig('✓ অনুমোদন', color: PC.green, height: 42, size: 14, onTap: () => act(() => pSend('POST', '/due-requests/${q['id']}/approve')))),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shops = pl(data?['shops']), reqs = pl(data?['requests']);
    final owing = shops.where((s) => num0(s['due']) > 0).toList();
    double sum(String k) => owing.fold(0, (a, s) => a + num0(s[k]));
    return PPage(
      title: 'বাকি', sub: 'দোকানের বাকি আর ক্যাশ', nav: 2, back: false,
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      children: () => [
        PCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('দোকানে মোট বাকি · ${bn(owing.length)}টি দোকান', style: hs(13, color: PC.mut)),
            Text(tkp(sum('due')), style: nt(34, w: w8, h: 1.2)),
            const Divider(height: 24, color: PC.line),
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('আজ আদায়', style: hs(11.5, color: PC.mut)), Text(tkp(pm(data?['today'])['amount']), style: nt(17, color: PC.green))])),
              Container(width: 1, height: 38, color: PC.line),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('এখন নেওয়া যায়', style: hs(11.5, color: PC.mut)), Text(tkp(sum('payable')), style: nt(17))])),
            ]),
          ]),
        ),
        if (reqs.isNotEmpty) ...[PLabel('অনুমোদনের অপেক্ষায় · ${reqs.length}টি'), PRows([for (final q in reqs) _request(q)])],
        const PLabel('দোকান · বেশি ঝুঁকি উপরে'),
        if (shops.isEmpty) const PEmpty('কোনো দোকানে বাকি নেই 🎉') else PRows([for (final s in shops) _shop(s)]),
      ],
    );
  }

  Widget _shop(Map<String, dynamic> s) {
    final due = num0(s['due']), old = int0(s['age']) > _days, over = due > num0(s['limit']);
    return PRow(
      lead: PAvatar(ini(s['name']), size: 40, bg: due <= 0 ? PC.greenSoft : old ? PC.redSoft : PC.tile, fg: due <= 0 ? PC.green : old ? PC.red : PC.ink2),
      title: '${s['name']}',
      sub: due <= 0 ? 'পুরো শোধ হয়েছে' : '${int0(s['age']) == 0 ? 'আজকের' : '${s['age']} দিন ধরে'} বাকি · সীমা ${tkp(s['limit'])}${over ? ' ⚠ সীমা পার' : ''}',
      subColor: due <= 0 ? PC.green : old || over ? PC.red : PC.mut,
      end: Text(due > 0 ? tkp(due) : '✓ শোধ', style: nt(15.5, color: due > 0 ? PC.ink : PC.green)),
      chevron: true, onTap: () => _ledger(s),
    );
  }

  Future<void> _ledger(Map<String, dynamic> s) {
    var range = 0;
    final book = pl(s['book']), t = DateTime.now();
    final from = [ymd(DateTime(t.year, t.month)), ymd(DateTime(t.year, t.month - 2)), '0000'];
    final bill = book.fold<double>(0, (a, r) => a + num0(r['bill'])), pay = book.fold<double>(0, (a, r) => a + num0(r['pay']));
    final due = num0(s['due']), can = num0(s['payable']), waiting = pl(s['waiting']);
    final phone = '${s['phone'] ?? ''}';
    final name = context.read<AuthState>().name;
    return pSheet(context, (c, set) {
      final rows = book.where((r) => '${r['date']}'.compareTo(from[range]) >= 0).toList();
      TextStyle h() => hs(11, w: w7, color: PC.faint);
      return PCol([
        PSheetHead(lead: PAvatar(ini(s['name']), size: 46, bg: PC.amberSoft, fg: PC.amber), title: '${s['name']}', sub: 'লেজার · বাকি ও জমার হিসাব'),
        Row(children: [
          PStat('মোট বিল', tkp(bill), bg: PC.redSoft, fg: PC.red, size: 15),
          const SizedBox(width: 6),
          PStat('মোট জমা', tkp(pay), bg: PC.greenSoft, fg: PC.green, size: 15),
          const SizedBox(width: 6),
          PStat('এখন বাকি', tkp(due), bg: PC.amberSoft, fg: PC.amber, size: 15),
        ]),
        PSeg(items: const ['এই মাস', '3 মাস', 'সব'], index: range, onTap: (i) => set(() => range = i)),
        for (final w in waiting)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8), decoration: BoxDecoration(color: PC.amberSoft, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Expanded(child: Text('${w['code']} · ${tkp(w['remaining'])} অনুমোদনের অপেক্ষায়', style: hs(12.5, w: w6, color: PC.amber))),
              TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  act(() => pSend('POST', '/dues/${w['id']}/approve'));
                },
                child: Text('অনুমোদন', style: hs(13, w: w8, color: PC.green)),
              ),
            ]),
          ),
        Row(children: [SizedBox(width: 48, child: Text('তারিখ', style: h())), Expanded(child: Text('বিবরণ', style: h())), SizedBox(width: 82, child: Text('বিল / জমা', textAlign: TextAlign.right, style: h())), SizedBox(width: 74, child: Text('ব্যালেন্স', textAlign: TextAlign.right, style: h()))]),
        if (rows.isEmpty) const PEmpty('এই সময়ে কোনো লেনদেন নেই।'),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 300),
          child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            for (final r in rows)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 9), decoration: const BoxDecoration(border: Border(top: BorderSide(color: PC.line))),
                child: Row(children: [
                  SizedBox(width: 48, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(dShort(r['date']).split(' ').first, style: nt(15, h: 1.1)), Text(dShort(r['date']).split(' ').last, style: hs(10.5, color: PC.mut))])),
                  Expanded(child: Text(bn(r['text']), style: hs(12.5, w: w6))),
                  SizedBox(width: 82, child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    if (num0(r['bill']) > 0) Text(tks(r['bill']), style: nt(13, color: PC.red)),
                    if (num0(r['pay']) > 0) Text(tkp(-num0(r['pay'])), style: nt(13, color: PC.green)),
                  ])),
                  SizedBox(width: 74, child: Text(tkp(r['bal']), textAlign: TextAlign.right, style: nt(13))),
                ]),
              ),
          ]),
        ),
        Row(children: [
          Expanded(child: PBig.line('💬 খাতা SMS', height: 46, size: 13.5, onTap: phone.isEmpty ? null : () async {
            final text = '${s['name']}: মোট বাকি ${tkp(due)} (${dateBn(todayYmd())})। ধন্যবাদ।';
            final ok = await launchUrl(Uri.parse('sms:$phone?body=${Uri.encodeComponent(text)}')).catchError((_) => false);
            if (!ok && c.mounted) pToast(c, 'SMS অ্যাপ খোলা যায়নি।', error: true);
          })),
          const SizedBox(width: 8),
          Expanded(child: PBig.line('🖨 প্রিন্ট', height: 46, size: 13.5, onTap: () => pPrint(c, [
                ReceiptLine(name, style: ReceiptStyle.title, center: true),
                ReceiptLine('${s['name']} · বাকির খাতা', center: true),
                ReceiptLine.rule(),
                for (final r in rows.reversed) ReceiptLine('${dShort(r['date'])} ${r['text']}', right: num0(r['bill']) - num0(r['pay']) >= 0 ? tks(num0(r['bill']) - num0(r['pay'])) : tkp(num0(r['bill']) - num0(r['pay']))),
                ReceiptLine.rule(),
                ReceiptLine('এখন বাকি', right: tkp(due), style: ReceiptStyle.bold),
              ]))),
        ]),
        if (due > 0 && can <= 0) const PNote('টাকা নেওয়ার আগে বাকি অনুমোদন ও ভ্যানের হিসাব শেষ করুন।'),
        PBig('💵 জমা নিন', color: PC.green, onTap: can <= 0 ? null : () {
          Navigator.pop(c);
          _pay(s);
        }),
      ]);
    });
  }

  Future<void> _pay(Map<String, dynamic> s) {
    final can = num0(s['payable']), due = num0(s['due']), amt = TextEditingController(text: plain(can));
    var how = 'cash';
    return pSheet(context, (c, set) {
      final v = typed(amt.text), bad = v > can + .004;
      var left = v;
      void put(double x) => set(() => amt.text = plain((x * 100).round() / 100));
      Widget quick(String t, double x) {
        final on = (v - x).abs() < .005;
        return Expanded(child: PBig(t, height: 44, size: 14, color: on ? PC.greenSoft : Colors.white, fg: on ? PC.green : PC.ink2, border: on ? PC.green : PC.line2, onTap: x > can + .004 ? null : () => put(x)));
      }

      return PCol([
        PSheetHead(lead: PAvatar(ini(s['name']), size: 48, bg: PC.amberSoft, fg: PC.amber), title: '${s['name']}', sub: 'বাকি ${tkp(due)}'),
        PMoneyBox(controller: amt, label: 'কত টাকা দিল?', onChanged: (_) => set(() {})),
        Row(children: [quick('পুরোটা', can), const SizedBox(width: 8), quick('অর্ধেক', (can / 2).roundToDouble()), const SizedBox(width: 8), quick('৳500', 500)]),
        PPick<String>(cols: 2, items: const [('cash', '💵 নগদ টাকা'), ('bkash', '📱 বিকাশ'), ('nagad', '📱 নগদ অ্যাপ'), ('bank', '🏦 ব্যাংক')], value: how, onTap: (x) => set(() => how = x)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(color: PC.tile, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('কোন বাকি থেকে কাটবে (পুরনো আগে)', style: hs(11.5, w: w7, color: PC.faint)),
            for (final o in pl(s['open']))
              Builder(builder: (_) {
                final cut = left < num0(o['remaining']) ? left : num0(o['remaining']);
                left -= cut;
                return PKv('${int0(o['age']) == 0 ? 'আজ' : '${o['age']} দিন আগে'} · ${tkp(o['remaining'])}', cut > 0 ? tkp(-cut) : '—', size: 13, color: cut > 0 ? PC.green : PC.faint);
              }),
          ]),
        ),
        if (due - can > .004) PNote.plain('${tkp(due - can)} এখনো অনুমোদন বা ভ্যানের হিসাবের অপেক্ষায়, এখন নেওয়া যাবে না।'),
        bad ? PNote.bad('এখন সর্বোচ্চ ${tkp(can)} নেওয়া যায়') : due - v < .005 ? const PNote.ok('✓ পুরো বাকি শোধ হবে') : PNote('আরও ${tkp(due - v)} বাকি থাকবে', center: true),
        PBig('জমা নিন · ${tkp(v)}', color: PC.green, onTap: v <= 0 || bad ? null : () async {
          final r = await pAct(c, () => pSend('POST', '/dues/shops/${s['id']}/collect', {'amount': v, 'method': how}), ok: '${s['name']} থেকে ${tkp(v)} জমা নেওয়া হলো');
          if (r == null) return;
          if (c.mounted) Navigator.pop(c);
          reload();
        }),
      ]);
    });
  }
}
