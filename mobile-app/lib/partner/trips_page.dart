import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../ui/common.dart' show confirm;
import '../ui/hkit.dart';
import '../ui/motion.dart';
import '../ui/pwa_kit.dart';
import 'pkit.dart';

/// 0 = loading, 1 = every product ticked, 2 = on the road.
int tripStage(Map t) => t['status_key'] != 'pending' ? 2 : (pl(t['items']).isNotEmpty && pl(t['items']).every((i) => i['checked'] == true) ? 1 : 0);

/// PMTrip — আউট ফর ডেলিভারি: today's markets, new market, dispatch.
class TripsPage extends StatefulWidget {
  const TripsPage({super.key});
  @override
  State<TripsPage> createState() => _TripsPageState();
}

class _TripsPageState extends State<TripsPage> with PLoad {
  @override
  String get cacheKey => 'trips';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/trips');

  Future<void> _new({Map<String, dynamic>? edit}) async {
    final ok = await showHSheet<bool>(context, builder: (_) => _NewMarket(edit: edit));
    if (ok == true) reload();
  }

  Future<void> _dispatch(Map t, String name) async {
    if (!await confirm(context, '$name রওনা করাবেন?', body: 'স্টক থেকে মাল কমে যাবে। ডেলিভারি শুরুর আগে পর্যন্ত রওনা বাতিল করা যাবে।', yes: 'রওনা করান')) return;
    await act(() => pSend('POST', '/trips/${t['id']}/dispatch'), ok: '$name রওনা হয়েছে · দোকানে জানানো হয়েছে');
  }

  Future<void> _undo(Map t, String name) async {
    if (!await confirm(context, '$name-এর রওনা বাতিল করবেন?', body: 'মাল আবার স্টকে ফিরবে। মাল তোলার টিক নতুন করে দিতে হবে।', danger: true, yes: 'রওনা বাতিল')) return;
    await act(() => pSend('POST', '/trips/${t['id']}/undo-dispatch'), ok: '$name-এর রওনা বাতিল হয়েছে · মাল স্টকে ফিরেছে');
  }

