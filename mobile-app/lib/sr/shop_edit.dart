import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/tracker.dart';
import '../ui/base_map.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';

/// A Bangladeshi mobile number in any format (01…, +880…, 880…) as 01XXXXXXXXX, or null when it is not one.
String? bdPhone(String? v) {
  var d = (v ?? '').replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('880')) {
    d = '0${d.substring(3)}';
  } else if (d.length == 10 && d.startsWith('1')) {
    d = '0$d';
  }
  return RegExp(r'^01[3-9]\d{8}$').hasMatch(d) ? d : null;
}

/// "এই দোকানের নম্বর ঠিক নেই": asked before a product is added to a shop whose phone is wrong.
/// Returns true when the SR chose to fix it now; "পরে" keeps taking the order.
Future<bool> showPhoneWarning(BuildContext context, Map<String, dynamic> shop) async {
  final phone = '${shop['phone'] ?? ''}'.trim();
  final r = await showHSheet<bool>(context, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 6),
        Center(child: Container(
          width: 64, height: 64, alignment: Alignment.center,
          decoration: const BoxDecoration(color: HC.redSoft2, shape: BoxShape.circle),
          child: const Svg('<path d="M12 4 2.5 20h19z"/><path d="M12 10v4M12 17h.01"/>', size: 30, color: HC.red2, stroke: 2.2),
        )),
        const SizedBox(height: 14),
        Text('এই দোকানের নম্বর ঠিক নেই', textAlign: TextAlign.center, style: hs(19, w: w8)),
        const SizedBox(height: 6),
        Text(phone.isEmpty ? '${shop['name']}-এর কোনো মোবাইল নম্বর দেওয়া নেই।' : '${shop['name']} · ${bn(phone)} — এটি সঠিক বাংলাদেশি মোবাইল নম্বর নয়।',
            textAlign: TextAlign.center, style: hs(14, color: HC.muted)),
        const SizedBox(height: 4),
        Text('এখন ঠিক না করলেও অর্ডার নিতে পারবেন।', textAlign: TextAlign.center, style: hs(14, w: w6, color: HC.ink)),
        const SizedBox(height: 20),
        Row(children: [
          SizedBox(width: 100, child: HBtn('পরে করব', kind: HBtnKind.white, height: 56, radius: 18, onTap: () => Navigator.pop(ctx, false))),
          const SizedBox(width: 10),
          Expanded(child: HBtn('নম্বর ঠিক করুন', kind: HBtnKind.sky, height: 56, radius: 18, icon: _icPen, onTap: () => Navigator.pop(ctx, true))),
        ]),
      ]));
  return r == true;
}

const _icPen = '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13 7l4 4"/>';

/// Opens the shop editor; returns the saved shop (as the server sends it) or null.
Future<Map<String, dynamic>?> showShopEdit(BuildContext context, Map<String, dynamic> shop) =>
    showHSheet<Map<String, dynamic>>(context, builder: (_) => _ShopEdit(shop: shop));

/// Map with the shop pin fixed at the centre: a chip top-left, one action button bottom-right.
/// With [interactive] the SR can drag the map; [onMoved] gets the new centre.
class ShopPinMap extends StatefulWidget {
  const ShopPinMap({super.key, required this.point, this.interactive = false, this.onMoved, required this.chip, this.chipOk = false,
      required this.action, this.onAction, this.busy = false});
  final LatLng point;
  final bool interactive, chipOk, busy;
  final ValueChanged<LatLng>? onMoved;
  final String chip, action;
  final VoidCallback? onAction;
  @override
  State<ShopPinMap> createState() => _ShopPinMapState();
}

class _ShopPinMapState extends State<ShopPinMap> {
  final _map = MapController();
  int _drop = 0;

