import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/printer.dart';
import '../core/realtime.dart';
import '../ui/common.dart' show NetImage, loadCached;
import '../ui/hkit.dart';
import '../ui/motion.dart';
import '../ui/pwa_kit.dart';

/// Partner app kit — tokens and parts of the design row "পার্টনার অ্যাপ (মোবাইল)" (PMToday … PMSettings).
class PC {
  static const blue = Color(0xFF1A3FD6), blue2 = Color(0xFF2E52E3), soft = Color(0xFFEAF0FF), softer = Color(0xFFF5F8FF);
  static const bg = Color(0xFFF6F8FC), tile = Color(0xFFF4F6FB), ink = Color(0xFF0A1640), ink2 = Color(0xFF475273);
  static const mut = Color(0xFF6B7486), faint = Color(0xFF8A93A6), line = Color(0xFFF0F2F6), line2 = Color(0xFFE3E8F2), chev = Color(0xFFC9D0DC);
  static const green = Color(0xFF17783F), greenSoft = Color(0xFFE3F5EA), red = Color(0xFFE5322D), redSoft = Color(0xFFFDECEE);
  static const amber = Color(0xFFB45309), amberSoft = Color(0xFFFFF4E5), off = Color(0xFFD5DBE6), dash = Color(0xFFC9D6FF);
  static const shadow = [BoxShadow(color: Color(0xFFEDF0F6), offset: Offset(0, 1)), BoxShadow(color: Color(0x1A0A1640), blurRadius: 20, offset: Offset(0, 10), spreadRadius: -8)];
  static const people = [Color(0xFF1F5FD6), Color(0xFFF57C00), Color(0xFF0F8A5F), Color(0xFF7A3FD1), Color(0xFFC2325E), Color(0xFF0E7490)];
}

