import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';
import 'delivery_page.dart' show statusBn;
import 'ready_sale_page.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

String _fmt(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);

class _Item {
  _Item(Map<String, dynamic> j, bool pending)
      : productId = int0(j['product_id']),
        name = '${j['name']}',
        unit = unitBn('${j['unit_type'] ?? ''}'),
        qpu = int0(j['qty_per_unit']) < 1 ? 1 : int0(j['qty_per_unit']),
        ordered = int0(j['ordered_qty']),
        stock = int0(j['stock']),
        vanNeed = int0(j['van_need']),
        srRate = num0(j['sr_rate']),
        baseRate = num0(j['base_rate']) {
    qty = pending ? full : int0(j['qty']);
  }
  final int productId, qpu;
  final String name, unit;
  final int ordered, stock;
  /// Pieces all waiting shops ordered together, when the van does not hold that many (else 0).
  final int vanNeed;
  final double srRate, baseRate;
  late int qty;
  int get full => ordered < stock ? ordered : stock;
  void set(int v) => qty = v < 0 ? 0 : (v > stock ? stock : v);
  String q(int pcs) => qtyBn(pcs, qpu, unit);
}

class _Order {
  _Order(Map<String, dynamic> j, bool pending)
      : id = int0(j['id']),
        companyId = int0(j['company_id']),
        code = '${j['order_code']}',
        company = '${j['name']}',
        sr = '${j['sr']}',
        cancelled = j['cancelled'] == true,
        reason = cancelReasonBn(j['cancel_reason']?.toString()),
        orderedAt = j['ordered_at']?.toString(),
        deliveredAt = j['delivered_at']?.toString(),
        items = (j['items'] as List).map((e) => _Item(_m(e), pending)).toList();
  final int id, companyId;
  final String code, company, sr;
  final String? orderedAt, deliveredAt;
  bool cancelled;
  String reason;
  final List<_Item> items;
  double get gross => cancelled ? 0 : items.fold(0, (a, i) => a + i.qty * i.srRate);
  double get orderedValue => items.fold(0, (a, i) => a + i.ordered * i.srRate);
}

/// DMD — one shop's delivery: per company cards (✕ cancels that company with a reason), product rows open a
/// carton + loose-piece editor, ড্যামেজ sheet, slip, then the payment sheet. Saving shows DM4 (delivered + undo);
/// works offline through the queue.
class StopPage extends StatefulWidget {
  const StopPage({super.key, required this.stop, required this.reasons, required this.editable, required this.damageProducts, this.vanStock = const []});
  final Map<String, dynamic> stop;
  final List<String> reasons;
  final bool editable;
  final List<Map<String, dynamic>> damageProducts;
  final List<Map<String, dynamic>> vanStock;
  @override
  State<StopPage> createState() => _StopPageState();
}

class _StopPageState extends State<StopPage> {
  late final List<_Order> _orders;
  /// Ready sales made at this shop (already paid on the spot; shown, not edited here).
  late final List<Map<String, dynamic>> _ready;
  late List<Map<String, dynamic>> _damages;
  String _cancelReason = '';

  Map<String, dynamic> get _s => widget.stop;
  bool get _pending => _s['status'] == 'Pending';
  bool get _can => widget.editable && _s['editable'] != false;
  double get _oldDue => num0(_s['existing_due']);

  @override
  void initState() {
    super.initState();
    _orders = (_s['companies'] as List).map(_m).where((c) => c['ready_sale'] != true).map((c) => _Order(c, _pending)).toList();
    _ready = (_s['companies'] as List).map(_m).where((c) => c['ready_sale'] == true).toList();
    _damages = (_s['damages'] as List?)?.map(_m).toList() ?? [];
    _cancelReason = cancelReasonBn('${_s['cancel_reason'] ?? ''}');
  }

  double get _gross => _orders.fold(0, (a, o) => a + o.gross);
  double get _damage => _damages.fold(0, (a, d) => a + num0(d['amount']));
  double get _afterDamage => (_gross - _damage).clamp(0, double.infinity).toDouble();
  /// Earlier damage / cash above a bill: comes off this bill.
  double get _credit => num0(_s['credit']).clamp(0, _afterDamage).toDouble();
  double get _shouldPay => _afterDamage - _credit;
  /// Cash taken at the memos of this stop (ready sales are separate).
  double get _orderPaid => num0(_s['order_paid'] ?? _s['paid_amount']);
  double get _over => _orders.fold(0, (a, o) => a + (o.cancelled ? 0 : o.items.fold<double>(0, (b, i) => b + i.qty * (i.srRate - i.baseRate))));

