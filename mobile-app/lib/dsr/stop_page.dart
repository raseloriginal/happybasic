import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';
import 'damage_page.dart';
import 'delivery_page.dart' show statusBn;

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

String _fmt(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);

class _Item {
  _Item(Map<String, dynamic> j, bool pending)
      : productId = int0(j['product_id']),
        name = '${j['name']}',
        ordered = int0(j['ordered_qty']),
        stock = int0(j['stock']),
        srRate = num0(j['sr_rate']),
        baseRate = num0(j['base_rate']) {
    qty = pending ? full : int0(j['qty']);
  }
  final int productId;
  final String name;
  final int ordered, stock;
  final double srRate, baseRate;
  late int qty;
  int get full => ordered < stock ? ordered : stock;
  void set(int v) => qty = v < 0 ? 0 : (v > stock ? stock : v);
}

class _Order {
  _Order(Map<String, dynamic> j, bool pending)
      : id = int0(j['id']),
        code = '${j['order_code']}',
        company = '${j['name']}',
        sr = '${j['sr']}',
        cancelled = j['cancelled'] == true,
        orderedAt = j['ordered_at']?.toString(),
        deliveredAt = j['delivered_at']?.toString(),
        items = (j['items'] as List).map((e) => _Item(_m(e), pending)).toList();
  final int id;
  final String code, company, sr;
  final String? orderedAt, deliveredAt;
  bool cancelled;
  final List<_Item> items;
  double get gross => cancelled ? 0 : items.fold(0, (a, i) => a + i.qty * i.srRate);
  double get orderedValue => items.fold(0, (a, i) => a + i.ordered * i.srRate);
}

/// DMD — one shop's delivery: pieces per product, "সব দিলাম", damage, cancel with a reason, then the payment sheet.
/// Saving shows DM4 (delivered + undo); works offline through the queue.
class StopPage extends StatefulWidget {
  const StopPage({super.key, required this.stop, required this.reasons, required this.editable, required this.damageProducts});
  final Map<String, dynamic> stop;
  final List<String> reasons;
  final bool editable;
  final List<Map<String, dynamic>> damageProducts;
  @override
  State<StopPage> createState() => _StopPageState();
}

class _StopPageState extends State<StopPage> {
  late final List<_Order> _orders;
  late final List<Map<String, dynamic>> _damages;
  String _cancelReason = '';

  Map<String, dynamic> get _s => widget.stop;
  bool get _pending => _s['status'] == 'Pending';
  bool get _can => widget.editable && _s['editable'] != false;
  double get _oldDue => num0(_s['existing_due']);

  @override
  void initState() {
    super.initState();
    _orders = (_s['companies'] as List).map(_m).where((c) => c['ready_sale'] != true).map((c) => _Order(c, _pending)).toList();
    _damages = (_s['damages'] as List?)?.map(_m).toList() ?? [];
    _cancelReason = '${_s['cancel_reason'] ?? ''}';
  }

  double get _gross => _orders.fold(0, (a, o) => a + o.gross);
  double get _ordered => _orders.fold(0, (a, o) => a + o.orderedValue);
  double get _damage => _damages.fold(0, (a, d) => a + num0(d['amount']));
  double get _shouldPay => (_gross - _damage).clamp(0, double.infinity).toDouble();
  double get _over => _orders.fold(0, (a, o) => a + (o.cancelled ? 0 : o.items.fold<double>(0, (b, i) => b + i.qty * (i.srRate - i.baseRate))));

  Future<void> _cancelOrder(_Order o) async {
    final picked = await _reasonSheet();
    if (picked == null) return;
    setState(() {
      o.cancelled = true;
      for (final i in o.items) {
        i.set(0);
      }
      _cancelReason = picked;
    });
  }