Map<String, dynamic> pm(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> pl(Object? v) => v is List ? v.map(pm).toList() : <Map<String, dynamic>>[];

/// Number style (design class `.n`: Inter).
TextStyle nt(double size, {FontWeight w = w7, Color color = PC.ink, double h = 1.3}) => TextStyle(
      fontFamily: 'Inter', fontFamilyFallback: const ['NotoSansBengali'], fontSize: size, fontWeight: w, color: color, height: h,
      fontVariations: [FontVariation('wght', w.value.toDouble())]);

/// Indian grouping like the design: 124600 → 1,24,600 (paisa only when there is some).
String lk(Object? v) {
  final t = numTrim(num0(v).abs()).replaceAll(',', '');
  final p = t.split('.');
  var s = p[0];
  if (s.length > 3) {
    final b = StringBuffer(), head = s.substring(0, s.length - 3);
    for (var i = 0; i < head.length; i++) {
      if (i > 0 && (head.length - i).isEven) b.write(',');
      b.write(head[i]);
    }
    s = '$b,${s.substring(s.length - 3)}';
  }
  return p.length > 1 ? '$s.${p[1]}' : s;
}

String tkp(Object? v) => '${num0(v) < -.004 ? '−' : ''}৳${lk(v)}';
String tks(Object? v) => '${num0(v) < -.004 ? '−' : '+'}৳${lk(v)}';

/// First letter (Bengali clusters stay whole).
String ini(Object? name, [int n = 1]) => '${name ?? ''}'.trim().isEmpty ? '•' : '$name'.trim().characters.take(n).toString();
Color personColor(Object? id) => PC.people[int0(id) % PC.people.length];

/// "13 ডিসে" without the year.
String dShort(Object? ymd) => dateBn('${ymd ?? ''}'.split(' ').first).replaceFirst(RegExp(r' \d{4}$'), '');

String qtyOf(Map p, Object? pcs) => qtyBn(int0(pcs), int0(p['qty_per_unit']), unitBn('${p['unit_type'] ?? ''}'));

// ---------------------------------------------------------------- writes, toast

final Map<String, String> _retry = {};

/// Idempotent write. After a network failure the same request keeps its op id, so a second tap never applies it twice.
Future<Map<String, dynamic>> pSend(String method, String path, [Object? body]) async {
  final key = '$method $path ${jsonEncode(body)}';
  final op = _retry.remove(key) ?? ApiClient.newOpId();
  try {
    return await ApiClient.send(method, '/partner$path', body: body, opId: op);
  } on ApiException catch (e) {
    if (e.network) _retry[key] = op;
    rethrow;
  }
}

/// The same for a form with an optional photo.
Future<Map<String, dynamic>> pForm(String path, Map<String, String> fields, {String? fileField, List<int>? bytes, String filename = 'photo.jpg'}) async {
  final key = 'FORM $path ${jsonEncode(fields)}';
  final op = _retry.remove(key) ?? ApiClient.newOpId();
  try {
    return await ApiClient.form('/partner$path', fields, fileField: fileField, bytes: bytes, filename: filename, opId: op);
  } on ApiException catch (e) {
    if (e.network) _retry[key] = op;
    rethrow;
  }
}

OverlayEntry? _toast;

/// White pill that drops from the top (design `.toast`).
void pToast(BuildContext context, String text, {bool error = false}) => _toastOn(Overlay.of(context, rootOverlay: true), text, error: error);

void _toastOn(OverlayState ov, String text, {bool error = false}) {
  if (!ov.mounted) return;
  _toast?.remove();
  late final OverlayEntry e;
  e = OverlayEntry(
    builder: (c) => Positioned(
      top: MediaQuery.of(c).padding.top + 8, left: 0, right: 0,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1), duration: const Duration(milliseconds: 420), curve: Curves.easeOutBack,
            builder: (_, t, child) => Opacity(opacity: t.clamp(0, 1), child: Transform.translate(offset: Offset(0, -70 * (1 - t)), child: child)),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: 330, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
                    boxShadow: const [BoxShadow(color: Color(0x520A1640), blurRadius: 34, offset: Offset(0, 14), spreadRadius: -10)]),
                child: Row(children: [
                  Container(width: 30, height: 30, alignment: Alignment.center, decoration: BoxDecoration(color: error ? PC.red : PC.green, shape: BoxShape.circle),
                      child: Text(error ? '!' : '✓', style: hs(15, w: w8, color: Colors.white, h: 1))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(bn(text), style: hs(14, w: w7, color: PC.ink))),
                ]),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  _toast = e;
  ov.insert(e);
  Timer(Duration(milliseconds: error ? 3600 : 2400), () {
    if (identical(_toast, e)) {
      e.remove();
      _toast = null;
    }
  });
}

/// Runs a server call behind a spinner; shows its message (or the error) as a toast. Null = failed.
Future<Map<String, dynamic>?> pAct(BuildContext context, Future<Map<String, dynamic>> Function() call, {String? ok, bool quiet = false}) async {
  final ov = Overlay.of(context, rootOverlay: true);
  final wait = OverlayEntry(builder: (_) => const Stack(children: [
        ModalBarrier(dismissible: false, color: Color(0x330A1640)),
        Center(child: CircularProgressIndicator(color: PC.blue)),
      ]));
  ov.insert(wait);
  try {
    final r = await call();
    final m = ok ?? r['message']?.toString();
    if (!quiet && m != null) _toastOn(ov, m);
    return r;
  } on ApiException catch (e) {
    _toastOn(ov, e.message, error: true);
    return null;
  } catch (_) {
    _toastOn(ov, 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।', error: true);
    return null;
  } finally {
    wait.remove();
  }
}

/// Bluetooth print with the result as a toast.
Future<void> pPrint(BuildContext context, List<ReceiptLine> lines) async {
  await pAct(context, () async {
    final err = await PrinterService.print(lines);
    if (err != null) throw ApiException(err);
    return {'message': 'প্রিন্টে পাঠানো হয়েছে'};
  });
}

Future<T?> pSheet<T>(BuildContext context, Widget Function(BuildContext c, StateSetter set) builder) => showHSheet<T>(context,
    builder: (_) => StatefulBuilder(builder: (c, set) => builder(c, (f) {
          if (c.mounted) set(f);
        })));

Future<T?> pPush<T>(BuildContext context, Widget page) => Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

// ---------------------------------------------------------------- page

/// Loads a page's data (cached copy when offline) and keeps it fresh on live events.
mixin PLoad<T extends StatefulWidget> on State<T> {
  Map<String, dynamic>? data;
  String? err;
  bool stale = false;
  int _seq = 0;
  StreamSubscription? _live;

  String get cacheKey;
  Future<Map<String, dynamic>> fetch();

  @override
  void initState() {
    super.initState();
    reload();
    _live = Realtime.instance.events.listen((e) {
      if (e != 'location') reload();
    });
  }

  @override
  void dispose() {
    _live?.cancel();
    super.dispose();
  }

  /// [clear] shows the spinner again (another date / filter was picked).
  Future<void> reload({bool clear = false}) async {
    final n = ++_seq;
    if (clear && mounted) setState(() => data = null);
    try {
      final r = await loadCached('pm_$cacheKey', fetch);
      if (!mounted || n != _seq) return;
      setState(() {
        data = r.data;
        stale = r.stale;
        err = null;
      });
    } catch (e) {
      if (!mounted || n != _seq) return;
      setState(() => err = e is ApiException ? e.message : 'লোড করা যায়নি।');
    }
  }

  /// Server write + toast + reload.
  Future<bool> act(Future<Map<String, dynamic>> Function() call, {String? ok}) async {
    final r = await pAct(context, call, ok: ok);
    await reload();
    return r != null;
  }
}

/// Page frame: fixed blue head with a lighter circle, the list scrolls over it, optional sticky button or floating nav.
class PPage extends StatelessWidget {
  const PPage({super.key, required this.title, this.sub, this.trailing, required this.children, this.foot, this.nav, this.back = true, this.onRefresh, this.loading = false, this.error, this.stale = false});
  final String title;
  final String? sub;
  final Widget? trailing;
  final List<Widget> Function() children;
  final Widget? foot;
  /// Floating nav: 0 none lit, 1 মেমো, 2 বাকি. Null = no nav.
  final int? nav;
  final bool back;
  final Future<void> Function()? onRefresh;
  final bool loading, stale;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.of(context).padding;
    final body = loading
        ? <Widget>[
            const SizedBox(height: 120),
            if (error == null)
              const Center(child: CircularProgressIndicator(color: PC.blue))
            else ...[
              Text(error!, textAlign: TextAlign.center, style: hs(14.5, color: PC.mut)),
              Center(child: TextButton(onPressed: onRefresh, child: const Text('আবার চেষ্টা'))),
            ],
          ]
        : children();
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
      padding: EdgeInsets.fromLTRB(18, pad.top + 12, 18, 130 + pad.bottom),
      children: [
        Row(children: [
          if (back) ...[
            Semantics(
              button: true, label: 'ফিরে যান',
              child: GestureDetector(
                onTap: () => Navigator.of(context).maybePop(),
                child: Container(width: 44, height: 44, alignment: Alignment.center, decoration: const BoxDecoration(color: Color(0x29FFFFFF), shape: BoxShape.circle),
                    child: const Svg('<path d="M15 5l-7 7 7 7"/>', size: 20, color: Colors.white, stroke: 2.2)),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(21, w: w8, color: Colors.white, h: 1.25)),
            if (sub != null) Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(13, color: PC.dash, h: 1.3)),
          ])),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
        if (stale) const Padding(padding: EdgeInsets.only(top: 12), child: PNote('অফলাইন · সংরক্ষিত তথ্য দেখানো হচ্ছে')),
        for (var i = 0; i < body.length; i++) Padding(padding: const EdgeInsets.only(top: 12), child: i < 6 ? Rise(index: i, dy: 10, child: body[i]) : body[i]),
      ],
    );
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: PC.bg,
        resizeToAvoidBottomInset: true,
        body: Frame(
          color: PC.bg,
          child: Stack(children: [
            Positioned(left: 0, right: 0, top: 0, height: 124 + pad.top, child: const PHead()),
            Positioned.fill(child: onRefresh == null ? list : RefreshIndicator(color: PC.blue, edgeOffset: pad.top + 60, onRefresh: onRefresh!, child: list)),
            if (foot != null && !loading)
              Positioned(left: 0, right: 0, bottom: 0, child: Container(
                padding: EdgeInsets.fromLTRB(18, 14, 18, 18 + pad.bottom),
                decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00F6F8FC), PC.bg], stops: [0, .3])),
                child: foot,
              )),
            if (nav != null) Positioned(left: 16, right: 16, bottom: 14 + pad.bottom, child: PNav(nav!)),
          ]),
        ),
      ),
    );
  }
}