  /// Sell van stock to this shop on the spot; on success close so the stop reloads with the new ready-sale card.
  Future<void> _readySale() async {
    final shop = {'id': int0(_s['id']), 'name': '${_s['retailer_name']}', 'phone': _s['phone'], 'address': _s['address']};
    final v = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ReadySalePage(vanStock: widget.vanStock, shop: shop)));
    if (v == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _cancelOrder(_Order o) async {
    final picked = await _reasonSheet('${o.company}-এর সব পণ্য কেন বাতিল?');
    if (picked == null) return;
    setState(() {
      o.cancelled = true;
      o.reason = picked;
      for (final i in o.items) {
        i.set(0);
      }
      _cancelReason = picked;
    });
    if (mounted) toast(context, '${o.company} বাতিল হলো · $picked');
  }

  Future<String?> _reasonSheet(String title) {
    var chosen = widget.reasons.isEmpty ? 'অন্যান্য' : widget.reasons.first;
    final note = TextEditingController();
    return showHSheet<String>(context, builder: (c) => StatefulBuilder(
      builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        _sheetHead(c, '<circle cx="12" cy="12" r="9"/><path d="M5.6 5.6l12.8 12.8"/>', HC.redSoft2, HC.red2, title, 'একটি কারণ বেছে নিন — দোকান ও SR দেখতে পাবে'),
        gap16,
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final r in widget.reasons)
            GestureDetector(
              onTap: () => set(() => chosen = r),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(color: chosen == r ? HC.red2 : HC.bg, borderRadius: BorderRadius.circular(999)),
                child: Text(cancelReasonBn(r), style: hs(13, w: w7, color: chosen == r ? Colors.white : HC.ink2)),
              ),
            ),
        ]),
        gap12,
        TextField(controller: note, style: hs(14), decoration: InputDecoration(hintText: 'নোট (ঐচ্ছিক)', hintStyle: hs(14, color: HC.faint), filled: true, fillColor: HC.bg, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none))),
        gap16,
        Row(children: [
          SizedBox(width: 96, child: HBtn('না', kind: HBtnKind.line, height: 56, radius: 18, onTap: () => Navigator.pop(c))),
          const SizedBox(width: 10),
          Expanded(child: _redBtn('হ্যাঁ, বাতিল', () => Navigator.pop(c, note.text.trim().isEmpty ? chosen : '$chosen (${note.text.trim()})'))),
        ]),
      ]),
    ));
  }

  Future<void> _pay() async {
    final paid = await showHSheet<double>(context, builder: (_) => _PaySheet(
          name: '${_s['retailer_name']}', goods: _gross, damage: _damage, credit: _credit, bill: _shouldPay, oldDue: _oldDue,
          advance: num0(_s['advance']),
          initial: _pending ? _shouldPay : _orderPaid, initialOld: _pending ? 0 : num0(_s['old_due_collected'])));
    if (paid == null || !mounted) return;
    await _save(paid);
  }

  /// Sends the stop to the server (or the offline queue) and shows the result page.
  Future<void> _save(double paid) async {
    final body = {
      'orders': [
        for (final o in _orders)
          {
            'id': o.id,
            'cancelled': o.cancelled,
            'items': [for (final i in o.items) {'product_id': i.productId, 'pcs': o.cancelled ? 0 : i.qty}],
          }
      ],
      'damages': [
        for (final d in _damages)
          if (!_orders.any((o) => o.cancelled && o.id == int0(d['order_id'])))
            {'order_id': int0(d['order_id']), 'product_id': int0(d['product_id']), 'pcs': int0(d['pcs'])}
      ],
      'paid': paid,
      'use_credit': true,
      'cancel_reason': _orders.any((o) => o.cancelled) ? _cancelReason : '',
    };
    final r = await busy(context, () => OfflineQueue.write('POST', '/dsr/stops/${_s['id']}', body: body, label: '${_s['retailer_name']}-এর ডেলিভারি'));
    if (r == null || !mounted) return;
    HapticFeedback.heavyImpact();
    final newDue = (_shouldPay - (paid < _shouldPay ? paid : _shouldPay)).clamp(0, double.infinity).toDouble();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _DeliveredPage(
          stop: _s, orders: _orders, paid: paid, queued: r.queued, due: _orders.every((o) => o.cancelled) ? 0 : newDue,
          invoice: () => _invoice(paid),
        )));
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _reset() async {
    if (!await confirm(context, 'ডেলিভারি পূর্বাবস্থায় নেবেন?', body: 'দোকানটি আবার "বাকি আছে" তালিকায় যাবে।', yes: 'হ্যাঁ', danger: true)) return;
    if (!mounted) return;
    final r = await busy(context, () => ApiClient.send('POST', '/dsr/stops/${_s['id']}/reset', opId: ApiClient.newOpId()));
    if (r != null && mounted) {
      toast(context, (r['message'] ?? 'হয়েছে।').toString());
      Navigator.pop(context, true);
    }
  }

  /// Partner's answer to the due asked at this shop (null = no due asked).
  Map<String, dynamic>? get _req => _s['due_request'] is Map ? _m(_s['due_request']) : null;

  /// The shop has due: ask the partner to allow it.
  Future<void> _ask() async {
    final r = await busy(context, () => ApiClient.send('POST', '/dsr/stops/${_s['id']}/due-request', opId: ApiClient.newOpId()));
    if (r != null && mounted) {
      toast(context, (r['message'] ?? 'অনুরোধ পাঠানো হয়েছে।').toString());
      Navigator.pop(context, true);
    }
  }

  /// Partner refused the due: the DSR confirms the goods are back in the van.
  Future<void> _returned() async {
    if (!await confirm(context, 'সব মাল ভ্যানে ফেরত এনেছেন?', body: 'দোকান থেকে এই অর্ডারের সব মাল ফেরত এনে, দোকানের দেওয়া টাকা ফেরত দিয়ে তারপর চাপুন।', yes: 'হ্যাঁ, এনেছি')) return;
    if (!mounted) return;
    final r = await busy(context, () => ApiClient.send('POST', '/dsr/stops/${_s['id']}/returned', opId: ApiClient.newOpId()));
    if (r != null && mounted) {
      toast(context, (r['message'] ?? 'হয়েছে।').toString());
      Navigator.pop(context, true);
    }
  }

  /// DM7 — what was ordered vs. taken and the cash.
  void _invoice(double paid) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _InvoiceSheet(stop: _s, orders: _orders, paid: paid)));

  /// Cancels every company of the stop with one reason (design: "বাতিল" next to পরিশোধ).
  Future<void> _cancelAll() async {
    final picked = await _reasonSheet('পুরো অর্ডার কেন বাতিল?');
    if (picked == null) return;
    setState(() {
      for (final o in _orders) {
        o.cancelled = true;
        o.reason = picked;
        for (final i in o.items) {
          i.set(0);
        }
      }
      _cancelReason = picked;
    });
    // Whole shop cancelled: save right away, nothing to collect
    await _save(0);
  }

  /// Carton + loose-piece editor for one product line.
  Future<void> _editItem(_Item i) async {
    var q = i.qty;
    final ok = await showHSheet<bool>(context, builder: (c) => StatefulBuilder(builder: (c, set) {
      void step(int d) {
        final v = q + d;
        if (v > i.stock) {
          toast(context, 'ভ্যানে ${i.name}-এর মাত্র ${i.q(i.stock)} আছে।', error: true);
          return;
        }
        HapticFeedback.selectionClick();
        set(() => q = v < 0 ? 0 : v);
      }

      final less = q < i.ordered;
      final c1 = less ? HC.red2 : HC.blue;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          _tile(i.name, 64),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(18, w: w8)),
            Text('অর্ডার ${i.q(i.ordered)} · ${tk(i.srRate)}/পিস', style: hs(12.5, color: HC.muted, num: true)),
          ])),
          _close(c),
        ]),
        gap16,
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFE6EBF4), width: 1.5)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text('দিচ্ছেন', style: hs(13, color: HC.muted))),
              Text(i.q(q), style: hs(19, w: w8, color: c1, num: true)),
            ]),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(minHeight: 8, value: i.ordered == 0 ? 1 : (q / i.ordered).clamp(0, 1).toDouble(),
                  backgroundColor: const Color(0xFFEEF1F6), color: less ? HC.red2 : HC.green),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(less ? '${i.q(i.ordered - q)} কম' : '✓ পুরো অর্ডার', style: hs(12.5, w: w7, color: less ? HC.red2 : HC.green, num: true))),
              if (less)
                GestureDetector(
                  onTap: () => set(() => q = i.full),
                  child: Container(
                    height: 30, padding: const EdgeInsets.symmetric(horizontal: 12), alignment: Alignment.center,
                    decoration: BoxDecoration(color: HC.soft, borderRadius: BorderRadius.circular(999)),
                    child: Text('↺ পুরো অর্ডার', style: hs(12, w: w7, color: HC.sky)),
                  ),
                ),
            ]),
          ]),
        ),
        if (i.qpu > 1 && i.ordered >= i.qpu) ...[
          gap12,
          _stepRow(i.unit, '${bn(1)} ${i.unit} = ${bn(i.qpu)} পিস', q ~/ i.qpu, () => step(-i.qpu), () => step(i.qpu)),
        ],
        gap12,
        _stepRow(i.qpu > 1 ? 'খোলা পিস' : 'পিস', null, i.qpu > 1 ? q % i.qpu : q, () => step(-1), () => step(1)),
        gap16,
        HBtn('ঠিক আছে · ${i.q(q)} · ${tk(q * i.srRate)}', kind: HBtnKind.sky, height: 56, radius: 18, onTap: () => Navigator.pop(c, true)),
      ]);
    }));
    if (ok == true && mounted) {
      setState(() => i.set(q));
      toast(context, 'পরিমাণ আপডেট হয়েছে · ${i.q(i.qty)}');
    }
  }

  /// ড্যামেজ ফেরত: pick a company, then pieces per product; the amount comes off the bill.
  Future<void> _damageSheet() async {
    final rate = {for (final p in widget.damageProducts) int0(p['id']): num0(p['rate'])};
    final pcs = <int, int>{for (final d in _damages) int0(d['product_id']): int0(d['pcs'])};
    final cos = <int, String>{};
    for (final p in widget.damageProducts) {
      cos.putIfAbsent(int0(p['company_id']), () => '${p['company'] ?? ''}');
    }
    // Start on a company this shop ordered from
    var co = _orders.map((o) => o.companyId).firstWhere(cos.containsKey, orElse: () => cos.keys.first);
    final r = await showHSheet<String>(context, builder: (c) => StatefulBuilder(builder: (c, set) {
      final amt = pcs.entries.fold<double>(0, (a, e) => a + e.value * (rate[e.key] ?? 0));
      final rows = widget.damageProducts.where((p) => int0(p['company_id']) == co).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        _sheetHead(c, '<path d="M3 8l9-4 9 4v9l-9 4-9-4z"/><path d="M3 8l9 4 9-4M12 12v9"/>', HC.redSoft2, HC.red2, 'ড্যামেজ ফেরত', 'নষ্ট মাল ভ্যানে নিন · বিল থেকে নিজে বাদ যাবে'),
        gap16,
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final e in cos.entries) ...[
              Builder(builder: (_) {
                final on = e.key == co;
                final n = widget.damageProducts.where((p) => int0(p['company_id']) == e.key).fold<int>(0, (a, p) => a + (pcs[int0(p['id'])] ?? 0));
                return GestureDetector(
                  onTap: () => set(() => co = e.key),
                  child: Container(
                    height: 40, padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: on ? HC.redSoft2 : Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? HC.red2 : HC.outer, width: 1.5)),
                    child: Row(children: [
                      Text(e.value, style: hs(14, w: w7, color: on ? HC.red2 : HC.ink2)),
                      if (n > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          constraints: const BoxConstraints(minWidth: 20), height: 20, padding: const EdgeInsets.symmetric(horizontal: 6), alignment: Alignment.center,
                          decoration: BoxDecoration(color: HC.red2, borderRadius: BorderRadius.circular(999)),
                          child: Text(bn(n), style: hs(11, w: w7, color: Colors.white, num: true, h: 1)),
                        ),
                      ],
                    ]),
                  ),
                );
              }),
              const SizedBox(width: 8),
            ],
          ]),
        ),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: ListView(shrinkWrap: true, children: [
            for (final p in rows)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEF1F6)))),
                child: Row(children: [
                  Expanded(child: Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(14, w: w6))),
                  _sq('−', false, () => set(() {
                        final v = (pcs[int0(p['id'])] ?? 0) - 1;
                        if (v <= 0) {
                          pcs.remove(int0(p['id']));
                        } else {
                          pcs[int0(p['id'])] = v;
                        }
                      })),
                  SizedBox(width: 34, child: Text(bn(pcs[int0(p['id'])] ?? 0), textAlign: TextAlign.center, style: hs(17, w: w8, num: true))),
                  _sq('+', true, () => set(() => pcs[int0(p['id'])] = (pcs[int0(p['id'])] ?? 0) + 1)),
                ]),
              ),
          ]),
        ),
        gap12,
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: HC.redSoft2, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Expanded(child: Text('বিল থেকে বাদ', style: hs(14, w: w6, color: HC.red2))),
            Text('−${tk(amt)}', style: hs(20, w: w8, color: HC.red2, num: true)),
          ]),
        ),
        gap12,
        Row(children: [
          SizedBox(width: 96, child: HBtn('মুছুন', kind: HBtnKind.white, height: 56, radius: 18, onTap: () => Navigator.pop(c, 'clear'))),
          const SizedBox(width: 10),
          Expanded(child: _redBtn('জমা দিন', () => Navigator.pop(c, 'ok'))),
        ]),
      ]);
    }));
    if (r == null || !mounted) return;
    final names = {for (final p in widget.damageProducts) int0(p['id']): '${p['name']}'};
    setState(() => _damages = r == 'clear'
        ? []
        : [
            for (final e in pcs.entries)
              if (e.value > 0) {'order_id': 0, 'product_id': e.key, 'name': names[e.key] ?? 'পণ্য', 'pcs': e.value, 'amount': e.value * (rate[e.key] ?? 0)}
          ]);
    toast(context, r == 'clear' ? 'ড্যামেজ মুছে ফেলা হলো' : _damage > 0 ? 'ড্যামেজ ${tk(_damage)} বিল থেকে বাদ হলো' : 'কোনো ড্যামেজ নেই');
  }

  Widget _sq(String t, bool plus, VoidCallback on) => GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          on();
        },
        child: Container(
          width: 36, height: 36, alignment: Alignment.center,
          decoration: BoxDecoration(color: plus ? HC.red2 : HC.bg, borderRadius: BorderRadius.circular(11)),
          child: Text(t, style: hs(18, w: w7, color: plus ? Colors.white : HC.red2, h: 1)),
        ),
      );

  Widget _stepRow(String label, String? sub, int v, VoidCallback minus, VoidCallback plus) {
    Widget b(String t, bool p, VoidCallback on) => GestureDetector(
          onTap: on,
          child: Container(
            width: 44, height: 44, alignment: Alignment.center,
            decoration: BoxDecoration(
                color: p ? HC.sky : Colors.white, borderRadius: BorderRadius.circular(14),
                border: p ? null : Border.all(color: const Color(0xFFDDE5F7), width: 1.5)),
            child: Text(t, style: hs(22, w: w7, color: p ? Colors.white : HC.sky, h: 1)),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: hs(16, w: w7)),
          if (sub != null) Text(sub, style: hs(12, color: HC.muted, num: true)),
        ])),
        b('−', false, minus),
        SizedBox(width: 44, child: Text(bn(v), textAlign: TextAlign.center, style: hs(24, w: w8, num: true))),
        b('+', true, plus),
      ]),
    );
  }

  Widget _redBtn(String t, VoidCallback on) => GestureDetector(
        onTap: on,
        child: Container(
          height: 56, alignment: Alignment.center,
          decoration: BoxDecoration(color: HC.red2, borderRadius: BorderRadius.circular(18),
              boxShadow: const [BoxShadow(color: Color(0x66E5322D), blurRadius: 24, offset: Offset(0, 12), spreadRadius: -12)]),
          child: Text(t, style: hs(16, w: w8, color: Colors.white)),
        ),
      );

  static Widget _close(BuildContext c) => Semantics(
        button: true, label: 'বন্ধ',
        child: GestureDetector(
          onTap: () => Navigator.pop(c),
          child: Container(width: 38, height: 38, decoration: const BoxDecoration(color: HC.bg, shape: BoxShape.circle),
              child: const Center(child: Svg('<path d="M6 6l12 12M18 6L6 18"/>', size: 16, color: HC.ink, stroke: 2.4))),
        ),
      );

  static Widget _sheetHead(BuildContext c, String icon, Color bg, Color fg, String title, String sub) => Row(children: [
        Container(width: 48, height: 48, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(15)),
            child: Center(child: Svg(icon, size: 24, color: fg, stroke: 2))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: hs(18, w: w8)),
          Text(sub, style: hs(12.5, color: const Color(0xFF6B7486))),
        ])),
        _close(c),
      ]);

  /// Product tile: first letter on a soft colour picked from the name.
  static Widget _tile(String name, double size) {
    const tints = [(Color(0xFFFFF6DB), Color(0xFFA35A00)), (Color(0xFFFBEEDD), Color(0xFFD9480F)), (Color(0xFFE8F1FD), Color(0xFF1E6FD9)), (Color(0xFFE3F5EA), Color(0xFF15803D))];
    final t = tints[name.runes.fold<int>(7, (a, r) => (a * 31 + r) & 0x7fffffff) % tints.length];
    return Container(
      width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(color: t.$1, borderRadius: BorderRadius.circular(size * .3)),
      child: Text(String.fromCharCodes(name.trim().runes.take(1)), style: hs(size * .38, w: w8, color: t.$2, h: 1)),
    );
  }

  Widget _pill(String text, {required VoidCallback onTap, required String icon, bool white = false}) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 38, padding: EdgeInsets.fromLTRB(white ? 6 : 10, 0, 12, 0),
          decoration: BoxDecoration(color: white ? Colors.white : const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(12),
              boxShadow: white ? const [BoxShadow(color: Color(0x59000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -8)] : null),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (white)
              Container(width: 28, height: 28, decoration: BoxDecoration(color: HC.redSoft2, borderRadius: BorderRadius.circular(9)),
                  child: Center(child: Svg(icon, size: 18, color: HC.red2, stroke: 2)))
            else
              Svg(icon, size: 17, color: Colors.white, stroke: 1.9),
            SizedBox(width: white ? 7 : 6),
            Text(text, style: hs(13, w: white ? w8 : w7, color: white ? HC.red2 : Colors.white)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final status = '${_s['status']}';
    final allCancelled = _orders.isNotEmpty && _orders.every((o) => o.cancelled);
    final (chipT, chipBg, chipFg) = allCancelled
        ? ('বাতিল', HC.redSoft, HC.red)
        : switch (status) {
            'Delivered' => ('পরিশোধ ✓', Colors.white, HC.blue),
            'Due' || 'Partial' => ('বকেয়া', const Color(0x2EFFFFFF), Colors.white),
            'Cancelled' => ('বাতিল', HC.redSoft, HC.red),
            _ => ('বাকি', const Color(0x2EFFFFFF), Colors.white),
          };
    final name = '${_s['retailer_name']}';
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: Column(children: [
          Expanded(
            child: ListView(padding: EdgeInsets.fromLTRB(18, top + 14, 18, 20), children: [
              SkyBox(
                height: 200,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (!_pending && _can) ...[
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                      decoration: BoxDecoration(color: const Color(0xFFE3F5EA), borderRadius: BorderRadius.circular(14)),
                      child: Row(children: [
                        Container(width: 26, height: 26, alignment: Alignment.center, decoration: const BoxDecoration(color: HC.green, shape: BoxShape.circle),
                            child: Text('✓', style: hs(13, w: w8, color: Colors.white, h: 1))),
                        const SizedBox(width: 10),
                        Expanded(child: Text.rich(TextSpan(style: hs(13, w: w6, color: HC.green), children: [
                          const TextSpan(text: 'সংরক্ষিত · '),
                          TextSpan(text: status == 'Delivered' ? 'পরিশোধ ✓' : statusBn(status), style: hs(13, w: w8, color: HC.green)),
                        ]))),
                        GestureDetector(
                          onTap: _reset,
                          child: Container(
                            height: 32, padding: const EdgeInsets.symmetric(horizontal: 12), alignment: Alignment.center,
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                            child: Text('↶ ফিরিয়ে নিন', style: hs(12, w: w7)),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(children: [
                    Container(
                      width: 46, height: 46, alignment: Alignment.center,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15),
                          boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 18, offset: Offset(0, 8), spreadRadius: -8)]),
                      child: Text(String.fromCharCodes(name.trim().runes.take(1)).toUpperCase(), style: hs(19, w: w8, color: HC.sky, h: 1)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(18, w: w7, color: Colors.white))),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(999)),
                          child: Text(chipT, style: hs(11, w: w7, color: chipFg)),
                        ),
                      ]),
                      if (_orders.isNotEmpty)
                        Text('SR · ${_orders.map((o) => o.sr).toSet().join(', ')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12, color: HC.onSky)),
                    ])),
                    const SizedBox(width: 8),
                    Semantics(
                      button: true, label: 'বন্ধ করুন',
                      child: GestureDetector(
                        onTap: () => Navigator.maybePop(context),
                        child: Container(width: 40, height: 40, decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x29FFFFFF)),
                            child: const Center(child: Svg('<path d="M18 6 6 18M6 6l12 12"/>', size: 18, color: Colors.white, stroke: 2.2))),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    if (_oldDue > 0)
                      Expanded(
                        child: Align(alignment: Alignment.centerLeft, child: Container(
                          height: 38, padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(color: const Color(0x2EFFD27A), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x73FFD27A))),
                          child: FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('আগের বাকি ', style: hs(12.5, w: w6, color: const Color(0xFFFFE2A8))),
                            Text(tk(_oldDue), style: hs(14, w: w8, color: const Color(0xFFFFD27A), num: true)),
                          ])),
                        )),
                      ),
                    if (_oldDue > 0) const SizedBox(width: 8) else const Spacer(),
                    _pill('স্লিপ', icon: '<path d="M6 2h12v20l-2-1.5-2 1.5-2-1.5-2 1.5-2-1.5L6 22z"/><path d="M9 7h6M9 11h6M9 15h4"/>',
                        onTap: () => showDialog<void>(context: context, barrierColor: const Color(0x8C0A1640), builder: (_) => _SlipDialog(stop: _s, orders: _orders, bill: _shouldPay, over: _over, paid: _pending ? 0 : _orderPaid))),
                    if (_can && widget.vanStock.any((p) => int0(p['available_pcs']) > 0)) ...[
                      const SizedBox(width: 8),
                      _pill('রেডি সেল', white: true, icon: '<path d="M13 2 4 14h7l-1 8 9-12h-7z"/>', onTap: _readySale),
                    ],
                    if (_can && widget.damageProducts.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      _pill('ড্যামেজ', white: true, icon: '<path d="M3 8l9-4 9 4v9l-9 4-9-4z"/><path d="M3 8l9 4 9-4M12 12v9"/><path d="M14.5 5.2l-1.6 3 2.2 1.2-1.7 2.8"/>', onTap: _damageSheet),
                    ],
                  ]),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (_req != null) ...[
                    dueRequestBox('${_req!['status']}', num0(_req!['due']), paid: num0(_req!['paid']), returned: _req!['returned'] == true,
                        note: _req!['note']?.toString(), onReturned: _req!['must_return'] == true && widget.editable ? _returned : null),
                    gap12,
                  ] else if (!_pending && num0(_s['due_amount']) > 0.009) ...[
                    dueRequestBox('none', num0(_s['due_amount']), onAsk: _can ? _ask : null),
                    gap12,
                  ],
                  for (final o in _orders) ...[_orderCard(o), gap12],
                  if (_ready.isNotEmpty) ...[_readyCard(), gap12],
                  if (allCancelled && _cancelReason.isNotEmpty) ...[
                    Text('কারণ: $_cancelReason', style: hs(12.5, w: w6, color: HC.red)),
                    gap12,
                  ],
                  if (_damages.isNotEmpty)
                    GestureDetector(
                      onTap: _can && widget.damageProducts.isNotEmpty ? _damageSheet : null,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFF6C7C4), width: 1.5)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          Row(children: [
                            Expanded(child: Text('ড্যামেজ ফেরত', style: hs(15, w: w7))),
                            Text('−${tk(_damage)}', style: hs(15, w: w8, color: HC.red2, num: true)),
                          ]),
                          for (final d in _damages)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Row(children: [
                                Expanded(child: Text('${d['name'] ?? d['product'] ?? 'পণ্য'}', style: hs(13, w: w6, color: HC.ink2))),
                                Text('${bn(d['pcs'])} পিস · ${tk(d['amount'])}', style: hs(12.5, w: w7, color: HC.red2, num: true)),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                ]),
              ),
            ]),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(18, 10, 18, 14 + MediaQuery.of(context).padding.bottom),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              boxShadow: [BoxShadow(color: Color(0x2E0A1640), blurRadius: 30, offset: Offset(0, -12), spreadRadius: -10)],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFE1E6EF), borderRadius: BorderRadius.circular(3)))),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('টাকা নিতে হবে', style: hs(13, w: w6, color: HC.muted)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 5, runSpacing: 4, children: [
                    if (_damage > 0) _chip('ড্যামেজ −${tk(_damage)}', HC.redSoft2, HC.red2),
                    if (_credit > 0) _chip('আগের জমা −${tk(_credit)}', const Color(0xFFE3F5EA), HC.green),
                    if (_oldDue > 0) _chip('আগের বাকি ${tk(_oldDue)} আলাদা', const Color(0xFFFFF4E5), const Color(0xFFB45309)),
                    if (_damage <= 0 && _oldDue <= 0 && _credit <= 0) _chip('ওভার ${sMoney(_over)}', HC.soft, HC.blue),
                  ]),
                ])),
                Text(tk(_shouldPay), style: hs(28, w: w8, color: HC.sky, num: true, h: 1.1)),
              ]),
              if (_can) ...[
                gap12,
                Row(children: [
                  SizedBox(width: 96, child: HBtn('বাতিল', kind: HBtnKind.line, height: 54, onTap: allCancelled ? null : _cancelAll)),
                  const SizedBox(width: 10),
                  Expanded(child: HBtn(_pending ? 'পরিশোধ · ${tk(_shouldPay)}' : 'পেমেন্ট আপডেট', kind: status == 'Delivered' && !_pending ? HBtnKind.dark : HBtnKind.blue, height: 54, onTap: _pay)),
                ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  static Widget _chip(String t, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(t, style: hs(11, w: w7, color: fg, num: true)),
      );

  Widget _readyCard() {
    final items = [for (final c in _ready) ...((c['items'] as List?) ?? const []).map(_m)];
    final total = items.fold<double>(0, (a, i) => a + int0(i['qty']) * num0(i['sr_rate']));
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFBFE3CC), width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text('রেডি সেল', style: hs(15, w: w7))),
          _chip('নগদ নেওয়া হয়েছে', const Color(0xFFE3F5EA), HC.green),
          const SizedBox(width: 8),
          Text(tk(total), style: hs(15, w: w8, color: HC.green, num: true)),
        ]),
        for (final c in _ready)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('${c['order_code'] ?? ''} · ${c['name'] ?? ''}', style: hs(11.5, color: HC.muted, num: true)),
          ),
        for (final i in items)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Expanded(child: Text('${i['name'] ?? 'পণ্য'}', style: hs(13, w: w6, color: HC.ink2))),
              Text('${bn(int0(i['qty']))} পিস · ${tk(int0(i['qty']) * num0(i['sr_rate']))}', style: hs(12.5, w: w7, num: true)),
            ]),
          ),
      ]),
    );
  }

  Widget _orderCard(_Order o) {
    final cancelled = o.cancelled;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: cancelled ? .55 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Color(0x0F0A1640), blurRadius: 18, offset: Offset(0, 6))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: Row(children: [
              Flexible(child: Text(o.company, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w7))),
              if (cancelled) ...[
                const SizedBox(width: 8),
                Flexible(child: _chip(o.reason.isEmpty ? 'বাতিল' : o.reason, HC.redSoft2, HC.red2)),
              ],
              const Spacer(),
              Text(tk(o.gross), style: hs(15, w: w7, num: true)),
              if (_can) ...[
                const SizedBox(width: 8),
                Semantics(
                  button: true, label: cancelled ? 'আবার নিন' : 'এই কোম্পানি বাতিল',
                  child: GestureDetector(
                    onTap: cancelled
                        ? () {
                            setState(() {
                              o.cancelled = false;
                              o.reason = '';
                              for (final i in o.items) {
                                i.qty = i.full;
                              }
                            });
                            toast(context, '${o.company} আবার নেওয়া হলো');
                          }
                        : () => _cancelOrder(o),
                    child: Container(
                      width: 30, height: 30, alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: cancelled ? HC.soft : HC.redSoft),
                      child: Text(cancelled ? '↺' : '✕', style: hs(13, w: w8, color: cancelled ? HC.blue : HC.red, h: 1)),
                    ),
                  ),
                ),
              ],
            ]),
          ),
          for (final i in o.items) _itemRow(i, cancelled),
        ]),
      ),
    );
  }

  Widget _itemRow(_Item i, bool cancelled) {
    final edit = _can && !cancelled;
    final less = i.qty < i.ordered;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: edit ? () => _editItem(i) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEF0F5)))),
        child: Row(children: [
          _tile(i.name, 48),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(13.5, w: w7)),
            const SizedBox(height: 2),
            Text(cancelled ? 'বাতিল' : i.q(i.qty), style: hs(12.5, w: w7, color: cancelled || less ? HC.red2 : HC.sky, num: true)),
            if (!cancelled && i.vanNeed > 0)
              Text('⚠ ভ্যানে কম: বাকি দোকানগুলোর লাগবে ${i.q(i.vanNeed)}, আছে ${i.q(i.stock)}', style: hs(11, color: HC.red, num: true))
            else if (!cancelled && i.stock < i.ordered)
              Text('ভ্যানে ${i.q(i.stock)}', style: hs(11, color: HC.red, num: true)),
          ])),
          const SizedBox(width: 8),
          Text(tk(i.qty * i.srRate), style: hs(14, w: w8, num: true)),
          if (edit) ...[
            const SizedBox(width: 8),
            Container(width: 30, height: 30, decoration: const BoxDecoration(color: HC.soft, shape: BoxShape.circle),
                child: const Center(child: Svg('<path d="M4 20h4L19 9l-4-4L4 16z"/>', size: 14, color: HC.sky, stroke: 2.2))),
          ],
        ]),
      ),
    );
  }
}