  @override
  void didUpdateWidget(ShopPinMap old) {
    super.didUpdateWidget(old);
    if (old.point != widget.point) {
      try {
        _map.move(widget.point, 18);
      } catch (_) {}
      _drop++;
    }
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 300),
            opacity: widget.busy ? .55 : 1,
            child: Container(
              color: const Color(0xFFE9EEF6),
              child: FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: widget.point, initialZoom: 18, maxZoom: 21,
                  interactionOptions: InteractionOptions(flags: widget.interactive ? InteractiveFlag.all & ~InteractiveFlag.rotate : InteractiveFlag.none),
                  onPositionChanged: widget.interactive ? (cam, byUser) { if (byUser) widget.onMoved?.call(cam.center); } : null,
                ),
                children: [if (kMapTiles) const BaseMapLayer()],
              ),
            ),
          ),
        ),
        IgnorePointer(
          child: Center(
            child: Transform.translate(
              offset: const Offset(0, -22),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(_drop), tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 600), curve: Curves.elasticOut,
                builder: (_, t, child) => Transform.translate(offset: Offset(0, -40 * (1 - t)), child: Opacity(opacity: widget.busy ? .35 : t.clamp(0, 1).toDouble(), child: child)),
                child: const Svg('<path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3" fill="#fff"/>', size: 46, color: Colors.white, stroke: 1.4, fill: HC.red2),
              ),
            ),
          ),
        ),
        Positioned(
          left: 10, top: 10,
          child: Container(
            height: 32, padding: const EdgeInsets.fromLTRB(6, 0, 11, 0),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), boxShadow: HC.liftSm),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 20, height: 20, decoration: BoxDecoration(color: widget.chipOk ? HC.green : const Color(0xFF8A93A6), shape: BoxShape.circle),
                  child: Center(child: Svg(widget.chipOk ? '<path d="M5 12l5 5 9-10"/>' : '<path d="M12 7v6M12 17h.01"/>', size: 11, color: Colors.white, stroke: 3.4))),
              const SizedBox(width: 6),
              Text(widget.chip, style: hs(12.5, w: w7, color: widget.chipOk ? HC.green : HC.muted)),
            ]),
          ),
        ),
        Positioned(
          right: 10, bottom: 10,
          child: GestureDetector(
            onTap: widget.busy ? null : widget.onAction,
            child: Container(
              height: 40, padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.circular(999),
                  boxShadow: const [BoxShadow(color: Color(0xE61A3FD6), blurRadius: 16, offset: Offset(0, 8), spreadRadius: -8)]),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                widget.busy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                    : const Svg('<circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2.4"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>', size: 16, color: Colors.white, stroke: 2.2),
                const SizedBox(width: 6),
                Text(widget.busy ? 'খুঁজছে…' : widget.action, style: hs(13, w: w7, color: Colors.white)),
              ]),
            ),
          ),
        ),
      ]);
}

/// SR3খ "দোকানের তথ্য আপডেট": the mobile number and the shop's spot. Saving is on only after a change.
class _ShopEdit extends StatefulWidget {
  const _ShopEdit({required this.shop});
  final Map<String, dynamic> shop;
  @override
  State<_ShopEdit> createState() => _ShopEditState();
}