  /// "বদলান": take out an SR, add another, or delete the market.
  Future<void> _edit(Map<String, dynamic> t, String name) => pSheet(context, (s, set) => PCol([
        PSheetHead(lead: PAvatar(ini(t['dsr'])), title: name, sub: '${t['dsr']} · ডেলিভারি ${dayName('${t['date']}')}'),
        PLabel('এই মার্কেটের SR'),
        for (final r in pl(t['srs']))
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8), decoration: BoxDecoration(color: PC.tile, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Expanded(child: Text('👤 ${r['name']} · ${bn(r['orders'])} মেমো · ${tkp(r['value'])}', style: hs(13.5, w: w6))),
              TextButton(
                onPressed: () async {
                  if (!await confirm(s, '${r['name']}-কে বাদ দেবেন?', body: 'মেমোগুলো আবার অপেক্ষমান তালিকায় ফিরবে।', danger: true, yes: 'বাদ দিন')) return;
                  if (s.mounted) Navigator.pop(s);
                  await act(() => pSend('DELETE', '/trips/${t['id']}/srs/${r['id']}'));
                },
                child: Text('বাদ দিন', style: hs(13, w: w7, color: PC.red)),
              ),
            ]),
          ),
        PDashed('+ আরও SR যোগ করুন', onTap: () {
          Navigator.pop(s);
          _new(edit: t);
        }),
        PBig.line('মার্কেট মুছে ফেলুন', fg: PC.red, onTap: () async {
          if (!await confirm(s, '$name মুছবেন?', body: 'সব মেমো আবার অপেক্ষমান তালিকায় ফিরবে।', danger: true, yes: 'মুছুন')) return;
          if (s.mounted) Navigator.pop(s);
          await act(() => pSend('DELETE', '/trips/${t['id']}'));
        }),
      ]));

  @override
  Widget build(BuildContext context) {
    final trips = pl(data?['trips']);
    return PPage(
      title: 'আউট ফর ডেলিভারি', sub: 'ধাপ 1 · মাল তুলে ভ্যান রওনা',
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      foot: PBig('+ নতুন মার্কেট', onTap: _new),
      children: () {
        Widget stat(String v, String l, {Color c = PC.ink, double size = 22}) => Expanded(child: Column(children: [
              SizedBox(height: 30, child: FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: nt(size, color: c, w: w8)))),
              Text(l, style: hs(11.5, color: PC.mut)),
            ]));
        return [
          PCard(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
            child: Row(children: [
              stat('${trips.length}', 'মার্কেট'),
              Container(width: 1, height: 40, color: PC.line),
              stat('${trips.where((t) => tripStage(t) == 2).length}', 'রওনা হয়েছে', c: PC.green),
              Container(width: 1, height: 40, color: PC.line),
              stat(tkp(trips.fold<double>(0, (a, t) => a + num0(t['order_value']))), 'মোট মাল', size: 18),
            ]),
          ),
          if (trips.isEmpty) const PEmpty('এখনো কোনো মার্কেট বানানো হয়নি।\nনিচের “+ নতুন মার্কেট” চাপুন।'),
          for (var i = 0; i < trips.length; i++) _card(trips[i], 'মার্কেট ${i + 1}'),
          const PHint('ℹ রওনা হলে স্টক থেকে নিজে কমে যায় আর দোকানে নোটিফিকেশন যায়। সন্ধ্যায় ভ্যান ফিরলে "ভ্যানের হিসাব"-এ হিসাব তৈরি থাকবে।'),
        ];
      },
    );
  }

  Widget _card(Map<String, dynamic> t, String name) {
    final st = tripStage(t), srs = pl(t['srs']);
    final units = srs.fold<double>(0, (a, r) => a + num0(r['units']));
    Widget cell(String l, String v, {bool end = false}) => Column(crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
          Text(l, style: hs(11, color: PC.mut)),
          FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: nt(16))),
        ]);
    const steps = ['তৈরি', 'মাল তোলা', 'রওনা'];
    final level = st + 1;
    return Opacity(
      opacity: st == 2 ? .72 : 1,
      child: PCard(
        padding: const EdgeInsets.all(14), ring: st == 0 ? PC.blue : null,
        child: PCol([
          Row(children: [
            PAvatar(ini(t['dsr']), size: 46),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: hs(16.5, w: w7)),
              Text('🚚 ${t['dsr']} · ডেলিভারি ${dayName('${t['date']}')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12.5, color: PC.mut)),
            ])),
            if (st != 2)
              GestureDetector(
                onTap: () => _edit(t, name),
                child: Container(height: 36, padding: const EdgeInsets.symmetric(horizontal: 12), alignment: Alignment.center,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(11), border: Border.all(color: PC.line2, width: 1.5)), child: Text('বদলান', style: hs(13, w: w7, color: PC.ink2))),
              ),
          ]),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final r in srs) PTag('👤 ${r['name']}', bg: PC.tile, fg: PC.ink2, size: 12.5)]),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), decoration: BoxDecoration(color: const Color(0xFFF7F9FC), borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Expanded(flex: 10, child: cell('দোকান', '${t['retailers']}')),
              Expanded(flex: 10, child: cell('কার্টন', lk(units))),
              Expanded(flex: 13, child: cell('মোট', tkp(t['order_value']), end: true)),
            ]),
          ),
          Row(children: [
            for (var k = 0; k < 3; k++) ...[
              if (k > 0) const SizedBox(width: 6),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(height: 6, decoration: BoxDecoration(color: k < level ? PC.green : k == level ? PC.blue : PC.line2, borderRadius: BorderRadius.circular(9))),
                const SizedBox(height: 5),
                Text(steps[k], style: hs(11, w: w7, color: k < level ? PC.green : k == level ? PC.blue : const Color(0xFFA0A8B8))),
              ])),
            ],
          ]),
          if (t['status_key'] == 'dispatched') PBig.line('↩ রওনা বাতিল করুন', fg: PC.red, height: 46, onTap: () => _undo(t, name)),
          if (st == 2)
            Container(height: 50, alignment: Alignment.center, decoration: BoxDecoration(color: PC.greenSoft, borderRadius: BorderRadius.circular(15)), child: Text('✓ রওনা হয়েছে', style: hs(15.5, w: w8, color: PC.green)))
          else
            PBig(st == 1 ? '🚚 রওনা করান (ডিসপ্যাচ)' : '📦 মাল তুলুন →', height: 50, size: 15.5, color: st == 1 ? PC.green : PC.blue, onTap: () async {
              if (st == 1) return _dispatch(t, name);
              await pPush(context, LoadPage(id: int0(t['id']), name: name, trip: t));
              reload();
            }),
          if (st == 1)
            Center(child: GestureDetector(
              onTap: () async {
                await pPush(context, LoadPage(id: int0(t['id']), name: name, trip: t));
                reload();
              },
              child: Text('মালের তালিকা দেখুন', style: hs(13, w: w7, color: PC.blue)),
            )),
        ]),
      ),
    );
  }
}