  Future<String?> _reasonSheet() {
    var chosen = widget.reasons.isEmpty ? 'অন্যান্য' : widget.reasons.first;
    final note = TextEditingController();
    return showHSheet<String>(context, builder: (c) => StatefulBuilder(
      builder: (c, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text('পুরো অর্ডার বাতিল করবেন?', style: hs(18, w: w8)),
        Text('কারণ বাছুন — দোকান ও SR দেখতে পাবে।', style: hs(12.5, color: HC.muted)),
        gap12,
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final r in widget.reasons)
            GestureDetector(
              onTap: () => set(() => chosen = r),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: chosen == r ? HC.ink : Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: chosen == r ? HC.ink : HC.line)),
                child: Text(r, style: hs(13.5, w: w6, color: chosen == r ? Colors.white : HC.ink)),
              ),
            ),
        ]),
        gap12,
        TextField(controller: note, style: hs(14), decoration: InputDecoration(hintText: 'নোট (ঐচ্ছিক)', hintStyle: hs(14, color: HC.faint), filled: true, fillColor: HC.bg, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none))),
        gap16,
        Row(children: [
          Expanded(child: HBtn('না', kind: HBtnKind.line, onTap: () => Navigator.pop(c))),
          const SizedBox(width: 10),
          Expanded(child: HBtn('হ্যাঁ, বাতিল', kind: HBtnKind.danger, onTap: () => Navigator.pop(c, note.text.trim().isEmpty ? chosen : '$chosen (${note.text.trim()})'))),
        ]),
      ]),
    ));
  }

  Future<void> _pay() async {
    final paid = await showHSheet<double>(context, builder: (_) => _PaySheet(name: '${_s['retailer_name']}', bill: _shouldPay, oldDue: _oldDue, initial: _pending ? _shouldPay : num0(_s['paid_amount']) + num0(_s['old_due_collected'])));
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
    final picked = await _reasonSheet();
    if (picked == null) return;
    setState(() {
      for (final o in _orders) {
        o.cancelled = true;
        for (final i in o.items) {
          i.set(0);
        }
      }
      _cancelReason = picked;
    });
    // Whole shop cancelled: save right away, nothing to collect
    await _save(0);
  }

  Widget _glass(Widget child, {VoidCallback? onTap, String? label}) => Semantics(
        button: true, label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 40, height: 40,
            decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0x29FFFFFF), border: Border.all(color: const Color(0x3DFFFFFF))),
            child: Center(child: child),
          ),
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
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                      child: Row(children: [
                        Container(width: 30, height: 30, alignment: Alignment.center, decoration: const BoxDecoration(color: HC.soft, shape: BoxShape.circle),
                            child: Text('↶', style: hs(15, w: w8, color: HC.blue, h: 1))),
                        const SizedBox(width: 10),
                        Expanded(child: Text.rich(TextSpan(style: hs(13), children: [
                          const TextSpan(text: 'সংরক্ষিত · '),
                          TextSpan(text: status == 'Delivered' ? 'পরিশোধ ✓' : statusBn(status), style: hs(13, w: w7)),
                        ]))),
                        GestureDetector(
                          onTap: _reset,
                          child: Container(
                            height: 34, padding: const EdgeInsets.symmetric(horizontal: 12), alignment: Alignment.center,
                            decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(10)),
                            child: Text('পূর্বাবস্থায় নিন', style: hs(12, w: w7)),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(child: Text('${_s['retailer_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(18, w: w7, color: Colors.white))),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(999)),
                          child: Text(chipT, style: hs(11, w: w7, color: chipFg)),
                        ),
                      ]),
                      if (_orders.isNotEmpty)
                        Text('SR: ${_orders.map((o) => o.sr).toSet().join(', ')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(11, color: HC.onSky)),
                    ])),
                    const SizedBox(width: 8),
                    _glass(const Svg('<path d="M6 2h12v20l-3-2-3 2-3-2-3 2z"/><path d="M9 7h6M9 11h6M9 15h4"/>', size: 18, color: Colors.white, stroke: 1.8),
                        label: 'ডেলিভারি স্লিপ', onTap: () => showDialog<void>(context: context, barrierColor: const Color(0x8C0A1640), builder: (_) => _SlipDialog(stop: _s, orders: _orders, bill: _shouldPay, over: _over, paid: _pending ? 0 : num0(_s['paid_amount'])))),
                    if (_can && widget.damageProducts.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => Navigator.of(context)
                            .push<bool>(MaterialPageRoute(builder: (_) => DamagePage(products: widget.damageProducts, stops: [_s], selectedId: int0(_s['id']))))
                            .then((v) => v == true && mounted ? Navigator.pop(context, true) : null),
                        child: Container(
                          height: 40, padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
                          decoration: BoxDecoration(color: HC.redSoft, borderRadius: BorderRadius.circular(999)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Svg('<path d="M12 9v4M12 17h.01"/><path d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/>', size: 15, color: HC.red, stroke: 2),
                            const SizedBox(width: 6),
                            Text('ড্যামেজ', style: hs(13, w: w7, color: HC.red)),
                          ]),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    _glass(const Svg('<path d="M18 6 6 18M6 6l12 12"/>', size: 16, color: Colors.white, stroke: 2.2), label: 'বন্ধ করুন', onTap: () => Navigator.maybePop(context)),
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
                  if (_oldDue > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(color: HC.redSoft, borderRadius: BorderRadius.circular(16)),
                      child: Text('আগের বাকি ${tk(_oldDue)} — টাকা দিলে আদায় হবে।', style: hs(13, w: w6, color: HC.red)),
                    ),
                    gap12,
                  ],
                  for (final o in _orders) ...[_orderCard(o), gap12],
                  if (allCancelled && _cancelReason.isNotEmpty) ...[
                    Text('কারণ: $_cancelReason', style: hs(12.5, w: w6, color: HC.red)),
                    gap12,
                  ],
                  if (_damages.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: const Color(0xFFC9D4EA), width: 1.5)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text.rich(TextSpan(style: hs(15, w: w7), children: [
                          const TextSpan(text: 'ড্যামেজ সংগ্রহ · '),
                          TextSpan(text: tk(_damage), style: hs(15, w: w7, color: HC.red, num: true)),
                        ])),
                        for (final d in _damages)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(children: [
                              Expanded(child: Text('${d['name'] ?? d['product'] ?? 'পণ্য'}', style: hs(13, w: w6))),
                              Text('${bn(d['pcs'])} পিস · ${tk(d['amount'])}', style: hs(12.5, w: w7, color: HC.red, num: true)),
                            ]),
                          ),
                        Text('নষ্ট মাল ভ্যানে নিন · বিল থেকে নিজে বাদ যাবে', style: hs(11, color: HC.muted)),
                      ]),
                    ),
                ]),
              ),
            ]),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(18, 16, 18, 14 + MediaQuery.of(context).padding.bottom),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              boxShadow: [BoxShadow(color: Color(0x1A0A1640), blurRadius: 24, offset: Offset(0, -8))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('টাকা নিতে হবে', style: hs(12, color: HC.muted)),
                  Text.rich(TextSpan(style: hs(11, color: HC.muted, num: true), children: [
                    TextSpan(text: 'অর্ডার ${tk(_ordered)} · ওভার '),
                    TextSpan(text: sMoney(_over), style: hs(11, w: w7, color: _over < -0.009 ? HC.red : HC.blue, num: true)),
                  ])),
                ])),
                Text(tk(_shouldPay), style: hs(26, w: w8, num: true, h: 1.1)),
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

  Widget _orderCard(_Order o) {
    final cancelled = o.cancelled;
    return Opacity(
      opacity: cancelled ? .5 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 8),
            child: Row(children: [
              Expanded(child: Text(o.company, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w7))),
              Text(tk(o.gross), style: hs(15, w: w7, num: true)),
              if (_can) ...[
                const SizedBox(width: 8),
                Semantics(
                  button: true, label: cancelled ? 'আবার নিন' : 'এই কোম্পানি বাতিল',
                  child: GestureDetector(
                    onTap: cancelled
                        ? () => setState(() {
                              o.cancelled = false;
                              for (final i in o.items) {
                                i.qty = i.full;
                              }
                            })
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
          for (final i in o.items)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.line))),
              child: Row(children: [
                Container(
                  width: 34, height: 34, alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFFF2F5FB), borderRadius: BorderRadius.circular(10)),
                  child: const Svg('<path d="M21 8 12 3 3 8v8l9 5 9-5z"/><path d="M3 8l9 5 9-5M12 13v8"/>', size: 17, color: HC.muted, stroke: 1.7),
                ),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(i.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(13, w: w7)),
                  if (!cancelled && i.qty < i.ordered)
                    Container(
                      margin: const EdgeInsets.only(top: 2),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: HC.redSoft, borderRadius: BorderRadius.circular(999)),
                      child: Text(i.qty == 0 ? 'কিছুই নেয়নি' : '${bn(i.ordered - i.qty)} পিস কম', style: hs(11, w: w7, color: HC.red, num: true)),
                    )
                  else if (i.stock < i.ordered)
                    Text('ভ্যানে ${bn(i.stock)}', style: hs(11, color: HC.red, num: true)),
                ])),
                const SizedBox(width: 6),
                if (_can && !cancelled) _qty(i) else Text('${bn(i.qty)} পিস', style: hs(13, w: w7, num: true)),
                SizedBox(width: 62, child: Text(tk(i.qty * i.srRate), textAlign: TextAlign.right, style: hs(13, w: w7, color: HC.ink2, num: true))),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _qty(_Item i) {
    Widget b(String t, bool plus) => Semantics(
          button: true, label: plus ? 'বাড়ান' : 'কমান',
          child: GestureDetector(
            onTap: () {
              if (plus && i.qty >= i.stock) {
                toast(context, 'ভ্যানে ${i.name}-এর মাত্র ${bn(i.stock)} পিস আছে।', error: true);
                return;
              }
              HapticFeedback.selectionClick();
              setState(() => i.set(i.qty + (plus ? 1 : -1)));
            },
            child: Container(
              width: 30, height: 30, alignment: Alignment.center,
              decoration: BoxDecoration(color: plus ? HC.ink : Colors.white, borderRadius: BorderRadius.circular(9)),
              child: Text(t, style: hs(16, color: plus ? Colors.white : HC.ink, h: 1)),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        b('−', false),
        GestureDetector(
          onTap: () async {
            final c = TextEditingController(text: '${i.qty}');
            final v = await showDialog<int>(context: context, builder: (ctx) => AlertDialog(
                  title: Text(i.name, style: hs(15, w: w7)),
                  content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, textAlign: TextAlign.center, inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: hs(22, w: w8, num: true)),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বাতিল')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text) ?? 0), child: const Text('ঠিক আছে')),
                  ],
                ));
            if (v != null && mounted) setState(() => i.set(v));
          },
          child: SizedBox(width: 30, child: Text(bn(i.qty), textAlign: TextAlign.center, style: hs(14, w: w8, color: i.qty < i.ordered ? HC.ink2 : HC.ink, num: true))),
        ),
        b('+', true),
      ]),
    );
  }
}

