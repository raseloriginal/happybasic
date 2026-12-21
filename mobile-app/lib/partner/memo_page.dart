import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../ui/base_map.dart';
import '../ui/common.dart' show confirm;
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';
import 'pkit.dart';
import 'trips_page.dart';

/// PMMemo — মেমো by SR, as a list or on the map.
class MemoPage extends StatefulWidget {
  const MemoPage({super.key});
  @override
  State<MemoPage> createState() => _MemoPageState();
}

class _MemoPageState extends State<MemoPage> with PLoad {
  int _day = 0; // 0 today, 1 yesterday, 2 last 7 days
  int? _sr;
  int _co = 0;
  bool _map = false;

  @override
  String get cacheKey => 'orders_$_day';
  @override
  Future<Map<String, dynamic>> fetch() {
    final t = todayYmd();
    return ApiClient.get('/partner/orders', query: {'from': addDays(t, [0, -1, -6][_day]), 'to': addDays(t, [0, -1, 0][_day])});
  }

  List<Map<String, dynamic>> get _all => pl(data?['orders']);
  bool _live(Map o) => o['status_key'] != 'cancelled';

  @override
  Widget build(BuildContext context) {
    final all = _all, srs = pl(data?['srs']).where((s) => all.any((o) => o['sr_id'] == s['id'])).toList();
    final cos = {for (final o in all) int0(o['company_id']): '${o['company']}'};
    final list = all.where((o) => (_sr == null || o['sr_id'] == _sr) && (_co == 0 || int0(o['company_id']) == _co)).toList()
      ..sort((a, b) => (_live(a) ? 0 : 1) - (_live(b) ? 0 : 1));
    final live = list.where(_live).toList();
    final sel = srs.where((s) => s['id'] == _sr).firstOrNull;
    return PPage(
      title: 'মেমো', sub: 'SR বাছুন · তার মেমো দেখুন', nav: 1,
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      children: () => [
        SizedBox(
          height: 112,
          child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
            _srTile(null, 'সব', 'সব SR', all.where(_live).length, PC.ink),
            for (final s in srs) _srTile(int0(s['id']), ini(s['name']), '${s['name']}', all.where((o) => _live(o) && o['sr_id'] == s['id']).length, personColor(s['id'])),
          ]),
        ),
        PPills<int>(small: true, on: PC.ink, items: const [(0, 'আজ'), (1, 'গতকাল'), (2, '7 দিন')], value: _day, onTap: (v) {
          _day = v;
          _sr = null;
          _co = 0;
          reload(clear: true);
        }),
        if (cos.length > 1) PPills<int>(small: true, on: PC.ink, items: [(0, 'সব কোম্পানি'), for (final e in cos.entries) (e.key, e.value)], value: _co, onTap: (v) => setState(() => _co = v)),
        PSeg(solid: true, items: const ['☰ তালিকা', '🗺 ম্যাপ'], index: _map ? 1 : 0, onTap: (i) => setState(() => _map = i == 1)),
        if (_map) _mapBox(live),
        PCard(child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${sel == null ? 'সব SR' : '${sel['name']} · ${sel['company']}'} · ${['আজ', 'গতকাল', '7 দিন'][_day]}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12.5, color: PC.mut)),
            Text(tkp(live.fold<double>(0, (a, o) => a + num0(o['sr_total']))), style: nt(26, w: w8)),
          ])),
          PTag('${live.length}টি মেমো', size: 12),
        ])),
        if (!_map) ...[
          if (list.isEmpty) const PEmpty('কোনো মেমো নেই।'),
          for (final o in list)
            Opacity(
              opacity: _live(o) ? 1 : .55,
              child: PCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), onTap: () => _open(o),
                child: Row(children: [
                  PAvatar(ini(o['sr']), size: 38, square: true, bg: personColor(o['sr_id'])),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${o['retailer']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w7)),
                    Text('${_sr == null ? '${o['sr']} · ' : ''}${bn(pl(o['items']).length)}টি পণ্য · ${statusBnKey('${o['status_key']}')}${_day == 2 ? ' · ${dShort(o['date'])}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12, color: PC.mut)),
                  ])),
                  const SizedBox(width: 8),
                  Text(tkp(_total(o)), style: nt(15)),
                  const SizedBox(width: 8),
                  Text('›', style: hs(18, color: const Color(0xFFB4BCCB), h: 1)),
                ]),
              ),
            ),
        ],
        if (live.isNotEmpty) PDashed('📦 সামারি (ভ্যানে তোলার তালিকা)', height: 56, onTap: () => _summary(live)),
        PDashed('🚚 মার্কেটে পাঠান →', height: 56, onTap: () async {
          await pPush(context, const TripsPage());
          reload();
        }),
      ],
    );
  }

  /// Total ordered qty per product across the listed memos — what the DM loads on the van.
  Future<void> _summary(List<Map<String, dynamic>> orders) async {
    final by = <int, Map<String, dynamic>>{};
    for (final o in orders) {
      for (final i in pl(o['items'])) {
        final e = by.putIfAbsent(int0(i['product_id']), () => {...i, 'pcs': 0});
        e['pcs'] = int0(e['pcs']) + int0(i['pcs']);
      }
    }
    final rows = by.values.toList()..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
    final sel = pl(data?['srs']).where((s) => s['id'] == _sr).firstOrNull;
    await pSheet(context, (s, set) => PCol([
          PSheetHead(lead: const Text('📦', style: TextStyle(fontSize: 30)), title: 'ভ্যানে তোলার সামারি', sub: '${sel == null ? 'সব SR' : sel['name']} · ${['আজ', 'গতকাল', '7 দিন'][_day]} · ${bn(orders.length)}টি মেমো · ${bn(rows.length)}টি পণ্য'),
          for (final i in rows)
            Container(
              padding: const EdgeInsets.only(bottom: 10), decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PC.line2))),
              child: Row(children: [
                PImg(i, size: 48),
                const SizedBox(width: 10),
                Expanded(child: Text('${i['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(14.5, w: w7))),
                const SizedBox(width: 8),
                Text(qtyOf(i, i['pcs']), style: nt(15)),
              ]),
            ),
        ]));
  }

  Widget _srTile(int? id, String a, String n, int c, Color color) {
    final on = _sr == id;
    return GestureDetector(
      onTap: () => setState(() => _sr = id),
      child: Container(
        width: 74, margin: const EdgeInsets.only(right: 8), padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        decoration: BoxDecoration(color: on ? PC.softer : Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: on ? PC.blue : Colors.white, width: 2), boxShadow: PC.shadow),
        child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          PAvatar(a, size: 42, bg: color),
          Text(n, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12.5, w: w7, h: 1.3)),
          PTag('$c', bg: on ? PC.blue : PC.tile, fg: on ? Colors.white : PC.mut, size: 11),
        ]),
      ),
    );
  }

  Widget _mapBox(List<Map<String, dynamic>> orders) {
    final pins = orders.where((o) => num0(o['lat']) != 0 && num0(o['lng']) != 0).toList();
    if (pins.isEmpty) return const PCard(child: PEmpty('ম্যাপে দেখানোর মতো দোকান নেই।'));
    final pts = [for (final o in pins) LatLng(num0(o['lat']), num0(o['lng']))];
    return Container(
      height: 300, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: PC.shadow),
      child: Stack(children: [
        FlutterMap(
          key: ValueKey('$_day-$_sr-$_co-${pins.length}'),
          options: MapOptions(
            backgroundColor: const Color(0xFFEEF1F6), maxZoom: 21,
            initialCenter: pts.first, initialZoom: 14,
            initialCameraFit: pts.toSet().length > 1 ? CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(44), maxZoom: 16) : null,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          ),
          children: [
            if (kMapTiles) const BaseMapLayer(),
            MarkerLayer(markers: [
              for (final o in pins)
                Marker(
                  point: LatLng(num0(o['lat']), num0(o['lng'])), width: 36, height: 36,
                  child: GestureDetector(
                    onTap: () => _open(o),
                    child: Container(alignment: Alignment.center, decoration: BoxDecoration(color: personColor(o['sr_id']), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 3))]),
                        child: Text(ini(o['retailer']), style: hs(12, w: w8, color: Colors.white, h: 1))),
                  ),
                ),
            ]),
          ],
        ),
        const MapCredit(),
        Positioned(left: 12, bottom: 22, child: PTag('📍 পিনে চাপ দিলে মেমো খুলবে', bg: Colors.white, fg: PC.ink2)),
      ]),
    );
  }

  /// Delivered memos show what was really delivered.
  bool _sold(Map o) => ['delivered', 'due', 'partial'].contains(o['status_key']);
  double _total(Map o) => _sold(o) ? num0(o['delivered_total']) : num0(o['sr_total']);

  Future<void> _open(Map<String, dynamic> o) async {
    var tab = 0;
    List<Map<String, dynamic>>? past;
    String? pastErr;
    Future<void> load(StateSetter set) async {
      if (past != null || o['retailer_id'] == null) return;
      try {
        final r = await ApiClient.get('/partner/shops/${o['retailer_id']}/orders');
        set(() => past = pl(r['orders']).where((x) => x['id'] != o['id']).toList());
      } on ApiException catch (e) {
        set(() => pastErr = e.message);
      }
    }

    await pSheet(context, (s, set) => PCol([
          PSheetHead(lead: PAvatar(ini(o['retailer']), size: 48, square: true, bg: personColor(o['sr_id'])), title: '${o['retailer']}', sub: 'SR ${o['sr']} · ${o['company']} · ${dShort(o['date'])}'),
          PSeg(items: const ['🧾 ইনভয়েস', '🕘 আগের হিস্ট্রি'], index: tab, onTap: (i) {
            set(() => tab = i);
            if (i == 1) load(set);
          }),
          if (tab == 0) ..._invoice(s, o) else if (pastErr != null) PNote.bad(pastErr!) else if (o['retailer_id'] == null) const PEmpty('আগের হিস্ট্রি নেই।') else if (past == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: PC.blue))) else ..._history(past!),
        ]));
  }

  List<Widget> _invoice(BuildContext s, Map<String, dynamic> o) {
    final items = pl(o['items']);
    final over = items.fold<double>(0, (a, i) => a + (num0(i['oc']) > 0 ? num0(i['oc']) : 0)), com = items.fold<double>(0, (a, i) => a + (num0(i['oc']) < 0 ? -num0(i['oc']) : 0));
    final net = over - com, dead = !_live(o);
    Future<void> run(String path, String q, String body) async {
      if (!await confirm(s, q, body: body, yes: 'হ্যাঁ', danger: !dead)) return;
      if (s.mounted) Navigator.pop(s);
      await act(() => pSend('POST', '/orders/${o['id']}/$path'));
    }

    return [
      if (dead)
        PNote.bad('বাতিল${'${o['cancel_reason'] ?? ''}'.isEmpty ? '' : ' · ${cancelReasonBn('${o['cancel_reason']}')}'}', center: false)
      else
        PNote('🧾 ${o['code']} · ${o['time']} · ${statusBnKey('${o['status_key']}')}${o['dsr'] != null ? ' · 🚚 ${o['dsr']}' : ''}', bg: PC.greenSoft, fg: PC.green),
      for (final i in items)
        Container(
          padding: const EdgeInsets.only(bottom: 10), decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: PC.line2))),
          child: Row(children: [
            PImg(i),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${i['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(14.5, w: w7)),
              Text('${qtyOf(i, i['pcs'])} × SR ${tkp(i['sr_rate_pc'])} · বেজ ${tkp(i['base_rate_pc'])}', style: hs(12, color: PC.mut)),
              if (_sold(o) && int0(i['delivered_pcs']) != int0(i['pcs'])) Text('ডেলিভারি হয়েছে ${qtyOf(i, i['delivered_pcs'])}', style: hs(12, w: w6, color: PC.amber)),
            ])),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(tkp(i['total']), style: nt(14.5)),
              if (num0(i['oc']).abs() > .004) num0(i['oc']) > 0 ? PTag.ok('ওভার ${tks(i['oc'])}', size: 11) : PTag.bad('কমিশন ${tkp(i['oc'])}', size: 11),
            ]),
          ]),
        ),
      PKv('মোট', tkp(o['sr_total']), bold: true, size: 22, color: PC.blue),
      if (_sold(o)) ...[
        PKv('ডেলিভারি হয়েছে', tkp(o['delivered_total'])),
        PKv('জমা', tkp(o['paid']), color: PC.green),
        if (num0(o['due']) > 0) PKv('বাকি', tkp(o['due']), color: PC.red),
      ],
      Row(children: [
        PStat('SR ওভার', tks(over), bg: PC.greenSoft, fg: PC.green, size: 17),
        const SizedBox(width: 8),
        PStat('কমিশন', tkp(-com), bg: PC.redSoft, fg: PC.red, size: 17),
        const SizedBox(width: 8),
        PStat('নিট', tks(net), size: 17),
      ]),
      if (o['editable'] == true) PBig.line('মেমো বাতিল করুন', fg: PC.red, height: 48, size: 14, onTap: () => run('cancel', 'মেমো বাতিল করবেন?', 'দোকান এই মাল পাবে না।')),
      if (dead && o['trip'] == null && o['sr_id'] != null) PBig.line('আবার চালু করুন', height: 48, size: 14, onTap: () => run('restore', 'মেমো আবার চালু করবেন?', 'মেমোটি আবার অপেক্ষমান তালিকায় যাবে।')),
    ];
  }

  List<Widget> _history(List<Map<String, dynamic>> past) {
    final month = todayYmd().substring(0, 7);
    final count = <String, int>{};
    for (final o in past) {
      for (final i in pl(o['items'])) {
        count['${i['name']}'] = (count['${i['name']}'] ?? 0) + int0(i['pcs']);
      }
    }
    final top = count.entries.isEmpty ? '—' : (count.entries.toList()..sort((a, b) => b.value - a.value)).first.key;
    if (past.isEmpty) return const [PEmpty('গত 90 দিনে আর কোনো মেমো নেই।')];
    return [
      Row(children: [
        PStat('এই মাসে', tkp(past.where((o) => '${o['date']}'.startsWith(month)).fold<double>(0, (a, o) => a + _total(o))), bg: PC.soft, fg: PC.blue, size: 17),
        const SizedBox(width: 8),
        PStat('বেশি নেয়', top, size: 14),
      ]),
      for (final o in past.take(30))
        Row(children: [
          Container(
            width: 46, padding: const EdgeInsets.symmetric(vertical: 6), decoration: BoxDecoration(color: PC.tile, borderRadius: BorderRadius.circular(12)),
            child: Column(children: [Text(dShort(o['date']).split(' ').first, style: nt(16, h: 1.1)), Text(dShort(o['date']).split(' ').last, style: hs(10.5, color: PC.mut))]),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(pl(o['items']).take(3).map((i) => i['name']).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(13.5, w: w7)),
            Text('${bn(pl(o['items']).length)}টি পণ্য · ${o['company']}', style: hs(11.5, color: PC.mut)),
          ])),
          const SizedBox(width: 8),
          Text(tkp(_total(o)), style: nt(14.5)),
        ]),
    ];
  }
}