/// "+ নতুন মার্কেট": 1. whose memos go, 2. who delivers. With [edit] the delivery man and day are fixed.
class _NewMarket extends StatefulWidget {
  const _NewMarket({this.edit});
  final Map<String, dynamic>? edit;
  @override
  State<_NewMarket> createState() => _NewMarketState();
}

class _NewMarketState extends State<_NewMarket> {
  final _today = todayYmd();
  late String _memo = _today;
  late String _delivery = '${widget.edit?['date'] ?? _today}';
  int _step = 1;
  final _sr = <int>{};
  int? _dm;
  Map<String, dynamic>? _data;
  String? _err;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final n = ++_seq;
    setState(() {
      _data = null;
      _err = null;
    });
    try {
      final r = await ApiClient.get('/partner/trips/planner', query: {'order_date': _memo, 'delivery_date': _delivery});
      if (mounted && n == _seq) setState(() => _data = r);
    } on ApiException catch (e) {
      if (mounted && n == _seq) setState(() => _err = e.message);
    }
  }

  String _say(String d) => d == _today ? 'আজ' : d == addDays(_today, -1) ? 'গতকাল' : d == addDays(_today, 1) ? 'কাল' : d == addDays(_today, 2) ? 'পরশু' : dShort(d);

  Future<void> _save() async {
    final dm = widget.edit != null ? int0(widget.edit!['dsr_id']) : _dm!;
    final r = await pAct(context, () => pSend('POST', '/trips', {'sr_ids': _sr.toList(), 'dsr_id': dm, 'order_date': _memo, 'delivery_date': _delivery}),
        ok: widget.edit != null ? 'মার্কেট বদলানো হয়েছে' : 'মার্কেট তৈরি হয়েছে · এখন মাল তুলুন');
    if (r != null && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final srs = pl(_data?['srs']), dms = pl(_data?['dsrs']);
    final can = srs.where((s) => s['completed'] == true).toList();
    final pick = srs.where((s) => _sr.contains(int0(s['id']))).toList();
    final value = pick.fold<double>(0, (a, s) => a + num0(s['value']));
    final one = _step == 1;
    final days = one ? [for (var i = 0; i > -7; i--) addDays(_today, i)] : [for (var i = 0; i < 3; i++) addDays(_today, i)].where((d) => d.compareTo(_memo) >= 0).toList();
    final chosen = one ? _memo : _delivery;
    return PCol([
      Row(children: [
        Container(width: 28, height: 28, alignment: Alignment.center, decoration: const BoxDecoration(color: PC.blue, shape: BoxShape.circle), child: Text('$_step', style: nt(13, color: Colors.white, h: 1))),
        const SizedBox(width: 10),
        Expanded(child: Text(one ? 'কোন SR-দের মেমো যাবে?' : 'কে ডেলিভারি দেবে?', style: hs(18, w: w8))),
        PTag(one ? '${_sr.length} জন' : '${pick.length} SR · ${tkp(value)}', size: 12),
      ]),
      Row(children: [
        Text(one ? '📝 মেমোর দিন' : '🚚 ডেলিভারি', style: hs(12.5, w: w7, color: PC.mut)),
        const SizedBox(width: 8),
        Expanded(child: PPills<String>(
          idle: PC.tile, items: [for (final d in days) (d, _say(d))], value: chosen,
          onTap: (d) {
            if (d == chosen) return;
            setState(() {
              if (one) {
                _memo = d;
                _sr.clear();
                if (widget.edit == null && _delivery.compareTo(d) < 0) _delivery = d;
              } else {
                _delivery = d;
                _dm = null;
              }
            });
            _load();
          },
        )),
      ]),
      if (one && can.length > 1)
        Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            onTap: () => setState(() {
              final all = can.map((s) => int0(s['id'])).toSet();
              if (_sr.containsAll(all)) {
                _sr.clear();
              } else {
                _sr.addAll(all);
              }
            }),
            child: Text(_sr.length == can.length ? 'সব বাদ দিন' : '✓ সব বাছুন', style: hs(13, w: w8, color: PC.blue)),
          ),
        ),
      if (_err != null)
        PNote.bad(_err!)
      else if (_data == null)
        const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: PC.blue)))
      else if (one) ...[
        if (srs.isEmpty) PEmpty('${_say(_memo)}-এর কোনো মেমো মার্কেটে যাওয়ার অপেক্ষায় নেই।'),
        for (final s in srs)
          POption(
            on: _sr.contains(int0(s['id'])), opacity: s['completed'] == true ? 1 : .5,
            onTap: s['completed'] != true
                ? () => pToast(context, '${s['name']} এখনো আজকের অর্ডার কাটা শেষ করেননি।', error: true)
                : () => setState(() => _sr.contains(int0(s['id'])) ? _sr.remove(int0(s['id'])) : _sr.add(int0(s['id']))),
            child: Row(children: [
              PAvatar(ini(s['name'], 2), size: 44, square: true, bg: personColor(s['id'])),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${s['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15.5, w: w7)),
                Text('${s['company']} · ${bn(s['orders'])} মেমো · ${bn(s['retailers'])} দোকান${s['completed'] == true ? '' : ' · অর্ডার চলছে'}', style: hs(12, color: PC.mut)),
              ])),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(tkp(s['value']), style: nt(14)), const SizedBox(height: 6), PTick(_sr.contains(int0(s['id'])))]),
            ]),
          ),
      ] else ...[
        if (dms.isEmpty) const PEmpty('কোনো চালু ডেলিভারি ম্যান নেই।'),
        for (final d in dms)
          Builder(builder: (_) {
            final open = d['open_trip'] != null;
            final gone = d['trip'] != null && d['trip_status'] != 'pending';
            final busy = open || gone;
            return POption(
              on: _dm == int0(d['id']), opacity: busy ? .5 : 1,
              onTap: busy ? () => pToast(context, open ? '${d['name']}-এর আগের মার্কেটের হিসাব বাকি।' : '${d['name']} এই দিনে আগেই রওনা হয়েছে।', error: true) : () => setState(() => _dm = int0(d['id'])),
              child: Row(children: [
                PAvatar(ini(d['name'])),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${d['name']}', style: hs(15.5, w: w7)),
                  Text(open ? 'আগের মার্কেটের হিসাব বাকি' : gone ? 'এই দিনে রওনা হয়ে গেছে' : d['trip'] != null ? 'মার্কেট আছে · এটার সাথে যোগ হবে' : '${_say(_delivery)} খালি', style: hs(12, color: PC.mut)),
                ])),
                PTick(_dm == int0(d['id']), round: true),
              ]),
            );
          }),
        if (_dm != null) PNote.plain('সারাংশ: ${pick.length} SR · ${pick.fold<int>(0, (a, s) => a + int0(s['retailers']))} দোকান · ${dms.where((d) => int0(d['id']) == _dm).map((d) => d['name']).join()} · ${_say(_delivery)}'),
      ],
      Row(children: [
        SizedBox(width: 96, child: PBig.soft('← আগে', height: 58, onTap: () => one ? Navigator.pop(context) : setState(() => _step = 1))),
        const SizedBox(width: 10),
        Expanded(
          child: one
              ? (widget.edit != null
                  ? PBig(_sr.isEmpty ? 'SR বাছুন' : 'যোগ করুন · ${tkp(value)}', onTap: _sr.isEmpty ? null : _save)
                  : PBig(_sr.isEmpty ? 'SR বাছুন' : 'পরের ধাপ →', onTap: _sr.isEmpty ? null : () => setState(() => _step = 2)))
              : PBig(_dm == null ? 'ডেলিভারি ম্যান বাছুন' : 'মার্কেট বানান · ${tkp(value)}', size: 16, onTap: _dm == null ? null : _save),
        ),
      ]),
    ]);
  }
}

