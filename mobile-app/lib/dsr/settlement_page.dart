import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../ui/common.dart';
import '../ui/dkit.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';
import 'expense_page.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

/// DM8 · হিসাব মিলাও (সেটেলমেন্ট): the trip's money breakdown, today's expenses, count the notes, submit.
class SettlementPage extends StatefulWidget {
  const SettlementPage({super.key});
  @override
  State<SettlementPage> createState() => _SettlementPageState();
}

class _SettlementPageState extends State<SettlementPage> {
  final Map<int, int> _count = {};
  final _note = TextEditingController();
  final _key = GlobalKey<AsyncBodyState>();
  static const _green = Color(0xFF12805C);
  /// Server's reason the trip cannot be handed in yet (due waiting for the partner / goods not back).
  String? _blocked;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  int _qty(Map<String, dynamic> n) => _count[int0(n['value'])] ?? int0(n['qty']);
  int _counted(List<Map<String, dynamic>> notes) => notes.fold(0, (a, n) => a + int0(n['value']) * _qty(n));

  Future<void> _submit(List<Map<String, dynamic>> notes, double net) async {
    // Deliveries still on the phone would be missing from the hand-in
    if (OfflineQueue.instance.ops.isNotEmpty) await busy(context, OfflineQueue.instance.flush);
    if (!mounted) return;
    final waiting = OfflineQueue.instance.ops.length;
    if (waiting > 0) {
      toast(context, '${bn(waiting)}টি এন্ট্রি এখনো ফোনে আছে, সার্ভারে যায়নি। নেট চালু করে সব পাঠান, তারপর হিসাব জমা দিন।', error: true);
      return;
    }
    final counted = _counted(notes);
    final diff = counted - net;
    final ok = await confirm(
      context, 'সেটেলমেন্ট জমা দেবেন?',
      body: 'জমা দেওয়ার কথা ${tk(net)}\nগুনে পেয়েছেন ${tk(counted)}\n${diff.abs() < 1 ? 'হিসাব মিলেছে ✓' : diff < 0 ? '${tk(-diff)} কম' : '${tk(diff)} বেশি'}',
      yes: 'জমা দিন');
    if (!ok || !mounted) return;
    final body = {
      'notes': {for (final n in notes) '${int0(n['value'])}': _qty(n)},
      'note': _note.text.trim(),
    };
    final r = await busy(context, () => ApiClient.send('POST', '/dsr/settlement', body: body, opId: ApiClient.newOpId()));
    if (r != null && mounted) {
      toast(context, (r['message'] ?? 'সেটেলমেন্ট জমা হয়েছে।').toString());
      _key.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: AsyncBody(
          key: _key,
          sky: true,
          load: () => loadCached('dsr_settlement_open', () => ApiClient.get('/dsr/settlement')),
          builder: (context, d, reload) {
            final trip = d['trip'] == null ? null : _m(d['trip']);
            final s = d['settlement'] == null ? null : _m(d['settlement']);
            _blocked = d['blocked']?.toString();
            final counts = s == null ? const <String, dynamic>{} : _m(s['counts']);
            final done = int0(counts['orders']) - int0(counts['pending']);
            return SkyBox(
              height: 250,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SkyHead(
                  leading: const SkyBack(),
                  kicker: trip == null ? 'ট্রিপ নেই' : 'ট্রিপ ${bn('${trip['code']}')} · ${bn(done)}টি দোকান শেষ',
                  title: 'হিসাব মিলাও (সেটেলমেন্ট)',
                ),
                const SizedBox(height: 14),
                if (trip == null || s == null)
                  const HEmpty('সেটেল করার মতো কোনো ট্রিপ নেই', body: 'ট্রিপ শেষ হলে এখানে হিসাব আসবে।')
                else
                  ..._body(trip, s),
              ]),
            );
          },
        ),
      ),
    );
  }

  Widget _ledger(String label, String value, {Color color = HC.ink, Widget? sub, bool first = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: HC.line))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: hs(13, w: w6)),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 5), child: sub),
          ])),
          const SizedBox(width: 10),
          Text(value, style: hs(14, w: w7, color: color, num: true)),
        ]),
      );

  /// Delivered over / commission per SR whose goods are on this trip (delivery, not order, O/C).
  void _showOc(List<Map<String, dynamic>> rows) {
    showHSheet<void>(context, builder: (c) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('SR অনুযায়ী ওভার / কমিশন', style: hs(17, w: w8)),
      Text('ডেলিভারি দেওয়ার পরের হিসাব', style: hs(12, color: HC.muted)),
      gap12,
      if (rows.isEmpty) Text('কোনো SR-এর মাল নেই।', style: hs(13, color: HC.muted)),
      for (final r in rows)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${r['sr_name']}', style: hs(14.5, w: w7)),
              Text('${r['area'] ?? ''} · ${bn(int0(r['shops']))}টি দোকান', style: hs(11.5, color: HC.muted, num: true)),
              Text('ওভার ${sMoney(num0(r['over']))} · কমিশন ${sMoney(num0(r['commission']))}', style: hs(11.5, color: HC.muted, num: true)),
            ])),
            Text(sMoney(num0(r['delivery_oc'])), style: hs(16, w: w8, color: num0(r['delivery_oc']) < 0 ? HC.red : HC.blue, num: true)),
          ]),
        ),
      Container(
        padding: const EdgeInsets.only(top: 10),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.line))),
        child: Row(children: [
          Expanded(child: Text('মোট', style: hs(14, w: w7))),
          Text(sMoney(rows.fold<double>(0, (a, r) => a + num0(r['delivery_oc']))), style: hs(18, w: w8, num: true)),
        ]),
      ),
    ]));
  }

  Widget _pill(String t, bool dark) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: dark ? HC.ink : HC.bg, borderRadius: BorderRadius.circular(999)),
        child: Text(t, style: hs(10, color: dark ? Colors.white : HC.muted, num: true)),
      );

  List<Widget> _body(Map<String, dynamic> trip, Map<String, dynamic> s) {
    final sum = _m(s['summary']);
    final counts = _m(s['counts']);
    final notes = (s['notes'] as List).map(_m).toList();
    final cash = s['cash'] == null ? null : _m(s['cash']);
    final status = '${trip['settlement_status'] ?? ''}';
    final editable = trip['editable'] == true;
    final blocked = '${_blocked ?? ''}';
    final pending = int0(counts['pending']) + (blocked.isNotEmpty ? 1 : 0); // any block keeps the submit buttons off
    final net = num0(sum['net_pay']);
    final dues = (s['due_details'] as List?)?.map(_m).toList() ?? [];
    final readySale = num0(sum['ready_sale']), priorDue = num0(sum['prior_due_collected']), oc = num0(sum['delivery_oc']);
    final counted = _counted(notes);
    final diff = counted - net;
    final ok = diff.abs() < 1; // whole taka only: paisa is not a gap

    if (!editable) {
      return [
        Container(
          padding: const EdgeInsets.fromLTRB(20, 30, 20, 24),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: HC.lift),
          child: Column(children: [
            Container(width: 72, height: 72, decoration: const BoxDecoration(color: _green, shape: BoxShape.circle),
                child: const Center(child: Svg('<polyline points="20 6 9 17 4 12"/>', size: 32, color: Colors.white, stroke: 3))),
            const SizedBox(height: 12),
            Text(trip['status_key'] == 'settled' ? 'ট্রিপ সেটেল হয়ে গেছে' : 'ট্রিপ সেটেলের জন্য পাঠানো হয়েছে', textAlign: TextAlign.center, style: hs(20, w: w7)),
            const SizedBox(height: 6),
            Text('${tk(cash?['counted'] ?? counted)} জমা · পার্টনার কনফার্ম করলে ট্রিপ বন্ধ হবে', textAlign: TextAlign.center, style: hs(13, color: HC.muted, num: true)),
            const SizedBox(height: 16),
            HBtn('হোমে যান', kind: HBtnKind.dark, expand: false, height: 50, onTap: () => Navigator.of(context).popUntil((r) => r.isFirst)),
          ]),
        ),
      ];
    }

    Widget noteCell(Map<String, dynamic> n) {
      final v = int0(n['value']);
      final q = _qty(n);
      Widget b(String t, bool plus) => GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _count[v] = (q + (plus ? 1 : -1)).clamp(0, 99999));
            },
            child: Container(
              width: 26, height: 26, alignment: Alignment.center,
              decoration: BoxDecoration(color: plus ? HC.ink : Colors.white, borderRadius: BorderRadius.circular(7)),
              child: Text(t, style: hs(14, color: plus ? Colors.white : HC.ink, h: 1)),
            ),
          );
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Container(
            constraints: const BoxConstraints(minWidth: 46),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
            child: Text('৳${bn(v)}', textAlign: TextAlign.center, style: hs(12, w: w8, num: true)),
          ),
          const Spacer(),
          b('−', false),
          GestureDetector(
            onTap: () async {
              final c = TextEditingController(text: '$q');
              final r = await showDialog<int>(context: context, builder: (ctx) => AlertDialog(
                    title: Text('৳${bn(v)} নোট কয়টি?', style: hs(15, w: w7)),
                    content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, textAlign: TextAlign.center,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: hs(22, w: w8, num: true)),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বাতিল')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text) ?? 0), child: const Text('ঠিক আছে')),
                    ],
                  ));
              if (r != null && mounted) setState(() => _count[v] = r);
            },
            child: SizedBox(width: 30, child: Text(bn(q), textAlign: TextAlign.center, style: hs(13, w: w7, num: true))),
          ),
          b('+', true),
        ]),
      );
    }

    return [
      if (status == 'returned')
        Padding(padding: const EdgeInsets.only(bottom: 12), child: DBanner('পার্টনার ফেরত পাঠিয়েছেন${'${trip['review_note'] ?? ''}'.isNotEmpty ? ': ${trip['review_note']}' : ''}। যাচাই করে পুনরায় জমা দিন।', returned: true))
      else if (pending > 0)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: DBanner('এখনো ${bn(pending)}টি দোকান বাকি (নীল) আছে। জমা দেওয়ার আগে সব দোকান ডেলিভারি বা বাতিল করুন।'))
      else if (blocked.isNotEmpty)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: DBanner(blocked)),
      Container(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: HC.lift),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('হিসাবের বিবরণ', style: hs(16, w: w7)),
                Text('${bn('${trip['code']}')} · ${bn(int0(counts['orders']))}টি অর্ডার (${bn(int0(counts['cancelled']))}টি বাতিল)', style: hs(11, color: HC.muted, num: true)),
              ])),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: HC.soft, borderRadius: BorderRadius.circular(999)),
                child: Text(dateBn('${trip['date']}'), style: hs(11, w: w7, color: HC.blue, num: true)),
              ),
            ]),
          ),
          _ledger('মোট লোড মূল্য', tk(sum['total_load']), first: true),
          _ledger('মোট বিক্রি (বিক্রয়মূল্য)', tk(sum['total_sales_sr']),
              sub: Wrap(spacing: 6, runSpacing: 4, children: [_pill('বেজ দর ${tk(sum['total_sales_base'])}', false), _pill('SR দর ${tk(sum['total_sales_sr'])}', true)])),
          if (readySale > 0) _ledger('রেডি সেল (+)', '+${tk(readySale)}', color: HC.blue),
          if (priorDue > 0) _ledger('আগের বাকি আদায় (+)', '+${tk(priorDue)}', color: HC.blue),
          _ledger('ফেরত মালের মূল্য', tk(sum['return_amount']), color: HC.ink2),
          _ledger('ড্যামেজ পণ্য (−)', '−${tk(sum['damaged_amount'])}', color: HC.red,
              sub: num0(sum['damage_credit']) > 0 ? Text('আরও ${tk(sum['damage_credit'])} বিলের চেয়ে বেশি · দোকানের পরের বিলে কাটবে', style: hs(11, color: HC.muted, num: true)) : null),
          if (num0(sum['credit_used']) > 0) _ledger('দোকানের আগের জমা কাটা (−)', '−${tk(sum['credit_used'])}', color: HC.red),
          if (num0(sum['shop_advance']) > 0) _ledger('দোকানের অগ্রিম (+)', '+${tk(sum['shop_advance'])}', color: HC.blue),
          _ledger('দৈনিক খরচ (−)', '−${tk(sum['daily_expenses'])}', color: HC.red),
          _ledger('ডেলিভারি O/C (ওভার / কমিশন)', sMoney(oc), color: oc < 0 ? HC.red : HC.blue,
              sub: GestureDetector(onTap: () => _showOc((s['sr_oc_rows'] as List?)?.map(_m).toList() ?? []), child: Text('SR অনুযায়ী দেখুন', style: hs(11, w: w6, color: HC.blue)))),
          _ledger('দোকান বাকি (−)', '−${tk(sum['retailer_due'])}', color: HC.red,
              sub: GestureDetector(onTap: () => _showDues(dues), child: Text('বিস্তারিত দেখুন (${bn(dues.length)})', style: hs(11, w: w6, color: HC.blue)))),
          Container(
            padding: const EdgeInsets.only(top: 10),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.ink, width: 1.5))),
            child: Row(children: [
              Expanded(child: Text('ক্যাশ জমা (Net Pay)', style: hs(14, w: w7))),
              Text(tk(net), style: hs(24, w: w8, color: HC.blue, num: true)),
            ]),
          ),
        ]),
      ),
      gap12,
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: HC.line)),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('আজকের খরচ', style: hs(14, w: w7)),
            Text(tk(sum['daily_expenses']), style: hs(13, color: HC.muted, num: true)),
          ])),
          GestureDetector(
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const DPage(kicker: 'ট্রিপের খরচ', title: 'আজকের খরচ', child: ExpensePage())))
                .then((_) => _key.currentState?.reload()),
            child: Container(
              height: 30, padding: const EdgeInsets.symmetric(horizontal: 10), alignment: Alignment.center,
              decoration: BoxDecoration(color: HC.soft, borderRadius: BorderRadius.circular(9)),
              child: Text('+ খরচ', style: hs(12, w: w7, color: HC.blue)),
            ),
          ),
        ]),
      ),
      gap12,
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: HC.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('টাকা গুনুন', style: hs(14, w: w7)),
          const SizedBox(height: 8),
          for (var i = 0; i < notes.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Expanded(child: noteCell(notes[i])),
                const SizedBox(width: 12),
                Expanded(child: i + 1 < notes.length ? noteCell(notes[i + 1]) : const SizedBox()),
              ]),
            ),
          const SizedBox(height: 4),
          TextField(
            controller: _note, maxLength: 255, style: hs(13.5),
            decoration: InputDecoration(
              hintText: 'পার্টনারের জন্য নোট (ঐচ্ছিক)', hintStyle: hs(13, color: HC.faint), isDense: true, counterText: '',
              filled: true, fillColor: HC.bg, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: HC.blue)),
            ),
          ),
        ]),
      ),
      gap12,
      Container(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), boxShadow: HC.liftSm),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: ok ? const Color(0xFFE7F6EE) : HC.redSoft, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(child: Text('গোনা ${tk(counted)}', style: hs(14, w: w7, color: ok ? _green : HC.red, num: true))),
              Text(ok ? 'মিলে গেছে ✓' : (diff < 0 ? '${tk(-diff)} কম' : '${tk(diff)} বেশি'), style: hs(14, w: w7, color: ok ? _green : HC.red, num: true)),
            ]),
          ),
          const SizedBox(height: 10),
          if (ok)
            HBtn('জমা দিন · ${tk(counted)}', kind: HBtnKind.blue, height: 54, onTap: pending > 0 ? null : () => _submit(notes, net))
          else
            GestureDetector(
              onTap: pending > 0 ? null : () => _submit(notes, net),
              child: Container(
                height: 54, alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: pending > 0 ? HC.line2 : HC.red, width: 1.5)),
                child: Text('না মিললেও পাঠান (নোট সহ)', style: hs(16, w: w7, color: pending > 0 ? HC.faint : HC.red)),
              ),
            ),
        ]),
      ),
    ];
  }

  void _showDues(List<Map<String, dynamic>> dues) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('দোকান বাকির তালিকা', style: hs(17, w: w7)),
              gap12,
              if (dues.isEmpty) Text('কোনো বাকি নেই।', style: hs(13, color: HC.muted)),
              for (final r in dues)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(children: [
                    Expanded(child: Text('${r['retailer']}', style: hs(14, w: w6))),
                    Text(tk(r['due']), style: hs(14, w: w7, color: HC.red, num: true)),
                  ]),
                ),
              gap12,
              HBtn('বন্ধ', kind: HBtnKind.line, height: 46, onTap: () => Navigator.pop(c)),
            ]),
          ),
        ),
      );
}