/// টাকা গ্রহণ — money for today's bill, and separately what the shop paid of its old due (never filled in by itself).
class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.name, required this.goods, required this.damage, required this.credit, required this.bill, required this.oldDue, required this.advance, required this.initial, required this.initialOld});
  final String name;
  final double goods, damage, credit, bill, oldDue, advance, initial, initialOld;
  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  late final _c = TextEditingController(text: _fmt(widget.initial.clamp(0, widget.bill).toDouble()));
  late final _o = TextEditingController(text: widget.initialOld > 0 ? _fmt(widget.initialOld) : '');

  double _typed(TextEditingController c) => double.tryParse(c.text) ?? 0;
  double get _forBill => _typed(_c).clamp(0, widget.bill).toDouble();
  bool get _full => widget.bill - _forBill < 0.009;
  /// Old due counts only once today's bill is fully paid (the server fills the bill first).
  double get _forOld => _full ? _typed(_o).clamp(0, widget.oldDue).toDouble() : 0;
  /// Cash already held above the bill (damage added after the shop had paid).
  double get _held => _full ? widget.advance : 0;
  double get _paid => _forBill + _forOld + _held;

  @override
  void dispose() {
    _c.dispose();
    _o.dispose();
    super.dispose();
  }

  void _set(double v) => setState(() => _c.text = _fmt(v));

  @override
  Widget build(BuildContext context) {
    final paid = _paid;
    final half = (widget.bill / 2).roundToDouble();
    final billDue = widget.bill - _forBill;
    final oldLeft = widget.oldDue - _forOld;
    final over = _typed(_c) > widget.bill + 0.009;
    final overOld = _typed(_o) > widget.oldDue + 0.009;
    Widget quick(String t, double v) {
      final on = (_forBill - v).abs() < 0.01;
      return Expanded(
        child: GestureDetector(
          onTap: () => _set(v),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 44, alignment: Alignment.center,
            decoration: BoxDecoration(color: on ? HC.soft : Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? HC.sky : HC.outer, width: 1.5)),
            child: Text(t, style: hs(13.5, w: w7, color: on ? HC.sky : HC.ink2)),
          ),
        ),
      );
    }

    Widget row(String k, String v, {Color? c, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(k, style: bold ? hs(13.5, w: w7) : hs(13.5, color: const Color(0xFF6B7486)))),
            Text(v, style: hs(bold ? 17 : 13.5, w: w7, color: c ?? HC.ink, num: true)),
          ]),
        );
    final ok = billDue <= 0.009;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Container(width: 48, height: 48, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0xFFE3F5EA), borderRadius: BorderRadius.circular(15)),
            child: Text('৳', style: hs(24, w: w8, color: HC.green, h: 1))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('টাকা গ্রহণ', style: hs(18, w: w8)),
          Text.rich(TextSpan(style: hs(12.5, color: const Color(0xFF6B7486)), children: [
            TextSpan(text: '${widget.name} · আজকের বিল '),
            TextSpan(text: tk(widget.bill), style: hs(12.5, w: w7, num: true)),
          ])),
        ])),
        _StopPageState._close(context),
      ]),
      gap16,
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          Text('আজকের বিলের জন্য পেলাম', style: hs(12.5, w: w6, color: const Color(0xFF6B7486))),
          TextField(
            controller: _c, onChanged: (_) => setState(() {}),
            textAlign: TextAlign.center,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
            style: hs(40, w: w8, num: true, h: 1.2),
            decoration: InputDecoration(
              prefixText: '৳ ', prefixStyle: hs(28, w: w7, color: HC.faint),
              border: InputBorder.none, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 4),
            ),
          ),
        ]),
      ),
      if (over) Padding(padding: const EdgeInsets.only(top: 6), child: Text('আজকের বিল ${tk(widget.bill)}${widget.oldDue > 0 ? ' · বেশি দিলে নিচে আগের বাকিতে লিখুন' : ''}', style: hs(12, w: w6, color: HC.red))),
      gap12,
      Row(children: [
        quick('পুরো বিল', widget.bill),
        const SizedBox(width: 8),
        quick('অর্ধেক', half),
        const SizedBox(width: 8),
        quick('কিছুই না', 0),
      ]),
      gap12,
      if (widget.oldDue > 0) ...[
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          decoration: BoxDecoration(color: const Color(0xFFFFF4E5), borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('আগের বাকি থেকে পেলাম', style: hs(13.5, w: w7, color: const Color(0xFFB45309))),
                Text('মোট আগের বাকি ${tk(widget.oldDue)}', style: hs(12, color: const Color(0xFFB45309), num: true)),
              ])),
              SizedBox(
                width: 116,
                child: TextField(
                  controller: _o, enabled: _full, onChanged: (_) => setState(() {}), textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  style: hs(18, w: w8, num: true),
                  decoration: InputDecoration(
                    hintText: '০', prefixText: '৳ ', isDense: true, filled: true, fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ),
            ]),
            if (!_full) Padding(padding: const EdgeInsets.only(top: 6), child: Text('আজকের বিল পুরো দিলে তবেই আগের বাকি নেওয়া যাবে।', style: hs(12, color: const Color(0xFFB45309)))),
            if (overOld) Padding(padding: const EdgeInsets.only(top: 6), child: Text('আগের বাকি ${tk(widget.oldDue)}-এর বেশি নেওয়া যাবে না।', style: hs(12, w: w6, color: HC.red))),
          ]),
        ),
        gap12,
      ],
      Container(
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFFEEF1F6), width: 1.5)),
        child: Column(children: [
          row('আজকের মাল', tk(widget.goods)),
          if (widget.damage > 0) row('ড্যামেজ ফেরত', '−${tk(widget.damage)}', c: HC.red2),
          if (widget.credit > 0) row('দোকানের আগের জমা', '−${tk(widget.credit)}', c: HC.green),
          Container(margin: const EdgeInsets.symmetric(vertical: 4), height: 1.5, color: HC.ink),
          row('আজকের বিল', tk(widget.bill), bold: true),
          row('জমা', '−${tk(_forBill)}', c: HC.green),
          const SizedBox(height: 4),
          const HDashed(),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: Text('নতুন বাকি', style: hs(14, w: w8, color: ok ? HC.green : HC.red2))),
            Text(tk(billDue), style: hs(18, w: w8, color: ok ? HC.green : HC.red2, num: true)),
          ]),
          if (_forOld > 0) row('আগের বাকি আদায়', '+${tk(_forOld)}', c: HC.green),
          if (widget.oldDue > 0) row('আগের বাকি থাকবে', tk(oldLeft), c: const Color(0xFFB45309)),
          if (_held > 0) row('দোকানের অগ্রিম (আগে নেওয়া)', '+${tk(_held)}', c: HC.green),
        ]),
      ),
      gap12,
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: ok ? const Color(0xFFE3F5EA) : const Color(0xFFFFF4E5), borderRadius: BorderRadius.circular(14)),
        child: Text(
          ok
              ? '✓ পুরো বিল পরিশোধ'
              : '${paid > 0 ? 'কম দিয়েছে' : 'কিছুই দেয়নি'} → ${tk(billDue)} নতুন বাকি থাকবে · সেভের পর পার্টনারের অনুমোদন চাইতে হবে',
          textAlign: TextAlign.center,
          style: hs(13, w: w7, color: ok ? HC.green : const Color(0xFFB45309), num: true),
        ),
      ),
      gap16,
      HBtn('নিশ্চিত করুন · ${tk(paid)}', kind: HBtnKind.sky, height: 56, radius: 18, onTap: over || overOld ? null : () => Navigator.pop(context, paid)),
    ]);
  }
}