/// Blue head shape.
class PHead extends StatelessWidget {
  const PHead({super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
        child: Stack(children: [
          const Positioned.fill(child: ColoredBox(color: PC.blue)),
          Positioned(right: -60, top: -70, child: Container(width: 200, height: 200, decoration: const BoxDecoration(color: PC.blue2, shape: BoxShape.circle))),
        ]),
      );
}

/// Where the floating nav goes; set by partner_home.dart (keeps the pages free of import cycles).
void Function(BuildContext context, int tab) partnerNavGo = (_, _) {};

class PNav extends StatelessWidget {
  const PNav(this.on, {super.key});
  final int on;
  static const _items = [
    ('আজ', '<path d="M4 11l8-6 8 6v8a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1z"/>'),
    ('মেমো', '<path d="M6 3h9l4 4v14H6z"/><path d="M9 11h7M9 15h7"/>'),
    ('বাকি', '<rect x="2" y="6" width="20" height="12" rx="2"/><circle cx="12" cy="12" r="2.5"/>'),
    ('আরও', '<rect x="4" y="4" width="6" height="6" rx="1.5"/><rect x="14" y="4" width="6" height="6" rx="1.5"/><rect x="4" y="14" width="6" height="6" rx="1.5"/><rect x="14" y="14" width="6" height="6" rx="1.5"/>'),
  ];
  @override
  Widget build(BuildContext context) => Container(
        height: 66, padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), border: Border.all(color: const Color(0xFFEEF1F6)),
            boxShadow: const [BoxShadow(color: Color(0x380A1640), blurRadius: 34, offset: Offset(0, 16), spreadRadius: -14)]),
        child: Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              flex: i == on && i > 0 ? 8 : 5,
              child: Semantics(
                button: true, label: _items[i].$1, selected: i == on && i > 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    if (i != on || i == 0) partnerNavGo(context, i);
                  },
                  child: Press(
                    child: Container(
                      height: 50, margin: const EdgeInsets.symmetric(horizontal: 3), alignment: Alignment.center,
                      decoration: i == on && i > 0 ? BoxDecoration(color: PC.soft, borderRadius: BorderRadius.circular(17), border: Border.all(color: const Color(0xFFD3DEFF), width: 1.5)) : null,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Svg(_items[i].$2, size: 22, color: i == on && i > 0 ? PC.blue : const Color(0xFF9AA3B5)),
                        if (i == on && i > 0) ...[const SizedBox(width: 8), Text(_items[i].$1, style: hs(14, w: w8, color: PC.blue, h: 1.2))],
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}

// ---------------------------------------------------------------- parts

class PCard extends StatelessWidget {
  const PCard({super.key, required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14), this.color = Colors.white, this.onTap, this.ring, this.flat = false});
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final VoidCallback? onTap;
  final Color? ring;
  final bool flat;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: double.infinity, padding: padding,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(22), border: ring == null ? null : Border.all(color: ring!, width: 1.8), boxShadow: flat ? null : PC.shadow),
          child: child,
        ),
      );
}