/// PMLoad — মাল তুলুন: tick each product as it goes on the van, change the quantity, add extra goods.
class LoadPage extends StatefulWidget {
  const LoadPage({super.key, required this.id, required this.name, required this.trip});
  final int id;
  final String name;
  final Map<String, dynamic> trip;
  @override
  State<LoadPage> createState() => _LoadPageState();
}

class _LoadPageState extends State<LoadPage> {
  late Map<String, dynamic> _trip = widget.trip;
  String _co = '';
  // Changes not confirmed by the server yet (shown at once).
  final _qty = <int, int>{};
  final _tick = <int, bool>{};
  final _timers = <int, Timer>{};
  Future<void> _chain = Future.value();
  int _open = 0;

  @override
  void dispose() {
    // left right after a change: still save it
    for (final pid in _timers.keys.toList()) {
      _timers.remove(pid)?.cancel();
      _put(pid, {'loaded_pcs': _qty[pid]});
    }
    super.dispose();
  }

  List<Map<String, dynamic>> get _items => pl(_trip['items']);
  int _pid(Map p) => int0(p['product_id']);
  int _q(Map p) => _qty[_pid(p)] ?? int0(p['loaded_pcs']);
  bool _on(Map p) => _tick[_pid(p)] ?? p['checked'] == true;

