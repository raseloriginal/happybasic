import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/geo_filter.dart';
import '../core/offline.dart';
import '../core/realtime.dart';
import '../core/tracker.dart';
import '../ui/base_map.dart';
import '../ui/common.dart';
import '../ui/dkit.dart';
import '../ui/flow_line.dart';
import '../ui/hkit.dart';
import '../ui/me_layer.dart';
import '../ui/pwa_kit.dart';
import 'ready_sale_page.dart';
import 'stop_page.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

String statusBn(String s) => switch (s) {
      'Delivered' => 'ডেলিভারি হয়েছে',
      'Due' => 'বাকি',
      'Partial' => 'আংশিক',
      'Cancelled' => 'বাতিল',
      'Pending' => 'বাকি আছে',
      _ => s,
    };

/// What the shop should pay for the pieces that will be delivered (ordered, capped by van stock, minus cancelled ones).
double stopBill(Map<String, dynamic> s) {
  var t = 0.0;
  for (final c in (s['companies'] as List? ?? [])) {
    final co = _m(c);
    if (co['ready_sale'] == true || co['cancelled'] == true) continue;
    for (final i in (co['items'] as List? ?? [])) {
      final it = _m(i);
      final ordered = int0(it['ordered_qty']), stock = int0(it['stock']);
      t += (ordered < stock ? ordered : stock) * num0(it['sr_rate']);
    }
  }
  t -= num0(s['credit']); // earlier damage / cash above a bill
  return t < 0 ? 0 : t;
}

/// Ready sales at this shop: paid in cash on the spot.
double stopReady(Map s) {
  var t = 0.0;
  for (final c in (s['companies'] as List? ?? [])) {
    if (_m(c)['ready_sale'] != true) continue;
    for (final i in (_m(c)['items'] as List? ?? [])) {
      t += int0(_m(i)['qty']) * num0(_m(i)['sr_rate']);
    }
  }
  return t;
}

/// Cash taken at a stop: ready sales always; once the stop is done, paid_amount (ready sales included) + old due collected.
double stopCash(Map s) => s['status'] == 'Pending' ? stopReady(s) : num0(s['paid_amount']) + num0(s['old_due_collected']) + num0(s['advance']);

int stopItems(Map s) {
  var n = 0;
  for (final c in (s['companies'] as List? ?? [])) {
    n += ((_m(c)['items'] as List?) ?? const []).length;
  }
  return n;
}

String stopMemo(Map s) {
  for (final c in (s['companies'] as List? ?? [])) {
    final co = _m(c);
    if (co['ready_sale'] != true && '${co['order_code'] ?? ''}'.isNotEmpty) return '${co['order_code']}';
  }
  return '';
}

/// Opens one shop's delivery (DMD) for the loaded `/dsr/delivery` payload [d]; true when something was saved.
Future<bool?> openStop(BuildContext context, Map<String, dynamic> s, Map<String, dynamic> d) {
  final trip = d['trip'] == null ? null : _m(d['trip']);
  return Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => StopPage(
        stop: s,
        reasons: ((d['cancelReasons'] as List?) ?? const []).map((e) => '$e').toList(),
        editable: trip != null && trip['editable'] == true,
        damageProducts: ((d['damageProducts'] as List?) ?? const []).map(_m).toList(),
        vanStock: ((d['vanStock'] as List?) ?? const []).map(_m).toList(),
      )));
}

/// Stop marker / list number: ✓ delivered, ! short or due, ✕ cancelled, else the route number.
({String text, Color bg, Color fg}) stopDot(Map s, int number) => switch ('${s['status']}') {
      'Delivered' => (text: '✓', bg: HC.blue, fg: Colors.white),
      'Due' || 'Partial' => (text: '!', bg: HC.red, fg: Colors.white),
      'Cancelled' => (text: '×', bg: HC.chip, fg: HC.muted),
      _ => (text: bn(number), bg: HC.ink, fg: Colors.white),
    };

/// DM2 — today's shops: sky header (done / cash), route map with numbered pins, the route list.
class DeliveryPage extends StatefulWidget {
  const DeliveryPage({super.key, this.active = true, this.onBack});
  final VoidCallback? onBack;
  /// The tab is on screen: live GPS runs only then.
  final bool active;
  @override
  State<DeliveryPage> createState() => _DeliveryPageState();
}

class _DeliveryPageState extends State<DeliveryPage> {
  final _map = MapController();
  String? _date; // null = the open trip
  double? _lat, _lng;
  LatLng? _start; // where the DM was when the day began: the green line starts here
  bool _follow = false; // the map opens on the whole route; the my-location button follows me
  Map<String, dynamic>? _data;
  Object? _error;
  bool _loading = true;
  bool _stale = false;
  StreamSubscription? _sync, _live;