/// White card of rows with hairlines between them.
class PRows extends StatelessWidget {
  const PRows(this.children, {super.key, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 2)});
  final List<Widget> children;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => PCard(
        padding: padding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i++)
            DecoratedBox(decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: PC.line))), child: children[i]),
        ]),
      );
}

/// Usual list row: leading · title + sub · end · chevron.
class PRow extends StatelessWidget {
  const PRow({super.key, this.lead, required this.title, this.sub, this.subColor, this.end, this.chevron = false, this.onTap, this.opacity = 1, this.vpad = 12});
  final Widget? lead;
  final String title;
  final String? sub;
  final Color? subColor;
  final Widget? end;
  final bool chevron;
  final VoidCallback? onTap;
  final double opacity, vpad;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          opacity: opacity,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: vpad),
            child: Row(children: [
              if (lead != null) ...[lead!, const SizedBox(width: 12)],
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(14.5, w: w7, color: PC.ink)),
                if (sub != null && sub!.isNotEmpty) Text(bn(sub), maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(12, color: subColor ?? PC.mut, h: 1.4)),
              ])),
              if (end != null) ...[const SizedBox(width: 8), end!],
              if (chevron) Padding(padding: const EdgeInsets.only(left: 8), child: Text('›', style: hs(20, color: PC.chev, h: 1))),
            ]),
          ),
        ),
      );
}

class PLabel extends StatelessWidget {
  const PLabel(this.text, {super.key, this.end});
  final String text;
  final Widget? end;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
        child: Row(children: [Expanded(child: Text(bn(text), style: hs(13, w: w7, color: PC.faint))), ?end]),
      );
}

class PTag extends StatelessWidget {
  const PTag(this.text, {super.key, this.bg = PC.soft, this.fg = PC.blue, this.size = 11.5});
  const PTag.ok(this.text, {super.key, this.size = 11.5}) : bg = PC.greenSoft, fg = PC.green;
  const PTag.warn(this.text, {super.key, this.size = 11.5}) : bg = PC.amberSoft, fg = PC.amber;
  const PTag.bad(this.text, {super.key, this.size = 11.5}) : bg = PC.redSoft, fg = PC.red;
  final String text;
  final Color bg, fg;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Text(bn(text), maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(size, w: w7, color: fg, h: 1.3)),
      );
}

/// Soft coloured note.
class PNote extends StatelessWidget {
  const PNote(this.text, {super.key, this.bg = PC.amberSoft, this.fg = PC.amber, this.center = false});
  const PNote.ok(this.text, {super.key, this.center = true}) : bg = PC.greenSoft, fg = PC.green;
  const PNote.bad(this.text, {super.key, this.center = true}) : bg = PC.redSoft, fg = PC.red;
  const PNote.plain(this.text, {super.key, this.center = false}) : bg = PC.tile, fg = PC.ink2;
  final String text;
  final Color bg, fg;
  final bool center;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Text(bn(text), textAlign: center ? TextAlign.center : TextAlign.start, style: hs(13, w: w6, color: fg, h: 1.5)),
      );
}

class PHint extends StatelessWidget {
  const PHint(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text(text, style: hs(12, color: PC.faint, h: 1.5)));
}

class PEmpty extends StatelessWidget {
  const PEmpty(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.all(30), child: Text(text, textAlign: TextAlign.center, style: hs(14, color: PC.mut)));
}

