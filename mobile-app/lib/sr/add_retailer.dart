import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/api.dart';
import '../core/tracker.dart';
import '../ui/base_map.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/motion.dart';
import '../ui/pwa_kit.dart';
import 'shop_edit.dart' show bdPhone;
import 'sr_motion.dart';

/// "নতুন দোকান": name (required), owner, mobile and address (optional), and the shop's spot on a map —
/// GPS puts the pin where the SR stands, dragging the map (or typing coordinates) moves it by hand.
/// Needs internet (the shop gets a real id from the server).
class AddRetailerPage extends StatefulWidget {
  const AddRetailerPage({super.key});
  @override
  State<AddRetailerPage> createState() => _AddRetailerPageState();
}

class _AddRetailerPageState extends State<AddRetailerPage> {
  final _name = TextEditingController();
  final _owner = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _coords = TextEditingController();
  final _map = MapController();
  LatLng? _pin; // the shop's spot = centre of the map
  LatLng? _gps;
  bool _locating = false, _moving = false, _manual = false, _tried = false, _typing = false;
  Timer? _settle;

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    for (final c in [_name, _owner, _phone, _address, _coords]) {
      c.dispose();
    }
    _settle?.cancel();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final p = await Tracker.currentOnce();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (p != null) {
        _gps = LatLng(p.latitude, p.longitude);
        _pin = _gps;
        _manual = false;
      }
    });
    if (p == null) {
      toast(context, Tracker.instance.problem ?? 'লোকেশন পাওয়া যায়নি — ম্যাপ সরিয়ে পিন দোকানের ওপর রাখুন।', error: true);
    } else {
      _move(_gps!);
    }
  }

  void _move(LatLng p) {
    try {
      _map.move(p, 18);
    } catch (_) {/* map not laid out yet: the first frame starts there anyway */}
  }

  /// The pin lifts while the map moves and drops back once it settles.
  void _onMove(MapCamera cam, bool byUser) {
    _settle?.cancel();
    setState(() {
      _pin = cam.center;
      _moving = true;
      if (byUser) _manual = true;
    });
    _settle = Timer(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _moving = false);
      HapticFeedback.selectionClick();
    });
  }

  void _useCoords() {
    final m = RegExp(r'(-?\d+(?:\.\d+)?)\s*[, ]\s*(-?\d+(?:\.\d+)?)').firstMatch(_coords.text);
    final lat = double.tryParse(m?.group(1) ?? ''), lng = double.tryParse(m?.group(2) ?? '');
    if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) {
      toast(context, 'যেমন লিখুন: 24.37421, 88.60114', error: true);
      return;
    }
    FocusScope.of(context).unfocus();
    final p = LatLng(lat, lng);
    setState(() {
      _pin = p;
      _manual = true;
      _typing = false;
    });
    _move(p);
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    final phoneTyped = _phone.text.trim();
    final phone = phoneTyped.isEmpty ? '' : bdPhone(phoneTyped);
    if (_name.text.trim().isEmpty || phone == null) return;
    if (_pin == null) {
      toast(context, 'দোকানের লোকেশন দিন — ম্যাপ সরিয়ে পিন দোকানের ওপর রাখুন।', error: true);
      return;
    }
    final r = await busy(context, () => ApiClient.send('POST', '/sr/retailers', opId: ApiClient.newOpId(), body: {
          'name': _name.text.trim(),
          'owner_name': _owner.text.trim(),
          'phone': phone,
          'address': _address.text.trim(),
          'lat': _pin!.latitude,
          'lng': _pin!.longitude,
        }));
    if (r == null || !mounted) return;
    HapticFeedback.mediumImpact();
    await showDialog<void>(
      context: context,
      barrierColor: const Color(0x730A1640),
      builder: (ctx) {
        Future.delayed(const Duration(milliseconds: 1500), () {
          if (ctx.mounted) Navigator.of(ctx).pop();
        });
        return Center(
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(30),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 26, 32, 26),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SuccessBadge(),
                const SizedBox(height: 8),
                Text('দোকান যোগ হয়েছে!', style: hs(20, w: w8)),
                const SizedBox(height: 4),
                Text(_name.text.trim(), style: hs(14, color: HC.muted)),
              ]),
            ),
          ),
        );
      },
    );
    if (mounted) Navigator.pop(context, true);
  }

  Widget _field(String label, TextEditingController c, String hint, {String? note, TextInputType? type, String? error, IconData? icon}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(label, style: hs(13, w: w7, color: HC.ink2)),
          if (note != null) ...[const SizedBox(width: 6), HChip(note, bg: HC.bg, fg: HC.muted, size: 11)],
        ]),
        const SizedBox(height: 6),
        TextField(
          controller: c, keyboardType: type, textInputAction: TextInputAction.next, onChanged: (_) => setState(() {}),
          style: hs(15, w: w6, num: type == TextInputType.phone),
          decoration: InputDecoration(
            hintText: hint, hintStyle: hs(14, color: HC.faint),
            prefixIcon: icon == null ? null : Icon(icon, size: 20, color: HC.sky),
            isDense: true, filled: true, fillColor: const Color(0xFFF6F8FC), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: error == null ? BorderSide.none : const BorderSide(color: HC.red2, width: 1.5)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: error == null ? HC.sky : HC.red2, width: 1.5)),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: error == null ? const SizedBox(width: double.infinity) : Padding(padding: const EdgeInsets.only(top: 5), child: Text(error, style: hs(12, w: w6, color: HC.red2))),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final bottom = MediaQuery.of(context).padding.bottom;
    final phoneTyped = _phone.text.trim();
    final phoneErr = phoneTyped.isNotEmpty && bdPhone(phoneTyped) == null && (_tried || phoneTyped.length >= 11)
        ? 'সঠিক বাংলাদেশি মোবাইল নম্বর দিন (01 দিয়ে শুরু, 11 সংখ্যা)'
        : null;
    final blocks = <Widget>[
      // details
      HCard(
        lift: true, radius: 24, padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _field('দোকানের নাম', _name, 'যেমন: এনামুল স্টোর', icon: Icons.storefront_rounded,
              error: _tried && _name.text.trim().isEmpty ? 'দোকানের নাম দিন' : null),
          const SizedBox(height: 12),
          _field('মালিকের নাম', _owner, 'যেমন: এনামুল হক', note: 'ঐচ্ছিক', icon: Icons.person_rounded),
          const SizedBox(height: 12),
          _field('মোবাইল নম্বর', _phone, '01XXXXXXXXX', type: TextInputType.phone, icon: Icons.phone_rounded, error: phoneErr,
              note: 'অর্ডারের আগে লাগবে'),
          const SizedBox(height: 12),
          _field('ঠিকানা / বাজার', _address, 'যেমন: চারঘাট বাজার', note: 'ঐচ্ছিক', icon: Icons.place_rounded),
        ]),
      ),
      // location
      HCard(
        radius: 24, padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 2, 10),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('দোকানের লোকেশন', style: hs(15, w: w8)),
                Text(_pin == null ? 'ম্যাপ সরিয়ে পিন দোকানের ওপর রাখুন' : (_manual ? 'হাতে সেট করা · ম্যাপ সরিয়ে ঠিক করুন' : 'আপনার এখনকার লোকেশন · দরকার হলে ম্যাপ সরান'),
                    style: hs(12, color: _manual ? HC.green : HC.muted)),
              ])),
              HBtn(_locating ? 'খুঁজছি…' : 'আমার লোকেশন', kind: HBtnKind.line, expand: false, height: 38, radius: 12, fontSize: 12.5,
                  icon: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/><circle cx="12" cy="12" r="8"/>',
                  onTap: _locating ? null : _locate),
            ]),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 240,
              child: Stack(children: [
                Positioned.fill(
                  child: Container(
                    color: const Color(0xFFE9EEF6),
                    child: FlutterMap(
                      mapController: _map,
                      options: MapOptions(
                        initialCenter: _pin ?? const LatLng(23.8103, 90.4125), initialZoom: _pin == null ? 7 : 18, maxZoom: 21,
                        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                        onPositionChanged: _onMove,
                      ),
                      children: [
                        if (kMapTiles) const BaseMapLayer(),
                        if (_gps != null)
                          CircleLayer(circles: [CircleMarker(point: _gps!, radius: 7, color: HC.blue, borderColor: Colors.white, borderStrokeWidth: 3)]),
                      ],
                    ),
                  ),
                ),
                // centre pin: lifts while the map moves, drops back with a bounce
                IgnorePointer(
                  child: Center(
                    child: Transform.translate(
                      offset: const Offset(0, -24),
                      child: AnimatedSlide(
                        offset: Offset(0, _moving ? -.22 : 0),
                        duration: Duration(milliseconds: _moving ? 120 : 420),
                        curve: _moving ? Curves.easeOut : Curves.elasticOut,
                        child: const Svg('<path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3" fill="#fff"/>',
                            size: 48, color: Colors.white, stroke: 1.4, fill: HC.red2),
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: _moving ? 10 : 16, height: _moving ? 4 : 6,
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: _moving ? .15 : .3), borderRadius: const BorderRadius.all(Radius.elliptical(8, 3))),
                    ),
                  ),
                ),
                if (_pin != null)
                  Positioned(
                    left: 10, bottom: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .94), borderRadius: BorderRadius.circular(999), boxShadow: HC.liftSm),
                      child: Text('${_pin!.latitude.toStringAsFixed(5)}, ${_pin!.longitude.toStringAsFixed(5)}', style: hs(11.5, w: w7, num: true)),
                    ),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _typing ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            firstChild: Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _typing = true),
                icon: const Icon(Icons.edit_location_alt_rounded, size: 18, color: HC.sky),
                label: Text('অক্ষাংশ, দ্রাঘিমাংশ লিখে দিন', style: hs(13, w: w7, color: HC.sky)),
              ),
            ),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _coords, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), onSubmitted: (_) => _useCoords(),
                    style: hs(14, w: w6, num: true),
                    decoration: InputDecoration(
                      hintText: '24.37421, 88.60114', hintStyle: hs(14, color: HC.faint),
                      isDense: true, filled: true, fillColor: const Color(0xFFF6F8FC), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                HBtn('বসান', kind: HBtnKind.sky, expand: false, height: 46, radius: 14, fontSize: 14, onTap: _useCoords),
              ]),
            ),
          ),
        ]),
      ),
      Text('নতুন দোকান যোগ করতে ইন্টারনেট লাগবে। নম্বর না দিলে পরে অর্ডার নেওয়ার আগে নম্বর দিতে হবে।', style: hs(12, color: HC.muted, h: 1.5)),
    ];

    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: Column(children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Stack(children: [
                  Positioned(left: 0, right: 0, top: 0, height: 150 + top,
                      child: const DecoratedBox(decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.vertical(bottom: Radius.circular(30))))),
                  Padding(
                    padding: EdgeInsets.fromLTRB(18, top + 12, 18, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Rise(index: 1, child: Row(children: [
                        const SkyBack(),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('নতুন দোকান', style: hs(20, w: w8, color: Colors.white, h: 1.2)),
                          Text('দোকানের তথ্য দিন, পিন দোকানের ওপর রাখুন', style: hs(12, color: HC.onSky)),
                        ])),
                        const _StoreIcon(),
                      ])),
                      const SizedBox(height: 26),
                      for (var i = 0; i < blocks.length; i++) Padding(padding: EdgeInsets.only(bottom: 12), child: Rise(index: i + 2, child: blocks[i])),
                    ]),
                  ),
                ]),
              ],
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(18, 10, 18, 12 + bottom),
            decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x140A1640), blurRadius: 16, offset: Offset(0, -4))]),
            child: Row(children: [
              SizedBox(width: 100, child: HBtn('বাতিল', kind: HBtnKind.white, height: 56, radius: 18, onTap: () => Navigator.pop(context))),
              const SizedBox(width: 10),
              Expanded(child: HBtn('দোকান যোগ করুন', kind: HBtnKind.sky, height: 56, radius: 18, fontSize: 16,
                  icon: '<path d="M12 5v14M5 12h14"/>', onTap: _save)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Little white shop that bobs gently in the head.
class _StoreIcon extends StatefulWidget {
  const _StoreIcon();
  @override
  State<_StoreIcon> createState() => _StoreIconState();
}

class _StoreIconState extends State<_StoreIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.translate(offset: Offset(0, -4 * Curves.easeInOut.transform(_c.value)), child: child),
        child: Container(
          width: 46, height: 46, alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0x24FFFFFF), border: Border.all(color: const Color(0x38FFFFFF)), borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.add_business_rounded, size: 24, color: Colors.white),
        ),
      );
}