/// টাকা গ্রহণ — received cash, quick full / zero, bill + old due split, new due.
class _PaySheet extends StatefulWidget {
  const _PaySheet({required this.name, required this.bill, required this.oldDue, required this.initial});
  final String name;
  final double bill, oldDue, initial;
  @override
  State<_PaySheet> createState() => _PaySheetState();
}

class _PaySheetState extends State<_PaySheet> {
  late final _c = TextEditingController(text: _fmt(widget.initial.clamp(0, widget.bill + widget.oldDue).toDouble()));

  double get _cap => widget.bill + widget.oldDue;
  double get _paid => (double.tryParse(_c.text) ?? 0).clamp(0, _cap).toDouble();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _set(double v) => setState(() => _c.text = _fmt(v));

  @override
  Widget build(BuildContext context) {
    final paid = _paid;
    final forBill = paid < widget.bill ? paid : widget.bill;
    final oldCollected = paid - forBill;
    final newDue = widget.bill - forBill;
    final over = (double.tryParse(_c.text) ?? 0) > _cap + 0.009;
    Widget quick(String t, double v) => Expanded(
          child: GestureDetector(
            onTap: () => _set(v),
            child: Container(
              height: 44, alignment: Alignment.center,
              decoration: BoxDecoration(color: (paid - v).abs() < 0.01 ? HC.soft : HC.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: (paid - v).abs() < 0.01 ? HC.blue : Colors.transparent)),
              child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12.5, w: w7, color: (paid - v).abs() < 0.01 ? HC.blue : HC.ink2, num: true)),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('টাকা গ্রহণ', style: hs(18, w: w8)),
          Text(widget.name, style: hs(12.5, color: HC.muted)),
        ])),
        Semantics(button: true, label: 'বন্ধ করুন', child: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(width: 40, height: 40, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: HC.line)),
              child: const Center(child: Svg('<path d="M18 6 6 18M6 6l12 12"/>', size: 16, color: HC.ink, stroke: 2.2))),
        )),
      ]),
      gap16,
      Text('প্রাপ্ত টাকা', style: hs(13, w: w6, color: HC.ink2)),
      const SizedBox(height: 6),
      TextField(
        controller: _c, autofocus: false, onChanged: (_) => setState(() {}),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
        style: hs(28, w: w8, num: true),
        decoration: InputDecoration(
          prefixText: '৳ ', prefixStyle: hs(22, w: w7, color: HC.muted), filled: true, fillColor: HC.bg,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: const BorderSide(color: HC.blue, width: 1.5)),
        ),
      ),
      if (over) Padding(padding: const EdgeInsets.only(top: 6), child: Text('সর্বোচ্চ ${tk(_cap)} নেওয়া যাবে।', style: hs(12, w: w6, color: HC.red))),
      gap8,
      Row(children: [
        quick('পুরো বাকি · ৳0', 0),
        const SizedBox(width: 8),
        quick('পুরো পেমেন্ট · ${tk(widget.bill)}', widget.bill),
        if (widget.oldDue > 0) ...[const SizedBox(width: 8), quick('আগের বাকিসহ · ${tk(_cap)}', _cap)],
      ]),
      gap16,
      HCard(radius: 18, color: HC.bg, border: false, child: Column(children: [
        HKv('মোট প্রদেয় বিল', tk(widget.bill)),
        const SizedBox(height: 6),
        HKv('আগের বাকি আদায়', tk(oldCollected), bold: false),
        const SizedBox(height: 6),
        HKv('মোট জমা', tk(paid)),
        const SizedBox(height: 6),
        HKv('নতুন বাকি', tk(newDue), valueColor: newDue > 0.009 ? HC.red : HC.ink),
      ])),
      if (newDue > 0.009)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFFFF4E5), borderRadius: BorderRadius.circular(14)),
          child: Text('বাকি ${tk(newDue)} থাকবে। সেভের পর "বাকির অনুমোদন চান" চাপুন — পার্টনার না দিলে সব মাল ফেরত আনতে হবে।',
              style: hs(12.5, w: w6, color: const Color(0xFFA35A00))),
        ),
      gap16,
      Row(children: [
        Expanded(flex: 10, child: HBtn('বাতিল', kind: HBtnKind.line, onTap: () => Navigator.pop(context))),
        const SizedBox(width: 10),
        Expanded(flex: 16, child: HBtn('নিশ্চিত করুন', onTap: () => Navigator.pop(context, paid))),
      ]),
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