/// Big action button (58px). Null [onTap] = grey.
class PBig extends StatelessWidget {
  const PBig(this.text, {super.key, this.onTap, this.color = PC.blue, this.fg = Colors.white, this.height = 58, this.size = 17, this.border});
  const PBig.soft(this.text, {super.key, this.onTap, this.height = 56, this.size = 15}) : color = PC.tile, fg = PC.ink, border = null;
  const PBig.line(this.text, {super.key, this.onTap, this.height = 54, this.size = 15, this.fg = PC.ink}) : color = Colors.white, border = PC.line2;
  final String text;
  final VoidCallback? onTap;
  final Color color, fg;
  final Color? border;
  final double height, size;
  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    final solid = on && fg == Colors.white;
    return Semantics(
      button: true, enabled: on,
      child: Press(
        enabled: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on ? () {
            HapticFeedback.lightImpact();
            onTap!();
          } : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: height, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: on ? color : PC.line2, borderRadius: BorderRadius.circular(18), border: on && border != null ? Border.all(color: border!, width: 1.5) : null,
              boxShadow: solid ? [BoxShadow(color: color.withValues(alpha: .5), blurRadius: 20, offset: const Offset(0, 10), spreadRadius: -8)] : null,
            ),
            child: FittedBox(fit: BoxFit.scaleDown, child: Text(bn(text), maxLines: 1, style: hs(size, w: w8, color: on ? fg : PC.faint, h: 1.2))),
          ),
        ),
      ),
    );
  }
}

/// Dashed "+ add" button.
class PDashed extends StatelessWidget {
  const PDashed(this.text, {super.key, this.onTap, this.height = 50});
  final String text;
  final VoidCallback? onTap;
  final double height;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          foregroundPainter: _DashBorder(),
          child: Container(height: height, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(14, w: w7, color: PC.blue))),
        ),
      );
}

class _DashBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = PC.dash
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), const Radius.circular(16)));
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 8) {
        canvas.drawPath(m.extractPath(d, d + 4.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// Horizontal filter pills.
class PPills<T> extends StatelessWidget {
  const PPills({super.key, required this.items, required this.value, required this.onTap, this.on = PC.blue, this.idle = Colors.white, this.end, this.small = false});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onTap;
  final Color on, idle;
  final Widget? end;
  final bool small;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal, clipBehavior: Clip.none,
        child: Row(children: [
          for (final (v, label) in items)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap(v);
                },
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: small ? 12 : 16, vertical: small ? 6 : 8),
                  decoration: BoxDecoration(color: v == value ? on : idle, borderRadius: BorderRadius.circular(999)),
                  child: Text(label, style: hs(small ? 12.5 : 13.5, w: w7, color: v == value ? Colors.white : PC.ink2, h: 1.3)),
                ),
              ),
            ),
          ?end,
        ]),
      );
}

/// Choice buttons with a blue ring; [cols] per row, 0 = wrap by width.
class PPick<T> extends StatelessWidget {
  const PPick({super.key, required this.items, required this.value, required this.onTap, this.cols = 0});
  final List<(T, String)> items;
  final T? value;
  final ValueChanged<T> onTap;
  final int cols;
  @override
  Widget build(BuildContext context) {
    Widget cell((T, String) it) => GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap(it.$1);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 42), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            alignment: cols > 0 ? Alignment.center : null,
            decoration: BoxDecoration(color: it.$1 == value ? PC.soft : Colors.white, borderRadius: BorderRadius.circular(13), border: Border.all(color: it.$1 == value ? PC.blue : PC.line2, width: 1.5)),
            child: Text(it.$2, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(13, w: w7, color: it.$1 == value ? PC.blue : PC.ink2)),
          ),
        );
    if (cols == 0) return Wrap(spacing: 8, runSpacing: 8, children: [for (final it in items) cell(it)]);
    return Column(children: [
      for (var r = 0; r < items.length; r += cols)
        Padding(
          padding: EdgeInsets.only(top: r == 0 ? 0 : 8),
          child: Row(children: [
            for (var i = r; i < r + cols; i++) ...[
              if (i > r) const SizedBox(width: 8),
              Expanded(child: i < items.length ? cell(items[i]) : const SizedBox()),
            ],
          ]),
        ),
    ]);
  }
}

/// Two / three way switch on a soft (sheet) or white (page) track.
class PSeg extends StatelessWidget {
  const PSeg({super.key, required this.items, required this.index, required this.onTap, this.solid = false});
  final List<String> items;
  final int index;
  final ValueChanged<int> onTap;
  /// White track with a blue active part.
  final bool solid;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: solid ? Colors.white : PC.tile, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap(i);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180), height: 38, alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i != index ? Colors.transparent : solid ? PC.blue : Colors.white, borderRadius: BorderRadius.circular(11),
                    boxShadow: i == index && !solid ? const [BoxShadow(color: Color(0x1A0A1640), blurRadius: 8, offset: Offset(0, 3))] : null,
                  ),
                  child: Text(items[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(13.5, w: w7, color: i != index ? PC.mut : solid ? Colors.white : PC.blue)),
                ),
              ),
            ),
        ]),
      );
}

/// Product picture, or its letters on a tint.
class PImg extends StatelessWidget {
  const PImg(this.p, {super.key, this.size = 40});
  final Map p;
  final double size;
  @override
  Widget build(BuildContext context) {
    final hex = '${p['tint'] ?? '#eff6ff'}'.replaceFirst('#', '');
    final letters = Center(child: Text(ini(p['name']), style: hs(size * .4, w: w8, color: PC.ink2, h: 1)));
    return Container(
      width: size, height: size, clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Color(0xFF000000 | (int.tryParse(hex, radix: 16) ?? 0xEFF6FF)), borderRadius: BorderRadius.circular(size * .3)),
      child: NetImage(ApiClient.asset(p['image']), fallback: letters),
    );
  }
}

