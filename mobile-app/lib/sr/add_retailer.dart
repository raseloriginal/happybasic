import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../core/api.dart';
import '../core/tracker.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/motion.dart';
import '../ui/pwa_kit.dart';
import 'shop_edit.dart' show bdPhone, ShopPinMap;

/// SR2খ "নতুন দোকান": two facts (name, mobile) + the shop's spot. "আমার লোকেশন শনাক্ত করুন" takes GPS,
/// then a map shows the pin (drag the map to fine-tune). Needs internet (the shop gets a real id).
class AddRetailerPage extends StatefulWidget {
  const AddRetailerPage({super.key});
  @override
  State<AddRetailerPage> createState() => _AddRetailerPageState();
}

class _AddRetailerPageState extends State<AddRetailerPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  LatLng? _pin;
  int _st = 0; // 0 = not yet, 1 = searching, 2 = found
  String? _err;
  int _shake = 0;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  bool get _phoneOk => bdPhone(_phone.text) != null;

  Future<void> _locate() async {
    if (_st == 1) return;
    setState(() => _st = 1);
    final p = await Tracker.currentOnce();
    if (!mounted) return;
    if (p == null) {
      setState(() => _st = _pin == null ? 0 : 2);
      toast(context, Tracker.instance.problem ?? 'লোকেশন পাওয়া যায়নি — আবার চেষ্টা করুন।', error: true);
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _pin = LatLng(p.latitude, p.longitude);
      _st = 2;
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final err = name.length < 2 ? 'দোকানের নাম লিখুন' : !_phoneOk ? 'সঠিক 11 ডিজিটের মোবাইল নম্বর দিন' : _pin == null ? 'আগে লোকেশন শনাক্ত করুন' : null;
    if (err != null) {
      HapticFeedback.heavyImpact();
      setState(() {
        _err = err;
        _shake++;
      });
      return;
    }
    setState(() => _err = null);
    final r = await busy(context, () => ApiClient.send('POST', '/sr/retailers', opId: ApiClient.newOpId(), body: {
          'name': name,
          'phone': bdPhone(_phone.text),
          'lat': _pin!.latitude,
          'lng': _pin!.longitude,
        }));
    if (r == null || !mounted) return;
    HapticFeedback.mediumImpact();
    toast(context, 'দোকান যোগ হয়েছে · $name');
    Navigator.pop(context, true);
  }

  Widget _field(TextEditingController c, String hint, String icon, {bool phone = false}) => Container(
        height: 58, padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Container(width: 36, height: 36, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(11)),
              child: Center(child: Svg(icon, size: 20, color: HC.sky, stroke: 2))),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: c, onChanged: (_) => setState(() => _err = null),
              keyboardType: phone ? TextInputType.phone : TextInputType.text,
              inputFormatters: phone ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)] : null,
              textInputAction: phone ? TextInputAction.done : TextInputAction.next,
              style: hs(16.5, w: w6, num: phone),
              decoration: InputDecoration(
                hintText: hint, hintStyle: hs(16, w: w5, color: const Color(0xFF97A0B3)),
                border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, isDense: true, contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (phone && _phoneOk)
            Container(width: 22, height: 22, decoration: const BoxDecoration(color: HC.green, shape: BoxShape.circle),
                child: const Center(child: Svg('<path d="M5 12l5 5 9-10"/>', size: 14, color: Colors.white, stroke: 3.2))),
        ]),
      );

  Widget _label(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 2, 4, 0), child: Text(t, style: hs(13, w: w7, color: HC.muted)));

  /// Dashed "find my location" card; pulses while searching.
  Widget _finder() {
    final busy = _st == 1;
    return GestureDetector(
      onTap: _locate,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: busy ? const Color(0xFFEEF2FF) : Colors.white, borderRadius: BorderRadius.circular(24),
          border: Border.all(color: busy ? HC.sky : const Color(0xFFC3CEEA), width: 2),
        ),
        child: Row(children: [
          SizedBox(
            width: 64, height: 64,
            child: Stack(alignment: Alignment.center, children: [
              if (busy) const _Radar(),
              Container(
                width: 56, height: 56,
                decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.circular(18),
                    boxShadow: const [BoxShadow(color: Color(0xE61A3FD6), blurRadius: 20, offset: Offset(0, 10), spreadRadius: -10)]),
                child: const Center(child: Svg('<circle cx="12" cy="12" r="7"/><circle cx="12" cy="12" r="2.6"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/>', size: 26, color: Colors.white, stroke: 2)),
              ),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(busy ? 'লোকেশন খোঁজা হচ্ছে…' : 'আমার লোকেশন শনাক্ত করুন', style: hs(17, w: w8)),
            Text(busy ? 'একটু অপেক্ষা করুন' : 'দোকানের সামনে দাঁড়িয়ে চাপুন', style: hs(12.5, color: HC.muted)),
          ])),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final bottom = MediaQuery.of(context).padding.bottom;
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: Column(children: [
          Expanded(
            child: Stack(children: [
              Positioned(left: 0, right: 0, top: 0, height: 150 + top,
                  child: const DecoratedBox(decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.vertical(bottom: Radius.circular(32))))),
              ListView(padding: EdgeInsets.fromLTRB(18, top + 12, 18, 20), children: [
                Rise(index: 1, child: Row(children: [
                  const SkyBack(),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('নতুন দোকান', style: hs(20, w: w8, color: Colors.white, h: 1.25)),
                    Text('২টি তথ্য + লোকেশন', style: hs(12.5, color: HC.onSky)),
                  ])),
                ])),
                const SizedBox(height: 22),
                Rise(index: 2, child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24),
                      boxShadow: const [BoxShadow(color: Color(0x4D0A1640), blurRadius: 40, offset: Offset(0, 18), spreadRadius: -16)]),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _label('দোকানের নাম'),
                    const SizedBox(height: 8),
                    _field(_name, 'যেমন: এনামুল স্টোর', '<path d="M4 9l1.5-5h13L20 9M4 9h16v11H4zM10 20v-5h4v5"/>'),
                    const SizedBox(height: 14),
                    _label('মোবাইল নম্বর'),
                    const SizedBox(height: 8),
                    _field(_phone, '01XXXXXXXXX', '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2"/>', phone: true),
                  ]),
                )),
                const SizedBox(height: 14),
                Rise(
                  index: 3,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 400),
                    switchInCurve: Curves.easeOutCubic,
                    transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: c)),
                    child: _st == 2 && _pin != null
                        ? ClipRRect(
                            key: const ValueKey('map'),
                            borderRadius: BorderRadius.circular(24),
                            child: SizedBox(
                              height: 260,
                              child: ShopPinMap(
                                point: _pin!, interactive: true,
                                onMoved: (p) => _pin = p,
                                chip: 'লোকেশন পাওয়া গেছে', chipOk: true,
                                action: 'আবার', onAction: _locate,
                              ),
                            ),
                          )
                        : KeyedSubtree(key: const ValueKey('find'), child: _finder()),
                  ),
                ),
                if (_st == 2) Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Text('দরকার হলে ম্যাপ সরিয়ে পিন দোকানের ওপর রাখুন।', style: hs(12, color: HC.muted)),
                ),
              ]),
            ]),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(18, 12, 18, 14 + bottom),
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [BoxShadow(color: Color(0x4D0A1640), blurRadius: 30, offset: Offset(0, -10), spreadRadius: -18)]),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_err != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('⚠ $_err', textAlign: TextAlign.center, style: hs(13.5, w: w7, color: HC.red2)),
                ),
              TweenAnimationBuilder<double>(
                key: ValueKey(_shake), tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 400),
                builder: (_, t, child) => Transform.translate(offset: Offset(_shake == 0 ? 0 : 6 * (1 - t) * (((t * 8).floor().isEven) ? -1 : 1), 0), child: child),
                child: HBtn('+ দোকান যোগ করুন', kind: HBtnKind.sky, height: 58, radius: 18, fontSize: 17, onTap: _save),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Two rings spreading out from the location button while GPS is searched.
class _Radar extends StatefulWidget {
  const _Radar();
  @override
  State<_Radar> createState() => _RadarState();
}

class _RadarState extends State<_Radar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(alignment: Alignment.center, children: [
          for (final d in [0.0, .5])
            Builder(builder: (_) {
              final v = (_c.value + d) % 1;
              return Transform.scale(
                scale: .4 + 1.5 * v,
                child: Opacity(opacity: (1 - v) * .7, child: Container(width: 64, height: 64, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: HC.sky, width: 2)))),
              );
            }),
        ]),
      );
}