  /// One request at a time, in order; the server's trip replaces the local changes when the last one is back.
  Future<void> _put(int pid, Map<String, dynamic> body) {
    _open++;
    return _chain = _chain.then((_) async {
      Map<String, dynamic>? trip;
      String? err;
      try {
        trip = pm((await pSend('PUT', '/trips/${widget.id}/items/$pid', body))['trip']);
      } on ApiException catch (e) {
        err = e.message;
        try {
          trip = pm((await ApiClient.get('/partner/trips/${widget.id}'))['trip']);
        } catch (_) {}
      }
      _open--;
      if (!mounted) return;
      if (err != null) pToast(context, err, error: true);
      if (_open == 0 && _timers.isEmpty) {
        setState(() {
          if (trip != null) _trip = trip;
          _qty.clear();
          _tick.clear();
        });
      }
    });
  }

  void _setQty(Map p, num v) {
    final pid = _pid(p);
    setState(() => _qty[pid] = v < 0 ? 0 : v.round());
    _timers[pid]?.cancel();
    _timers[pid] = Timer(const Duration(milliseconds: 450), () {
      _timers.remove(pid);
      _put(pid, {'loaded_pcs': _qty[pid]});
    });
  }

  void _toggle(Map p) {
    final on = !_on(p);
    setState(() => _tick[_pid(p)] = on);
    _put(_pid(p), {'checked': on});
  }

  Future<void> _flush() async {
    for (final pid in _timers.keys.toList()) {
      _timers.remove(pid)?.cancel();
      _put(pid, {'loaded_pcs': _qty[pid]});
    }
    await _chain;
  }

  Future<void> _all() async {
    await _flush();
    if (!mounted) return;
    final r = await pAct(context, () => pSend('POST', '/trips/${widget.id}/check-all'));
    if (r != null && mounted) setState(() => _trip = pm(r['trip']));
  }