/// DM4 — delivered: what was handed over, cash received, a short undo window.
class _DeliveredPage extends StatefulWidget {
  const _DeliveredPage({required this.stop, required this.orders, required this.paid, required this.queued, required this.invoice, this.due = 0});
  final Map<String, dynamic> stop;
  final List<_Order> orders;
  final double paid, due;
  final bool queued;
  final VoidCallback invoice;
  @override
  State<_DeliveredPage> createState() => _DeliveredPageState();
}

class _DeliveredPageState extends State<_DeliveredPage> {
  static const _window = 300;
  int _left = _window;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (!widget.queued) {
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _left--);
        if (_left <= 0) _t?.cancel();
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  bool _asked = false;

  Future<void> _ask() async {
    final r = await busy(context, () => ApiClient.send('POST', '/dsr/stops/${widget.stop['id']}/due-request', opId: ApiClient.newOpId()));
    if (r != null && mounted) {
      toast(context, (r['message'] ?? 'অনুরোধ পাঠানো হয়েছে।').toString());
      setState(() => _asked = true);
    }
  }

  Future<void> _undo() async {
    final r = await busy(context, () => ApiClient.send('POST', '/dsr/stops/${widget.stop['id']}/reset', opId: ApiClient.newOpId()));
    if (r != null && mounted) {
      toast(context, (r['message'] ?? 'পূর্বাবস্থায় নেওয়া হয়েছে।').toString());
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final lines = [for (final o in widget.orders) if (!o.cancelled) for (final i in o.items) if (i.qty > 0) i];
    final allCancelled = widget.orders.every((o) => o.cancelled);
    final mm = (_left ~/ 60), ss = (_left % 60).toString().padLeft(2, '0');
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: Column(children: [
          Expanded(
            child: ListView(padding: EdgeInsets.fromLTRB(18, top + 14, 18, 16), children: [
              SkyBox(
                height: 230,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(children: [
                    Container(
                      width: 68, height: 68, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: HC.liftSm),
                      child: Center(child: Svg(widget.queued ? '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>' : (allCancelled ? '<path d="M18 6 6 18M6 6l12 12"/>' : '<polyline points="20 6 9 17 4 12"/>'), size: 30, color: allCancelled ? HC.red : HC.blue, stroke: 3)),
                    ),
                    const SizedBox(height: 14),
                    Text(widget.queued ? 'ফোনে সংরক্ষিত' : (allCancelled ? 'অর্ডার বাতিল হয়েছে' : 'ডেলিভারি হয়েছে'), style: hs(26, w: w8, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text('${widget.stop['retailer_name']}${widget.orders.isNotEmpty ? ' · মেমো #${bn(widget.orders.first.code)}' : ''} · ${widget.queued ? 'নেট এলে পাঠানো হবে' : 'এইমাত্র'}', style: hs(13, color: HC.onSky)),
                  ]),
                ),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 7, 18, 16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: HC.lift),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (lines.isEmpty)
                    Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text('কোনো মাল দেওয়া হয়নি।', style: hs(13.5, color: HC.muted)))
                  else
                    for (var k = 0; k < lines.length; k++)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(border: k == 0 ? null : const Border(top: BorderSide(color: HC.line))),
                        child: Row(children: [
                          Container(
                            width: 32, height: 32, alignment: Alignment.center,
                            decoration: BoxDecoration(color: k == 0 ? HC.soft : HC.chip, borderRadius: BorderRadius.circular(10)),
                            child: Text(String.fromCharCodes('${lines[k].name} '.runes.take(1)), style: hs(13, w: w7, color: k == 0 ? HC.blue : HC.ink2, h: 1)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text.rich(TextSpan(style: hs(14, w: w6), children: [
                            TextSpan(text: lines[k].name),
                            TextSpan(text: ' × ${bn(lines[k].qty)}', style: hs(14, w: w5, color: HC.muted, num: true)),
                          ]), maxLines: 2, overflow: TextOverflow.ellipsis)),
                          Text(tk(lines[k].qty * lines[k].srRate), style: hs(14, w: w7, num: true)),
                        ]),
                      ),
                  Container(
                    margin: const EdgeInsets.only(top: 6), padding: const EdgeInsets.only(top: 12),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.line))),
                    child: Row(children: [
                      Expanded(child: Text('নগদ পেয়েছি', style: hs(13, color: HC.muted))),
                      Text(tk(widget.paid), style: hs(26, w: w8, color: const Color(0xFF12805C), num: true)),
                    ]),
                  ),
                ]),
              ),
              if (widget.due > 0.009) ...[
                gap12,
                dueRequestBox(_asked ? 'pending' : 'none', widget.due, onAsk: widget.queued || _asked ? null : _ask),
              ],
              if (!widget.queued && _left > 0) ...[
                gap12,
                HCard(
                  radius: 18, onTap: _undo, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    Container(width: 36, height: 36, decoration: const BoxDecoration(color: HC.redSoft, shape: BoxShape.circle), child: const Center(child: Svg('<path d="M9 14 4 9l5-5"/><path d="M4 9h10.5a5.5 5.5 0 0 1 0 11H11"/>', size: 17, color: HC.red, stroke: 2.2))),
                    const SizedBox(width: 12),
                    Expanded(child: Text('ভুল হয়েছে? Undo করুন', style: hs(14, w: w6))),
                    Text('${bn(mm)}:${bn(ss)} বাকি', style: hs(12.5, w: w6, color: HC.muted, num: true)),
                  ]),
                ),
              ],
            ]),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(18, 10, 18, 12 + MediaQuery.of(context).padding.bottom),
            color: HC.bg,
            child: Row(children: [
              Expanded(flex: 10, child: HBtn('ইনভয়েস', kind: HBtnKind.line, height: 52, onTap: widget.invoice)),
              const SizedBox(width: 10),
              Expanded(flex: 14, child: HBtn('পরের দোকান', height: 52, trailingIcon: '<path d="M5 12h14M13 6l6 6-6 6"/>', onTap: () => Navigator.pop(context))),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// DM7 — ইনভয়েস ও ট্র্যাকিং: ordered vs. taken per product, the cash, and an automatic history timeline.
class _InvoiceSheet extends StatelessWidget {
  const _InvoiceSheet({required this.stop, required this.orders, required this.paid});
  final Map<String, dynamic> stop;
  final List<_Order> orders;
  final double paid;

  String _when(String? at) {
    final t = DateTime.tryParse(at ?? '');
    if (t == null) return '';
    final now = DateTime.now();
    final day = DateTime(t.year, t.month, t.day), today = DateTime(now.year, now.month, now.day);
    if (day == today) return timeBn(at);
    if (today.difference(day).inDays == 1) return 'গতকাল';
    return dateBn('${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}');
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final items = [for (final o in orders) for (final i in o.items) (i: i, cancelled: o.cancelled)];
    final allCancelled = orders.isNotEmpty && orders.every((o) => o.cancelled);
    final full = items.every((x) => !x.cancelled && x.i.qty >= x.i.ordered);
    final deliveredAt = orders.map((o) => o.deliveredAt).whereType<String>().fold<String?>(null, (a, b) => a == null || b.compareTo(a) > 0 ? b : a);
    final orderedAt = orders.map((o) => o.orderedAt).whereType<String>().fold<String?>(null, (a, b) => a == null || b.compareTo(a) < 0 ? b : a);
    final srs = orders.map((o) => o.sr).toSet().join(', ');
    final events = <(Color, String, String, String)>[
      if (deliveredAt != null)
        (allCancelled ? HC.red : const Color(0xFF12805C), allCancelled ? 'অর্ডার বাতিল' : 'ডেলিভারি সম্পন্ন',
            allCancelled ? '${stop['cancel_reason'] ?? ''}' : '${full ? 'পুরো মাল নিয়েছে' : 'আংশিক মাল নিয়েছে'} · নগদ ${tk(paid)}', _when(deliveredAt)),
      if ('${stop['loaded_at'] ?? ''}'.isNotEmpty) (HC.ink, 'ভ্যানে লোড', 'পার্টনারের গুদাম', _when('${stop['loaded_at']}')),
      if (orderedAt != null) (HC.ink, 'অর্ডার', 'SR $srs', _when(orderedAt)),
    ];
    Widget cell(String t, int flex, {TextStyle? s, TextAlign a = TextAlign.right}) => Expanded(flex: flex, child: Text(t, textAlign: a, style: s));
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: ListView(padding: EdgeInsets.fromLTRB(18, top + 14, 18, 24), children: [
          SkyBox(
            height: 200,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SkyHead(leading: const SkyBack(), kicker: 'কী অর্ডার · কী নিয়েছে · কত টাকা', title: '${stop['retailer_name']}'),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: HC.lift),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      cell('পণ্য', 24, s: hs(11, color: HC.muted), a: TextAlign.left),
                      cell('অর্ডার', 10, s: hs(11, color: HC.muted)),
                      cell('নিয়েছে', 10, s: hs(11, color: HC.muted)),
                      cell('টাকা', 13, s: hs(11, color: HC.muted)),
                    ]),
                  ),
                  for (var k = 0; k < items.length; k++)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(border: k == 0 ? null : const Border(top: BorderSide(color: HC.line))),
                      child: Builder(builder: (_) {
                        final x = items[k];
                        final took = x.cancelled ? 0 : x.i.qty;
                        return Row(children: [
                          cell(x.i.name, 24, s: hs(13, w: w6), a: TextAlign.left),
                          cell(bn(x.i.ordered), 10, s: hs(13, color: HC.muted, num: true)),
                          cell(bn(took), 10, s: hs(13, w: w7, color: took < x.i.ordered ? HC.red : HC.ink, num: true)),
                          cell(tk(took * x.i.srRate), 13, s: hs(13, w: w7, num: true)),
                        ]);
                      }),
                    ),
                  Container(
                    margin: const EdgeInsets.only(top: 4), padding: const EdgeInsets.only(top: 10),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.line))),
                    child: Row(children: [
                      Expanded(child: Text('নগদ দিয়েছে', style: hs(13, color: HC.muted))),
                      Text(tk(paid), style: hs(22, w: w8, color: const Color(0xFF12805C), num: true)),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Text('হিস্ট্রি', style: hs(16, w: w7))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: HC.soft, borderRadius: BorderRadius.circular(999)),
              child: Text('অটো', style: hs(11, w: w7, color: HC.blue)),
            ),
          ]),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: HC.line)),
            child: Column(children: [
              for (var k = 0; k < events.length; k++)
                IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Column(children: [
                      Container(width: 12, height: 12, margin: const EdgeInsets.only(top: 4), decoration: BoxDecoration(color: events[k].$1, shape: BoxShape.circle)),
                      if (k < events.length - 1) Expanded(child: Container(width: 2, constraints: const BoxConstraints(minHeight: 28), color: HC.line)),
                    ]),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(events[k].$2, style: hs(14, w: w6)),
                            if (events[k].$3.isNotEmpty) Text(events[k].$3, style: hs(12, color: HC.muted, num: true)),
                          ])),
                          const SizedBox(width: 8),
                          Text(events[k].$4, style: hs(12, color: HC.muted, num: true)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              if (events.isEmpty) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('এখনো কোনো হিস্ট্রি নেই', style: hs(13, color: HC.muted))),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// DMD স্লিপ — paper delivery slip over a dim backdrop: ordered vs given, bill, paid, due, barcode.