class PEmoji extends StatelessWidget {
  const PEmoji(this.e, {super.key, this.bg = PC.soft, this.size = 40});
  final String e;
  final Color bg;
  final double size;
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * .3)), child: Text(e, style: TextStyle(fontSize: size * .46, height: 1.1)));
}

class PAvatar extends StatelessWidget {
  const PAvatar(this.text, {super.key, this.size = 42, this.bg = PC.ink, this.fg = Colors.white, this.square = false, this.image});
  final String text;
  final double size;
  final Color bg, fg;
  final bool square;
  final String? image;
  @override
  Widget build(BuildContext context) {
    final t = Center(child: Text(text, maxLines: 1, style: hs(size * .36, w: w8, color: fg, h: 1.1)));
    return Container(width: size, height: size, clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(square ? size * .32 : size / 2)), child: image == null ? t : NetImage(image, fallback: t));
  }
}

class PSwitch extends StatelessWidget {
  const PSwitch(this.on, {super.key, required this.onTap, this.label});
  final bool on;
  final VoidCallback onTap;
  final String? label;
  @override
  Widget build(BuildContext context) => Semantics(
        toggled: on, label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250), width: 44, height: 26, padding: const EdgeInsets.all(3), alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(color: on ? PC.green : PC.off, borderRadius: BorderRadius.circular(999)),
            child: Container(width: 20, height: 20, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))])),
          ),
        ),
      );
}

/// "− 12 বস্তা +" stepper. Tap the number to type it.
class PStep extends StatelessWidget {
  const PStep({super.key, required this.value, required this.onChange, this.unit, this.step = 1, this.max, this.money = false, this.color = PC.ink, this.bg = PC.tile, this.width});
  final num value;
  final ValueChanged<num> onChange;
  final String? unit;
  final num step;
  final num? max;
  final bool money;
  final Color color, bg;
  final double? width;
  @override
  Widget build(BuildContext context) {
    num clamp(num v) => v < 0 ? 0 : (max != null && v > max! ? max! : v);
    Widget b(String t, num d) => Semantics(
          button: true, label: d > 0 ? 'বাড়ান' : 'কমান',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              onChange(clamp(value + d));
            },
            child: Container(width: 32, height: 32, alignment: Alignment.center,
                decoration: BoxDecoration(color: d > 0 ? PC.blue : Colors.white, borderRadius: BorderRadius.circular(9)), child: Text(t, style: nt(17, color: d > 0 ? Colors.white : PC.blue, h: 1.1))),
          ),
        );
    return Container(
      width: width, padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: width == null ? MainAxisSize.min : MainAxisSize.max, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        b('−', -step),
        Flexible(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () async {
              final v = await askNumber(context, unit == null ? 'কত?' : 'কত $unit?', value, decimal: money);
              if (v != null) onChange(clamp(money ? v : v.round()));
            },
            child: Container(
              constraints: const BoxConstraints(minWidth: 30), padding: const EdgeInsets.symmetric(horizontal: 5),
              child: FittedBox(fit: BoxFit.scaleDown, child: Text.rich(TextSpan(children: [
                TextSpan(text: money ? tkp(value) : lk(value), style: nt(money ? 14 : 16, color: color, w: w8)),
                if (unit != null) TextSpan(text: ' $unit', style: hs(11, color: PC.mut)),
              ]))),
            ),
          ),
        ),
        b('+', step),
      ]),
    );
  }
}

/// Boxes + loose pieces of one quantity (in pieces).
class PBoxPcs extends StatelessWidget {
  const PBoxPcs({super.key, required this.p, required this.pcs, required this.onChange, this.max, this.bg = PC.tile});
  final Map p;
  final int pcs;
  final ValueChanged<int> onChange;
  final int? max;
  final Color bg;
  @override
  Widget build(BuildContext context) {
    final q = int0(p['qty_per_unit']) < 1 ? 1 : int0(p['qty_per_unit']);
    void up(num v) => onChange((max != null && v > max! ? max! : v < 0 ? 0 : v).round());
    return Row(children: [
      if (q > 1) ...[
        Expanded(child: PStep(bg: bg, width: double.infinity, value: pcs ~/ q, unit: unitBn('${p['unit_type'] ?? ''}'), onChange: (v) => up(v * q + pcs % q))),
        const SizedBox(width: 8),
      ],
      // the loose counter rolls over into boxes: 23 + 1 = one more box
      Expanded(child: _Loose(bg: bg, q: q, pcs: pcs, up: up)),
    ]);
  }
}