  Future<void> _extra() async {
    await _flush();
    if (!mounted) return;
    final r = await pAct(context, () => ApiClient.get('/partner/products'), quiet: true);
    if (r == null || !mounted) return;
    final have = _items.map(_pid).toSet();
    final all = pl(r['products']).where((p) => p['priced'] == true && p['status_key'] == 'active' && int0(p['available_pcs']) > 0 && !have.contains(int0(p['id']))).toList();
    final p = await pickProduct(context, all, title: 'বাড়তি পণ্য', sub: 'মেমোর বাইরে ভ্যানে তুলুন · রেডি সেলে বিক্রি হবে');
    if (p == null || !mounted) return;
    final q = int0(p['qty_per_unit']) < 1 ? 1 : int0(p['qty_per_unit']);
    final pcs = int0(p['available_pcs']) < q ? int0(p['available_pcs']) : q;
    final t = await pAct(context, () => pSend('POST', '/trips/${widget.id}/items', {'product_id': p['id'], 'pcs': pcs}), ok: '${p['name']} যোগ হলো');
    if (t != null && mounted) setState(() => _trip = pm(t['trip']));
  }

  Future<void> _drop(Map p) async {
    if (!await confirm(context, '${p['name']} সরাবেন?', danger: true, yes: 'সরান')) return;
    await _flush();
    if (!mounted) return;
    final r = await pAct(context, () => pSend('DELETE', '/trips/${widget.id}/items/${_pid(p)}'));
    if (r != null && mounted) setState(() => _trip = pm(r['trip']));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items, dn = items.where(_on).length, all = items.isNotEmpty && dn == items.length;
    final cos = items.map((p) => '${p['company']}').toSet().toList();
    final less = items.where((p) => _q(p) < int0(p['ordered_pcs'])), more = items.where((p) => p['extra'] != true && _q(p) > int0(p['ordered_pcs']));
    final srs = pl(_trip['srs']).map((s) => s['name']).join(', ');
    return PPage(
      title: 'মাল তুলুন', sub: widget.name,
      foot: PBig(all ? '✓ মাল তোলা শেষ · সাবমিট' : '${items.length - dn}টি পণ্যে টিক দেওয়া বাকি', color: PC.green, onTap: !all ? null : () async {
        await _flush();
        if (!context.mounted) return;
        pToast(context, 'মাল তোলা শেষ · এখন রওনা করান');
        Navigator.pop(context);
      }),
      children: () => [
        PCard(child: Row(children: [
          SizedBox(
            width: 72, height: 72,
            child: Stack(alignment: Alignment.center, children: [
              TweenAnimationBuilder<double>(
                tween: Tween(end: items.isEmpty ? 0 : dn / items.length), duration: const Duration(milliseconds: 400), curve: kEase,
                builder: (_, v, _) => SizedBox(width: 64, height: 64, child: CircularProgressIndicator(value: v, strokeWidth: 7, color: all ? PC.green : PC.blue, backgroundColor: const Color(0xFFEEF1F6))),
              ),
              Text('$dn/${items.length}', style: nt(15, w: w8)),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('🚚 ${_trip['dsr']}', style: hs(15.5, w: w7)),
            Text('SR: $srs · ${bn(_trip['retailers'])} দোকান', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(12.5, color: PC.mut)),
            Text(all ? '✓ সব তোলা হয়েছে' : '${items.length - dn}টি পণ্য তোলা বাকি', style: hs(12.5, w: w7, color: all ? PC.green : PC.amber)),
          ])),
        ])),
        PPills<String>(
          items: [('', 'সব'), if (cos.length > 1) for (final c in cos) (c, c)], value: _co, onTap: (v) => setState(() => _co = v),
          end: GestureDetector(onTap: _all, child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), decoration: BoxDecoration(color: PC.greenSoft, borderRadius: BorderRadius.circular(99)),
              child: Text('✓ সব তোলা', style: hs(13, w: w7, color: PC.green, h: 1.3)))),
        ),
        Container(
          clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: PC.shadow),
          child: Column(children: [for (final p in items.where((p) => _co.isEmpty || p['company'] == _co)) _row(p)]),
        ),
        PDashed('+ বাড়তি পণ্য ভ্যানে তুলুন', height: 52, onTap: _extra),
        if (less.isNotEmpty || more.isNotEmpty)
          PNote([
            if (less.isNotEmpty) '⚠ কম তোলা: ${less.map((p) => '${p['name']} ${qtyOf(p, int0(p['ordered_pcs']) - _q(p))}').join(', ')} — এই দোকানগুলো কম পাবে।',
            if (more.isNotEmpty) 'বেশি: ${more.map((p) => '${p['name']} +${qtyOf(p, _q(p) - int0(p['ordered_pcs']))}').join(', ')} — ভ্যানে বাড়তি থাকবে, সন্ধ্যায় মিলাতে হবে।',
          ].join(' ')),
      ],
    );
  }

  Widget _row(Map<String, dynamic> p) {
    final on = _on(p), q = _q(p), df = q - int0(p['ordered_pcs']), extra = p['extra'] == true;
    final short = q > int0(p['stock_pcs']);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: on ? const Color(0xFFF2FBF5) : Colors.white, border: const Border(bottom: BorderSide(color: PC.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Semantics(
            button: true, label: 'টিক ${p['name']}', checked: on,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque, onTap: () => _toggle(p),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(on), tween: Tween(begin: on ? .7 : 1, end: 1), duration: const Duration(milliseconds: 450), curve: Curves.easeOutBack,
                builder: (_, s, child) => Transform.scale(scale: s, child: child),
                child: Container(
                  width: 34, height: 34, alignment: Alignment.center,
                  decoration: BoxDecoration(color: on ? PC.green : Colors.white, borderRadius: BorderRadius.circular(13), border: on ? null : Border.all(color: const Color(0xFFC9D2E3), width: 2)),
                  child: on ? const Svg('<path d="M5 12.5l4.5 4.5L19 7.5"/>', size: 20, color: Colors.white, stroke: 3.2) : null,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          PImg(p),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(14.5, w: w7)),
            Text(extra ? 'মেমোর বাইরে' : 'মেমো ${qtyOf(p, p['ordered_pcs'])}', style: hs(11.5, color: PC.mut)),
            if (short) Text('⚠ গুদামে আছে ${qtyOf(p, p['stock_pcs'])}', style: hs(11.5, w: w6, color: PC.red)),
          ])),
          if (extra)
            GestureDetector(onTap: () => _drop(p), child: const PTag('বাড়তি ✕'))
          else if (df != 0)
            PTag(df < 0 ? '${qtyOf(p, -df)} কম' : '+${qtyOf(p, df)} বেশি', bg: df < 0 ? PC.redSoft : PC.soft, fg: df < 0 ? PC.red : PC.blue, size: 11),
        ]),
        Padding(padding: const EdgeInsets.only(top: 8, left: 44), child: PBoxPcs(p: p, pcs: q, onChange: (v) => _setQty(p, v))),
      ]),
    );
  }
}

/// Searchable product list in a sheet.
Future<Map<String, dynamic>?> pickProduct(BuildContext context, List<Map<String, dynamic>> all, {required String title, String? sub}) {
  var q = '';
  final c = TextEditingController();
  return pSheet<Map<String, dynamic>>(context, (s, set) {
    final list = all.where((p) => q.isEmpty || '${p['name']}'.toLowerCase().contains(q)).take(40).toList();
    return PCol([
      PSheetHead(title: title, sub: sub),
      PInput(c, '🔍 পণ্য খুঁজুন', onChanged: (v) => set(() => q = v.trim().toLowerCase())),
      if (list.isEmpty) const PEmpty('কোনো পণ্য পাওয়া যায়নি।'),
      for (final p in list)
        POption(
          on: false, onTap: () => Navigator.pop(s, p),
          child: Row(children: [
            PImg(p, size: 42),
            const SizedBox(width: 12),
            Expanded(child: Text('${p['name']}', style: hs(15, w: w7))),
            const SizedBox(width: 8),
            Text('গুদামে ${qtyOf(p, p['available_pcs'])}', style: hs(12, color: PC.mut)),
          ]),
        ),
    ]);
  });
}