class _SlipDialog extends StatelessWidget {
  const _SlipDialog({required this.stop, required this.orders, required this.bill, required this.paid, required this.over});
  final Map<String, dynamic> stop;
  final List<_Order> orders;
  final double bill, paid, over;

  @override
  Widget build(BuildContext context) {
    final items = [for (final o in orders) for (final i in o.items) (i: i, cancelled: o.cancelled)];
    final b = hs(11, num: true);
    final mu = hs(11, color: HC.ink2, num: true);
    final head = hs(11, w: w7, color: HC.muted);
    Widget dash() => const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: HDashed(color: Color(0xFF9AA3BC)));
    Widget kv(String k, String v, {TextStyle? vs}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 1),
          child: Row(children: [Text(k, style: mu), const SizedBox(width: 10), Expanded(child: Text(v, textAlign: TextAlign.right, style: vs ?? mu))]),
        );
    Widget row(String a, String o, String d, String t, {TextStyle? s, TextStyle? ds}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(a, style: s ?? b)),
            SizedBox(width: 40, child: Text(o, textAlign: TextAlign.right, style: s ?? b)),
            SizedBox(width: 34, child: Text(d, textAlign: TextAlign.right, style: ds ?? s ?? b)),
            SizedBox(width: 62, child: Text(t, textAlign: TextAlign.right, style: s ?? b)),
          ]),
        );
    String two(int v) => bn(v.toString().padLeft(2, '0'));
    final given = items.fold<int>(0, (a, x) => a + (x.cancelled ? 0 : x.i.qty));
    final ordered = items.fold<int>(0, (a, x) => a + x.i.ordered);
    final now = DateTime.now();
    final code = orders.isEmpty ? '' : orders.first.code;
    return Dialog(
      backgroundColor: Colors.transparent, elevation: 0, insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipPath(
            clipper: const _Scallop(),
            child: Container(
              color: const Color(0xFFFCFCFA),
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: Image.asset('assets/images/logo_black.jpg', width: 42, height: 42, errorBuilder: (_, _, _) => const SizedBox())),
                Text('HAPPY BANGLADESH', textAlign: TextAlign.center, style: hs(13, w: w7, ls: 2)),
                if ('${stop['partner'] ?? ''}'.isNotEmpty) Text('${stop['partner']}', textAlign: TextAlign.center, style: hs(11, color: HC.muted)),
                const SizedBox(height: 4),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(border: Border.all(color: HC.ink, width: 1.5), borderRadius: BorderRadius.circular(4)),
                    child: Text('ডেলিভারি স্লিপ', style: hs(11, w: w7)),
                  ),
                ),
                dash(),
                kv('দোকান', '${stop['retailer_name']}', vs: hs(11, w: w7)),
                kv('মেমো', orders.map((o) => o.code).join(', ')),
                kv('তারিখ', '${two(now.day)}/${two(now.month)}/${bn(now.year)} ${two(now.hour)}:${two(now.minute)}'),
                if ('${stop['dsr'] ?? ''}'.isNotEmpty) kv('DM', '${stop['dsr']}'),
                dash(),
                row('পণ্য', 'অর্ডার', 'দিল', 'টাকা', s: head),
                dash(),
                for (final x in items)
                  row(x.i.name, bn(x.i.ordered), bn(x.cancelled ? 0 : x.i.qty), tk(x.cancelled ? 0 : x.i.qty * x.i.srRate),
                      ds: (x.cancelled ? 0 : x.i.qty) < x.i.ordered ? hs(11, w: w8, num: true) : null),
                dash(),
                kv('মোট পিস', '${bn(given)} / ${bn(ordered)}'),
                if (over.abs() > 0.009) kv('ডেলিভারি ওভার', sMoney(over)),
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 8), padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: const BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: HC.ink, width: 2))),
                  child: Row(children: [Expanded(child: Text('মোট বিল', style: hs(12, w: w7))), Text(tk(bill), style: hs(17, w: w7, num: true))]),
                ),
                kv('জমা', tk(paid)),
                kv('বাকি', tk((bill - paid).clamp(0, double.infinity)), vs: hs(11, w: w7, num: true)),
                const SizedBox(height: 12),
                Center(child: CustomPaint(size: const Size(150, 34), painter: _Bars(code))),
                const SizedBox(height: 4),
                Text(code, textAlign: TextAlign.center, style: hs(11, color: HC.muted)),
                Text('ধন্যবাদ · আবার দেখা হবে', textAlign: TextAlign.center, style: hs(11)),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Semantics(
            button: true, label: 'স্লিপ বন্ধ',
            child: GestureDetector(
              onTap: () => Navigator.pop(context),
              child: Container(width: 48, height: 48, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                  child: const Center(child: Svg('<path d="M18 6 6 18M6 6l12 12"/>', size: 18, color: HC.ink, stroke: 2.2))),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Scallop extends CustomClipper<Path> {
  const _Scallop();
  @override
  Path getClip(Size s) {
    final p = Path()..fillType = PathFillType.evenOdd;
    p.addRect(Offset.zero & s);
    for (var x = 7.0; x < s.width; x += 14) {
      p.addOval(Rect.fromCircle(center: Offset(x, 0), radius: 6));
      p.addOval(Rect.fromCircle(center: Offset(x, s.height), radius: 6));
    }
    return p;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}

class _Bars extends CustomPainter {
  const _Bars(this.code);
  final String code;
  @override
  void paint(Canvas c, Size s) {
    final paint = Paint()..color = HC.ink;
    var seed = code.codeUnits.fold<int>(7, (a, u) => (a * 31 + u) & 0x7fffffff);
    var x = 0.0;
    while (x < s.width) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      final w = 1.0 + (seed % 3);
      if ((seed >> 4).isEven) c.drawRect(Rect.fromLTWH(x, 0, w, s.height), paint);
      x += w + 1;
    }
  }

  @override
  bool shouldRepaint(covariant _Bars old) => old.code != code;
}

/// The partner's answer to a due left at a shop: waiting / approved / refused (bring the goods back).
Widget dueRequestBox(String status, double due, {double paid = 0, bool returned = false, String? note, VoidCallback? onReturned, VoidCallback? onAsk}) {
  final (bg, fg, icon, title, body) = switch (status) {
    'none' => (const Color(0xFFFFF4E5), const Color(0xFFA35A00), '!', 'বাকি ${tk(due)} · অনুমোদন চাওয়া হয়নি',
        'পার্টনার অনুমোদন দিলে বাকি থাকবে, না দিলে সব মাল ফেরত আনতে হবে। অনুমোদন ছাড়া হিসাব জমা দেওয়া যাবে না।'),
    'approved' => (const Color(0xFFE7F6EE), const Color(0xFF12805C), '✓', 'বাকি অনুমোদন হয়েছে', 'বাকি ${tk(due)} দোকানের হিসাবে থাকবে।'),
    'rejected' when returned => (HC.chip, HC.ink2, '↩', 'মাল ফেরত এসেছে', 'বাকি দেওয়া হয়নি, অর্ডার বাতিল।'),
    'rejected' => (
        HC.redSoft, HC.red, '!', 'বাকি দেওয়া যাবে না — মাল ফেরত আনুন',
        'পার্টনার অনুমোদন দেননি। দোকান থেকে সব মাল ভ্যানে ফেরত আনুন${paid > 0.009 ? ', দোকানকে ${tk(paid)} ফেরত দিন' : ''}।${note != null && note.isNotEmpty ? '\nকারণ: $note' : ''}'
      ),
    _ => (const Color(0xFFFFF4E5), const Color(0xFFA35A00), '⏳', 'বাকি ${tk(due)} · পার্টনারের অনুমোদনের অপেক্ষায়', 'অনুমোদন না দিলে দোকান থেকে মাল ফেরত আনতে হবে। উত্তর এলে নোটিফিকেশন পাবেন।'),
  };
  return Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: fg.withValues(alpha: .35))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 30, height: 30, alignment: Alignment.center,
          decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          child: Text(icon, style: hs(14, w: w8, color: Colors.white, h: 1)),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: hs(14, w: w7, color: fg, num: true)),
          const SizedBox(height: 2),
          Text(body, style: hs(12.5, color: HC.ink2, num: true)),
        ])),
      ]),
      if (onAsk != null) ...[
        const SizedBox(height: 10),
        HBtn('বাকির অনুমোদন চান', kind: HBtnKind.blue, height: 46, onTap: onAsk),
      ],
      if (onReturned != null) ...[
        const SizedBox(height: 10),
        HBtn('✓ মাল ফেরত এনেছি', kind: HBtnKind.danger, height: 46, onTap: onReturned),
      ],
    ]),
  );
}