class _Loose extends StatelessWidget {
  const _Loose({required this.bg, required this.q, required this.pcs, required this.up});
  final Color bg;
  final int q, pcs;
  final ValueChanged<num> up;
  @override
  Widget build(BuildContext context) {
    final loose = q > 1 ? pcs % q : pcs;
    Widget b(String t, int d) => Semantics(
          button: true, label: d > 0 ? 'পিস বাড়ান' : 'পিস কমান',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              up(pcs + d);
            },
            child: Container(width: 32, height: 32, alignment: Alignment.center,
                decoration: BoxDecoration(color: d > 0 ? PC.blue : Colors.white, borderRadius: BorderRadius.circular(9)), child: Text(t, style: nt(17, color: d > 0 ? Colors.white : PC.blue, h: 1.1))),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        b('−', -1),
        Flexible(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () async {
              final v = await askNumber(context, 'কত পিস?', loose);
              if (v != null) up(pcs - loose + v.round());
            },
            child: FittedBox(fit: BoxFit.scaleDown, child: Text.rich(TextSpan(children: [TextSpan(text: lk(loose), style: nt(16, w: w8)), TextSpan(text: ' পিস', style: hs(11, color: PC.mut))]))),
          ),
        ),
        b('+', 1),
      ]),
    );
  }
}

final _numOnly = [FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯.]'))];

/// Typed number (Bangla digits work too).
double typed(String s) => num0(bn(s));

String plain(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

Future<num?> askNumber(BuildContext context, String title, num value, {bool decimal = false, String yes = 'ঠিক আছে'}) {
  final c = TextEditingController(text: value == 0 ? '' : plain(value));
  return pSheet<num>(context, (s, _) => _col([
        Text(title, style: hs(18, w: w8)),
        PMoneyBox(controller: c, label: '', sign: decimal, autofocus: true),
        PBig(yes, onTap: () => Navigator.pop(s, typed(c.text))),
      ]));
}

Widget _col(List<Widget> c) => PCol(c);

/// Sheet column with the design's 12px gaps.
class PCol extends StatelessWidget {
  const PCol(this.children, {super.key, this.gap = 12});
  final List<Widget> children;
  final double gap;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < children.length; i++) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : gap), child: children[i]),
      ]);
}

/// Grey box with the big amount field.
class PMoneyBox extends StatelessWidget {
  const PMoneyBox({super.key, required this.controller, required this.label, this.onChanged, this.sign = true, this.autofocus = false});
  final TextEditingController controller;
  final String label;
  final ValueChanged<String>? onChanged;
  final bool sign, autofocus;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: PC.tile, borderRadius: BorderRadius.circular(20)),
        child: Column(children: [
          if (label.isNotEmpty) Text(label, style: hs(12.5, color: PC.mut)),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (sign) Text('৳', style: hs(26, w: w7, color: const Color(0xFF97A0B3))),
            SizedBox(
              width: 190,
              child: TextField(
                controller: controller, onChanged: onChanged, autofocus: autofocus, textAlign: TextAlign.center, style: nt(36, w: w8, h: 1.2),
                keyboardType: const TextInputType.numberWithOptions(decimal: true), inputFormatters: _numOnly,
                decoration: InputDecoration(hintText: '0', hintStyle: nt(36, w: w8, color: PC.chev, h: 1.2), filled: false, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, contentPadding: EdgeInsets.zero, isDense: true),
              ),
            ),
          ]),
        ]),
      );
}

class PInput extends StatelessWidget {
  const PInput(this.controller, this.hint, {super.key, this.number = false, this.phone = false, this.onChanged, this.height = 48, this.secret = false});
  final TextEditingController controller;
  final String hint;
  final bool number, phone, secret;
  final ValueChanged<String>? onChanged;
  final double height;
  @override
  Widget build(BuildContext context) => TextField(
        controller: controller, onChanged: onChanged, obscureText: secret, style: hs(14.5, color: PC.ink),
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : phone ? TextInputType.phone : null, inputFormatters: number ? _numOnly : null,
        decoration: InputDecoration(
          labelText: hint, labelStyle: hs(13.5, color: PC.faint), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: (height - 22) / 2),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: PC.line2, width: 1.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: PC.blue, width: 1.5)),
        ),
      );
}

/// "‹ 📅 আজ · 13 ডিসে ›"
class PDateBar extends StatelessWidget {
  const PDateBar({super.key, required this.date, required this.onChange});
  final String date;
  final ValueChanged<String> onChange;
  @override
  Widget build(BuildContext context) {
    final today = todayYmd(), can = date.compareTo(today) < 0;
    Widget b(String t, String label, bool on, int d) => Semantics(
          button: true, label: label,
          child: GestureDetector(
            onTap: on ? () => onChange(addDays(date, d)) : null,
            child: Opacity(opacity: on ? 1 : .3, child: Container(width: 40, height: 40, alignment: Alignment.center,
                decoration: BoxDecoration(color: PC.tile, borderRadius: BorderRadius.circular(12)), child: Text(t, style: hs(20, h: 1)))),
          ),
        );
    return PCard(
      padding: const EdgeInsets.all(8),
      child: Row(children: [
        b('‹', 'আগের দিন', true, -1),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () async {
              final d = await pickDate(context, date);
              if (d != null) onChange(d);
            },
            child: Text('📅 ${dayName(date)}', textAlign: TextAlign.center, style: hs(15, w: w7)),
          ),
        ),
        b('›', 'পরের দিন', can, 1),
      ]),
    );
  }
}