class _ShopEditState extends State<_ShopEdit> {
  late final String _ph0 = bdPhone('${widget.shop['phone']}') ?? '${widget.shop['phone'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
  late final _phone = TextEditingController(text: _ph0);
  late LatLng _pt = LatLng(num0(widget.shop['lat']), num0(widget.shop['lng']));
  int _ls = 0; // 0 = saved spot, 1 = searching, 2 = new spot
  bool get _hasSpot => _pt.latitude != 0 || _pt.longitude != 0;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _ls = 1);
    final p = await Tracker.currentOnce();
    if (!mounted) return;
    if (p == null) {
      setState(() => _ls = 0);
      toast(context, Tracker.instance.problem ?? 'লোকেশন পাওয়া যায়নি।', error: true);
      return;
    }
    setState(() {
      _pt = LatLng(p.latitude, p.longitude);
      _ls = 2;
    });
  }

  Future<void> _save() async {
    final phone = bdPhone(_phone.text);
    if (phone == null || !_hasSpot) return;
    final r = await busy(context, () => ApiClient.form('/sr/retailers/${widget.shop['id']}', {
          'name': '${widget.shop['name'] ?? ''}',
          'owner_name': '${widget.shop['owner_name'] ?? ''}',
          'phone': phone,
          'address': '${widget.shop['address'] ?? ''}',
          'lat': '${_pt.latitude}',
          'lng': '${_pt.longitude}',
        }));
    if (r == null || !mounted) return;
    toast(context, 'দোকানের তথ্য আপডেট হয়েছে');
    Navigator.pop(context, Map<String, dynamic>.from((r['retailer'] ?? {}) as Map));
  }

  @override
  Widget build(BuildContext context) {
    final name = '${widget.shop['name'] ?? ''}';
    final valid = bdPhone(_phone.text) != null;
    final changed = _phone.text != _ph0 || _ls == 2;
    final ok = valid && changed && _ls != 1 && _hasSpot;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Container(
          width: 52, height: 52, alignment: Alignment.center,
          decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.circular(16)),
          child: Text(String.fromCharCodes(name.trim().runes.take(2)), style: hs(20, w: w8, color: Colors.white, h: 1)),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(18, w: w8)),
          Text('নম্বর বা লোকেশন আপডেট করুন', style: hs(12.5, color: const Color(0xFF6B7486))),
        ])),
        GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(width: 40, height: 40, decoration: const BoxDecoration(color: HC.bg, shape: BoxShape.circle),
              child: const Center(child: Svg('<path d="M6 6l12 12M18 6L6 18"/>', size: 16, color: HC.ink, stroke: 2.4))),
        ),
      ]),
      const SizedBox(height: 16),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('মোবাইল নম্বর', style: hs(13, w: w7, color: HC.muted))),
      const SizedBox(height: 8),
      Container(
        height: 58, padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _phone.text.length == 11 && !valid ? HC.red2 : Colors.transparent, width: 2)),
        child: Row(children: [
          const Svg('<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2"/>', size: 20, color: HC.sky, stroke: 2),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _phone, onChanged: (_) => setState(() {}), keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
              style: hs(17, w: w6, num: true),
              decoration: InputDecoration(hintText: '01XXXXXXXXX', hintStyle: hs(16, color: HC.faint), border: InputBorder.none, enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none, filled: false, isDense: true, contentPadding: EdgeInsets.zero),
            ),
          ),
          if (valid)
            Container(width: 22, height: 22, decoration: const BoxDecoration(color: HC.green, shape: BoxShape.circle),
                child: const Center(child: Svg('<path d="M5 12l5 5 9-10"/>', size: 13, color: Colors.white, stroke: 3.2))),
        ]),
      ),
      const SizedBox(height: 14),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('দোকানের লোকেশন', style: hs(13, w: w7, color: HC.muted))),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 170,
          child: _hasSpot
              ? ShopPinMap(
                  point: _pt, busy: _ls == 1, chipOk: _ls == 2,
                  chip: _ls == 2 ? 'নতুন লোকেশন বসানো হয়েছে' : _ls == 1 ? 'লোকেশন খোঁজা হচ্ছে…' : 'আগের লোকেশন',
                  action: 'এখানকার লোকেশন', onAction: _locate,
                )
              : Container(
                  color: const Color(0xFFE9EEF6), alignment: Alignment.center,
                  child: HBtn(_ls == 1 ? 'খুঁজছে…' : 'এখানকার লোকেশন', kind: HBtnKind.sky, expand: false, height: 44, radius: 999, onTap: _ls == 1 ? null : _locate),
                ),
        ),
      ),
      const SizedBox(height: 16),
      AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 58,
        decoration: BoxDecoration(color: ok ? HC.sky : const Color(0xFFE3E8F2), borderRadius: BorderRadius.circular(18)),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: ok ? _save : null,
            child: Center(child: Text('সংরক্ষণ করুন', style: hs(17, w: w8, color: ok ? Colors.white : const Color(0xFF97A0B3)))),
          ),
        ),
      ),
    ]);
  }
}