  @override
  void initState() {
    super.initState();
    _load();
    _sync = OfflineQueue.instance.onSynced.listen((_) => _load(silent: true));
    _live = Realtime.instance.events.listen((_) => _load(silent: true));
    Tracker.instance.fix.addListener(_onFix);
    Tracker.currentOnce().then((p) {
      if (p != null && mounted) {
        setState(() {
          _lat = p.latitude;
          _lng = p.longitude;
          _start ??= LatLng(p.latitude, p.longitude);
        });
      }
    });
  }

  @override
  void dispose() {
    Tracker.instance.fix.removeListener(_onFix);
    _sync?.cancel();
    _live?.cancel();
    super.dispose();
  }

  /// Distances follow me; rebuilt only after a few metres (the dot itself is animated by [MeLayer]).
  void _onFix() {
    final f = Tracker.instance.fix.value;
    if (f == null || !mounted) return;
    if (_lat != null && GeoFilter.metres(_lat!, _lng!, f.lat, f.lng) < 4) return;
    setState(() {
      _lat = f.lat;
      _lng = f.lng;
    });
  }

  void _followMe() {
    if (_lat == null) {
      toast(context, Tracker.instance.problem ?? 'লোকেশন পাওয়া যায়নি।', error: true);
      return;
    }
    try {
      _map.move(LatLng(_lat!, _lng!), 17);
    } catch (_) {/* map not ready */}
    setState(() => _follow = true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = _data == null);
    try {
      final l = await loadCached('dsr_delivery_${_date ?? 'open'}', () => ApiClient.get('/dsr/delivery', query: {'date': _date}));
      if (!mounted) return;
      setState(() {
        _data = l.data;
        _stale = l.stale;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Set<String> get _pendingStops => OfflineQueue.instance.ops.where((o) => o.path.startsWith('/dsr/stops/')).map((o) => o.path.split('/')[3]).toSet();

  double? _dist(Map s) {
    if (_lat == null) return null;
    final lat = num0(s['lat']), lng = num0(s['lng']);
    if (lat == 0 && lng == 0) return null;
    const k = 0.017453292519943295;
    final a = 0.5 - cos((lat - _lat!) * k) / 2 + cos(_lat! * k) * cos(lat * k) * (1 - cos((lng - _lng!) * k)) / 2;
    return 12742000 * asin(sqrt(a));
  }

  /// Visiting order: pending shops nearest-first from where I stand (each next = closest to the previous), then finished ones.
  List<Map<String, dynamic>> _route(List<Map<String, dynamic>> stops) {
    bool has(Map s) => num0(s['lat']) != 0 || num0(s['lng']) != 0;
    final left = stops.where((s) => s['status'] == 'Pending' && has(s)).toList();
    final out = <Map<String, dynamic>>[];
    double? lat = _lat, lng = _lng;
    if (lat == null && left.isNotEmpty) {
      lat = num0(left.first['lat']);
      lng = num0(left.first['lng']);
    }
    while (left.isNotEmpty) {
      left.sort((a, b) => GeoFilter.metres(lat!, lng!, num0(a['lat']), num0(a['lng'])).compareTo(GeoFilter.metres(lat, lng, num0(b['lat']), num0(b['lng']))));
      final n = left.removeAt(0);
      out.add(n);
      lat = num0(n['lat']);
      lng = num0(n['lng']);
    }
    return [...out, ...stops.where((s) => !out.contains(s))];
  }

  void _fitAll(List<Map<String, dynamic>> stops) {
    final pts = [for (final s in stops) if (num0(s['lat']) != 0) LatLng(num0(s['lat']), num0(s['lng']))];
    if (_lat != null) pts.add(LatLng(_lat!, _lng!));
    if (pts.isEmpty) return;
    try {
      if (pts.length == 1) {
        _map.move(pts.first, 17);
      } else {
        _map.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.fromLTRB(48, 140, 48, 300), maxZoom: 18));
      }
    } catch (_) {/* map not ready */}
  }

  Future<void> _open(Map<String, dynamic> s) async {
    final v = await openStop(context, s, _data!);
    if (v == true) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_data == null) {
      return ListView(padding: const EdgeInsets.all(20), children: [
        const SizedBox(height: 80),
        const Icon(Icons.cloud_off_rounded, size: 56, color: HC.faint),
        gap12,
        Text(_error is ApiException ? (_error as ApiException).message : 'লোড করা যায়নি।', textAlign: TextAlign.center, style: hs(14)),
        gap16,
        Center(child: HBtn('আবার চেষ্টা', kind: HBtnKind.line, expand: false, onTap: _load)),
      ]);
    }
    final d = _data!;
    final trip = d['trip'] == null ? null : _m(d['trip']);
    final date = d['selectedDate'].toString();
    final stops = _route(((d['orders'] as List?) ?? const []).map(_m).toList());
    final vanStock = ((d['vanStock'] as List?) ?? const []).map(_m).toList();
    final editable = trip != null && trip['editable'] == true;
    final done = stops.where((s) => s['status'] != 'Pending').length;
    final pending = stops.length - done;
    final cash = stops.fold<double>(0, (a, s) => a + stopCash(s));
    final bill = stops.fold<double>(0, (a, s) => a + (s['status'] == 'Pending' ? stopBill(s) + stopReady(s) : num0(s['paid_amount']) + num0(s['due_amount'])));

    String? banner;
    var returned = false;
    if (trip == null) {
      banner = 'এই তারিখে কোনো ডিসপ্যাচ করা ট্রিপ নেই — অন্য তারিখ বাছুন।';
    } else if (!editable) {
      banner = trip['status_key'] == 'settled' ? 'এই ট্রিপটি সেটেল হয়ে গেছে — শুধু দেখার জন্য।' : 'সেটেলমেন্টের জন্য জমা দেওয়া হয়েছে — পার্টনার যাচাই করছেন। এখন পরিবর্তন করা যাবে না।';
    } else if (trip['settlement_status'] == 'returned') {
      banner = 'পার্টনার ফেরত পাঠিয়েছেন${'${trip['review_note'] ?? ''}'.isNotEmpty ? ': ${trip['review_note']}' : ''}। সংশোধন করে পুনরায় জমা দিন।';
      returned = true;
    }

    return ListenableBuilder(
      listenable: OfflineQueue.instance,
      builder: (context, _) {
        final pend = _pendingStops;
        Widget round(Widget child, {VoidCallback? onTap, String? label, Color bg = Colors.white}) => Semantics(
              button: true, label: label,
              child: GestureDetector(
                onTap: onTap,
                child: Container(
                  width: 46, height: 46,
                  decoration: BoxDecoration(color: bg, shape: BoxShape.circle,
                      boxShadow: const [BoxShadow(color: Color(0x260A1640), blurRadius: 16, offset: Offset(0, 6))]),
                  child: Center(child: child),
                ),
              ),
            );
        return Stack(children: [
          Positioned.fill(child: _buildMap(stops)),
          Positioned(
            left: 18, right: 18, top: top + 12,
            child: Row(children: [
              if (widget.onBack != null) ...[
                round(const Svg('<path d="M15 18l-6-6 6-6"/>', size: 20, color: HC.ink, stroke: 2.4), onTap: widget.onBack, label: 'ফিরে যান'),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Container(
                  height: 46, padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(23),
                      boxShadow: const [BoxShadow(color: Color(0x260A1640), blurRadius: 16, offset: Offset(0, 6))]),
                  child: Row(children: [
                    Expanded(child: Text('আজকের দোকান', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w7))),
                    Text('${bn(done)}/${bn(stops.length)} · নগদ ${tk(cash)}', style: hs(12, color: HC.muted, num: true)),
                  ]),
                ),
              ),
              const SizedBox(width: 10),
              round(const Svg('<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/>', size: 19, color: HC.ink, stroke: 1.9),
                  label: 'তারিখ বাছুন', onTap: () async {
                final last = DateTime.now();
                final init = DateTime.tryParse(date) ?? last;
                final p = await showDatePicker(context: context, initialDate: init.isAfter(last) ? last : init, firstDate: DateTime(2024), lastDate: last);
                if (p == null) return;
                final v = '${p.year}-${p.month.toString().padLeft(2, '0')}-${p.day.toString().padLeft(2, '0')}';
                setState(() => _date = v == todayYmd() ? null : v);
                _load();
              }),
            ]),
          ),
          Positioned(
            right: 18, top: top + 70,
            child: Column(children: [
              round(Icon(Icons.my_location_rounded, size: 19, color: _follow ? Colors.white : HC.ink), bg: _follow ? HC.blue : Colors.white, onTap: _followMe, label: 'আমার অবস্থানে আনুন'),
              const SizedBox(height: 10),
              round(const Svg('<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>', size: 18, color: HC.ink), label: 'সব দোকান দেখুন', onTap: () {
                setState(() => _follow = false);
                _fitAll(stops);
              }),
              const SizedBox(height: 10),
              round(Svg(Ic.plus, size: 20, color: editable ? HC.blue : HC.faint, stroke: 2.4), label: 'রেডি সেল',
                  onTap: editable
                      ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReadySalePage(vanStock: vanStock))).then((v) => v == true ? _load(silent: true) : null)
                      : () => toast(context, 'খোলা ট্রিপ ছাড়া রেডি সেল করা যাবে না।', error: true)),
            ]),
          ),
          Positioned.fill(
            child: MapSheet(
              onRefresh: () => _load(silent: true),
              header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text('রুটের দোকান', style: hs(17, w: w7))),
                  Text('${bn(pending)}টি বাকি · মোট ${tk(bill)}', style: hs(12, color: HC.muted, num: true)),
                ]),
                if (date != todayYmd()) Text(dateBn(date), style: hs(12, w: w6, color: HC.blue, num: true)),
              ]),
              children: [
                if (banner != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: DBanner(banner, returned: returned, muted: trip == null)),
                if (_stale) const Padding(padding: EdgeInsets.only(bottom: 8), child: OfflineBanner()),
                if (stops.isEmpty)
                  HEmpty(trip == null ? 'কোনো ট্রিপ নেই' : 'এই ট্রিপে কোনো অর্ডার নেই', body: 'পার্টনার ট্রিপ দিলে এখানে দোকানগুলো আসবে।')
                else
                  for (var i = 0; i < stops.length; i++)
                    Container(
                      decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: HC.line))),
                      child: _row(stops[i], i + 1, pend.contains('${stops[i]['id']}'), editable),
                    ),
              ],
            ),
          ),
        ]);
      },
    );
  }

  static const _green = Color(0xFF12805C);
  static const _amber = Color(0xFFF59E0B);

  Widget _row(Map<String, dynamic> s, int number, bool queued, bool editable) {
    final st = '${s['status']}';
    final pending = st == 'Pending';
    final note = '${s['cancel_reason'] ?? ''}';
    final dist = _dist(s);
    final sub = !pending && note.isNotEmpty
        ? note
        : [
            if ('${s['address'] ?? ''}'.isNotEmpty) '${s['address']}',
            if (dist != null && pending) (dist < 1000 ? '${bn(dist.round())} মি' : '${bn((dist / 1000).toStringAsFixed(1))} কিমি'),
            tk(pending ? stopBill(s) : stopCash(s)),
          ].join(' · ');
    final req = s['due_request'] is Map ? Map<String, dynamic>.from(s['due_request'] as Map) : null;
    final (chipText, chipBg, chipFg) = queued
        ? ('সিঙ্ক বাকি', HC.chip, HC.ink2)
        : req != null && req['status'] == 'pending'
        ? ('⏳ বাকি অনুমোদন বাকি', const Color(0xFFFFF4E5), const Color(0xFFA35A00))
        : req != null && req['must_return'] == true
        ? ('↩ মাল ফেরত আনুন', const Color(0xFFFFE9E6), HC.red)
        : switch (st) {
            'Delivered' => ('✓ দেওয়া', const Color(0xFFE7F6EE), _green),
            'Partial' => ('আংশিক', const Color(0xFFFFF4E5), const Color(0xFFA35A00)),
            'Due' => ('বাকি ${tk(s['due_amount'])}', const Color(0xFFFFF4E5), const Color(0xFFA35A00)),
            'Cancelled' => ('বাতিল', const Color(0xFFFFE9E6), HC.red),
            _ => ('', HC.chip, HC.ink),
          };
    return InkWell(
      onTap: () => _open(s),
      child: Opacity(
        opacity: st == 'Delivered' ? .65 : 1,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(children: [
            Container(
              width: 30, height: 30, alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: pending ? HC.soft : HC.bg),
              child: Text(bn(number), style: hs(13, w: w7, color: pending ? HC.blue : HC.muted, num: true, h: 1)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${s['retailer_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w6)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12, color: HC.muted, num: true)),
              if (pending && s['van_short'] == true) Text('⚠ ভ্যানে মাল কম', style: hs(11.5, w: w6, color: HC.red)),
            ])),
            const SizedBox(width: 8),
            if (pending && !queued)
              GestureDetector(
                onTap: editable ? () => _open(s) : null,
                child: Container(
                  height: 36, padding: const EdgeInsets.symmetric(horizontal: 14), alignment: Alignment.center,
                  decoration: BoxDecoration(color: editable ? HC.blue : HC.faint, borderRadius: BorderRadius.circular(12)),
                  child: Text('দিন', style: hs(13, w: w7, color: Colors.white)),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: chipBg, borderRadius: BorderRadius.circular(999)),
                child: Text(chipText, style: hs(12, w: w7, color: chipFg, num: true)),
              ),
          ]),
        ),
      ),
    );
  }

  /// Map pin (design DM2): white pill with a status badge + shop name, a stem and a dot.
  Widget _pin(Map<String, dynamic> s, int number, bool next) {
    final st = '${s['status']}';
    final done = st != 'Pending';
    final (badge, color) = switch (st) {
      'Delivered' => ('✓', _green),
      'Due' || 'Partial' => ('!', _amber),
      'Cancelled' => ('×', HC.red),
      _ => (bn(number), HC.blue),
    };
    return AnimatedScale(
      scale: next ? 1.08 : 1, duration: const Duration(milliseconds: 250),
      child: Opacity(opacity: done && st != 'Cancelled' ? .7 : 1, child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
        decoration: BoxDecoration(
          color: next ? HC.blue : Colors.white, borderRadius: BorderRadius.circular(999),
          border: Border.all(color: next ? Colors.white : color.withValues(alpha: .35), width: 1.5),
          boxShadow: [BoxShadow(color: (next ? HC.blue : const Color(0xFF0A1640)).withValues(alpha: next ? .45 : .2), blurRadius: next ? 20 : 14, offset: const Offset(0, 6))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 22, height: 22, alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: next ? Colors.white : color),
            child: Text(badge, style: hs(11, w: w8, color: next ? HC.blue : Colors.white, h: 1)),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Text('${s['retailer_name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12, w: w7, color: next ? Colors.white : HC.ink, h: 1.1)),
          ),
        ]),
      ),
      Container(width: 2, height: 10, color: next ? HC.blue : color),
      Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: next ? HC.blue : color, border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: [BoxShadow(color: (next ? HC.blue : color).withValues(alpha: .4), blurRadius: 8, spreadRadius: 2)])),
    ])));
  }

  Widget _buildMap(List<Map<String, dynamic>> stops) {
    final first = stops.firstWhere((s) => num0(s['lat']) != 0, orElse: () => {});
    LatLng at(Map s) => LatLng(num0(s['lat']), num0(s['lng']));
    // visited shops (delivered / due / partial) in route order: solid green from the starting point
    final visited = [for (final s in stops) if (const {'Delivered', 'Due', 'Partial'}.contains(s['status']) && num0(s['lat']) != 0) at(s)];
    final done = [if (_start != null && visited.isNotEmpty) _start!, ...visited];
    // from the last visited shop (or me, before any) through the shops still to go: flowing dashes
    final from = visited.isNotEmpty ? visited.last : (_lat != null ? LatLng(_lat!, _lng!) : null);
    final next = [if (from != null) from, for (final s in stops) if (s['status'] == 'Pending' && num0(s['lat']) != 0) at(s)];
    final center = first.isNotEmpty ? LatLng(num0(first['lat']), num0(first['lng'])) : (_lat != null ? LatLng(_lat!, _lng!) : const LatLng(23.8645, 90.4005));
    return ColoredBox(
      color: const Color(0xFFE9EDF5),
      child: FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCenter: center, initialZoom: 15, maxZoom: 21,
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          onMapReady: () => _fitAll(stops),
          backgroundColor: const Color(0xFFEEF1F6),
          onPositionChanged: (_, byUser) {
            if (byUser && _follow) setState(() => _follow = false);
          },
        ),
        children: [
          if (kMapTiles) const BaseMapLayer(),
          // soft wash so pins and route stand out (clean, modern look)
          if (kMapTiles) const ColoredBox(color: Color(0x14FFFFFF), child: SizedBox.expand()),
          if (done.length > 1 || next.length > 1) FlowLine(done: done, next: next),
          MarkerLayer(markers: [
            for (var i = 0; i < stops.length; i++)
              if (num0(stops[i]['lat']) != 0)
                Marker(
                  point: LatLng(num0(stops[i]['lat']), num0(stops[i]['lng'])), width: 170, height: 56,
                  alignment: Alignment.topCenter,
                  child: GestureDetector(
                    onTap: () => _open(stops[i]),
                    child: _pin(stops[i], i + 1, identical(stops[i], stops.firstWhere((x) => x['status'] == 'Pending', orElse: () => const {}))),
                  ),
                ),
          ]),
          MeLayer(map: _map, active: widget.active, follow: _follow, initial: _lat == null ? null : LatLng(_lat!, _lng!)),
        ],
      ),
    );
  }
}