Future<String?> pickDate(BuildContext context, String? date, {String? last}) async {
  final end = DateTime.parse(last ?? todayYmd());
  var at = DateTime.tryParse(date ?? '') ?? DateTime.now();
  if (at.isAfter(end)) at = end;
  final d = await showDatePicker(context: context, initialDate: at, firstDate: DateTime(2024), lastDate: end);
  return d == null ? null : ymd(d);
}

/// "আজ · 13 ডিসে", "গতকাল · 12 ডিসে", "11 ডিসে".
String dayName(String d) {
  final t = todayYmd();
  if (d == t) return 'আজ · ${dShort(d)}';
  if (d == addDays(t, -1)) return 'গতকাল · ${dShort(d)}';
  if (d == addDays(t, 1)) return 'কাল · ${dShort(d)}';
  return dShort(d);
}

/// label ........ value
class PKv extends StatelessWidget {
  const PKv(this.k, this.v, {super.key, this.color = PC.ink, this.size = 14, this.bold = false, this.vpad = 4, this.dashed = false});
  final String k, v;
  final Color color;
  final double size, vpad;
  final bool bold, dashed;
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(vertical: vpad),
        decoration: dashed ? const BoxDecoration(border: Border(bottom: BorderSide(color: PC.line2))) : null,
        child: Row(children: [
          Expanded(child: Text(bn(k), style: hs(bold ? 15 : size, w: bold ? w7 : w5, color: bold ? PC.ink : PC.mut))),
          const SizedBox(width: 10),
          Text(v, style: nt(size, color: color, w: bold ? w8 : w7)),
        ]),
      );
}

/// Head of a sheet: avatar · title + sub · ✕
class PSheetHead extends StatelessWidget {
  const PSheetHead({super.key, this.lead, required this.title, this.sub});
  final Widget? lead;
  final String title;
  final String? sub;
  @override
  Widget build(BuildContext context) => Row(children: [
        if (lead != null) ...[lead!, const SizedBox(width: 12)],
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(18, w: w8)),
          if (sub != null) Text(bn(sub), maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(12.5, color: PC.mut)),
        ])),
        const SizedBox(width: 8),
        Semantics(
          button: true, label: 'বন্ধ',
          child: GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(width: 36, height: 36, alignment: Alignment.center, decoration: const BoxDecoration(color: PC.tile, shape: BoxShape.circle), child: Text('✕', style: hs(15, h: 1))),
          ),
        ),
      ]);
}

/// White small pill button on the blue head ("＋ নতুন").
class PHeadBtn extends StatelessWidget {
  const PHeadBtn(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Press(
        child: GestureDetector(
          onTap: onTap,
          child: Container(height: 40, padding: const EdgeInsets.symmetric(horizontal: 14), alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)), child: Text(text, style: hs(13.5, w: w8, color: PC.blue))),
        ),
      );
}

/// Box with a small label and a number (memo, dues).
class PStat extends StatelessWidget {
  const PStat(this.label, this.value, {super.key, this.bg = PC.tile, this.fg = PC.ink, this.size = 16});
  final String label, value;
  final Color bg, fg;
  final double size;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(11.5, color: fg == PC.ink ? PC.ink2 : fg)),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: nt(size, color: fg, w: w8))),
          ]),
        ),
      );
}

/// Tick box of pick lists.
class PTick extends StatelessWidget {
  const PTick(this.on, {super.key, this.round = false});
  final bool on, round;
  @override
  Widget build(BuildContext context) => Container(
        width: 24, height: 24, alignment: Alignment.center,
        decoration: BoxDecoration(color: on ? PC.blue : Colors.white, borderRadius: BorderRadius.circular(round ? 12 : 7), border: on ? null : Border.all(color: const Color(0xFFC9D2E3), width: 2)),
        child: on ? Text('✓', style: hs(13, w: w8, color: Colors.white, h: 1)) : null,
      );
}

/// Selectable row card inside sheets.
class POption extends StatelessWidget {
  const POption({super.key, required this.on, required this.onTap, required this.child, this.opacity = 1});
  final bool on;
  final VoidCallback? onTap;
  final Widget child;
  final double opacity;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap == null ? null : () {
          HapticFeedback.selectionClick();
          onTap!();
        },
        child: Opacity(
          opacity: opacity,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: on ? PC.softer : Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: on ? PC.blue : const Color(0xFFEEF1F6), width: 2)),
            child: child,
          ),
        ),
      );
}
