import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';

/// Login — matches the design "লগইন ১ · ফোন নম্বর" and "লগইন ২ · পিন":
/// blue top with an illustration and step dots, white sheet with a number pad.
/// Step 1: phone (11 digits, starts with 01) → the server says whose number it is.
/// Step 2: that person's card + 4-digit PIN. A partner types the web panel password instead (no shared PIN on money).
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const _blue = Color(0xFF1A3FD6);
  static const _blue2 = Color(0xFF1F5FD6);
  static const _ink = Color(0xFF121A2B);
  static const _key = Color(0xFFF4F6FA);
  static const _red = Color(0xFFD92D3A);
  static const _redSoft = Color(0xFFFDECEE);
  static const _green = Color(0xFF17A34A);
  static const _muted = Color(0xFF6B7486);
  static const _bn = '০১২৩৪৫৬৭৮৯';

  String _phone = '';
  String _pin = '';
  int _step = 1;
  bool _busy = false;
  bool _pinBad = false;
  String? _error;
  String _name = '';
  bool _partner = false;
  final _pass = TextEditingController();
  bool _show = false;
  int _taps = 0;

  bool get _phoneBad => _phone.length >= 2 && !_phone.startsWith('01');
  bool get _phoneFull => _phone.length == 11 && !_phoneBad;

  void _tap(String k) {
    setState(() {
      _error = null;
      if (_step == 1) {
        if (k == 'clr') {
          _phone = '';
        } else if (k == 'del') {
          if (_phone.isNotEmpty) _phone = _phone.substring(0, _phone.length - 1);
        } else if (_phone.length < 11) {
          _phone += k;
        }
      } else {
        _pinBad = false;
        if (k == 'clr') {
          _pin = '';
        } else if (k == 'del') {
          if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
        } else if (_pin.length < 4) {
          _pin += k;
        }
      }
    });
    if (_step == 2 && _pin.length == 4) _login();
  }

  Future<void> _next() async {
    if (!_phoneFull || _busy) return;
    setState(() => _busy = true);
    try {
      final r = await ApiClient.send('POST', '/auth/lookup', body: {'phone': _phone});
      if (!mounted) return;
      setState(() {
        _name = '${r['name'] ?? ''}';
        _partner = r['role'] == 'partner';
        _pass.clear();
        _error = null;
        _step = 2;
        _pin = '';
        _pinBad = false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _ready => _partner ? _pass.text.length >= 6 : _pin.length == 4;

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Widget _passBox() => TextField(
        controller: _pass, obscureText: !_show, autofocus: true, enableSuggestions: false, autocorrect: false,
        style: hs(18, w: w6, color: _ink), textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {
          _pinBad = false;
          _error = null;
        }),
        onSubmitted: (_) => _login(),
        decoration: InputDecoration(
          hintText: 'পাসওয়ার্ড', contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: _pinBad ? _red : _blue, width: 2.5)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: _pinBad ? _red : _blue, width: 2.5)),
          suffixIcon: IconButton(tooltip: _show ? 'লুকান' : 'দেখান', icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: _muted), onPressed: () => setState(() => _show = !_show)),
        ),
      );

  Future<void> _login() async {
    if (!_ready || _busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthState>().login(_phone, _partner ? _pass.text : _pin);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _pinBad = true;
          _pin = '';
          _error = e.message;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tap the picture 7 times: set the server address (for testing / a new domain).
  Future<void> _serverDialog() async {
    final c = TextEditingController(text: ApiClient.base);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('সার্ভার ঠিকানা'),
        content: TextField(controller: c, keyboardType: TextInputType.url, decoration: const InputDecoration(hintText: 'https://example.com')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('সংরক্ষণ')),
        ],
      ),
    );
    if (ok == true) {
      await ApiClient.setBase(c.text);
      if (mounted) toast(context, 'সার্ভার: ${ApiClient.base}');
    }
  }

  void _help() => showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('হেল্পলাইন'),
          content: const Text('পিন ভুলে গেলে বা অ্যাকাউন্ট বন্ধ থাকলে আপনার ডিস্ট্রিবিউটর / অফিসের সাথে যোগাযোগ করুন।'),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('ঠিক আছে'))],
        ),
      );

  static const _art1 = '''<svg viewBox="0 0 342 170" xmlns="http://www.w3.org/2000/svg"><circle cx="171" cy="92" r="72" fill="#fff" opacity=".08"/><ellipse cx="171" cy="164" rx="56" ry="6" fill="#163F8F" opacity=".6"/><rect x="128" y="24" width="86" height="138" rx="18" fill="#163F8F"/><rect x="132" y="18" width="78" height="134" rx="16" fill="#0E1730"/><rect x="160" y="23" width="22" height="4" rx="2" fill="#2A3656"/><rect x="138" y="32" width="66" height="112" rx="10" fill="#fff"/><circle cx="171" cy="58" r="12" fill="#EAF1FF"/><path d="M166 54a6 6 0 0 1 10 0M163 64a9 6 0 0 1 16 0" stroke="#1F5FD6" stroke-width="3" fill="none" stroke-linecap="round"/><rect x="144" y="80" width="54" height="16" rx="5" fill="#fff" stroke="#1F5FD6" stroke-width="2"/><g fill="#121A2B"><circle cx="152" cy="88" r="2"/><circle cx="158" cy="88" r="2"/><circle cx="164" cy="88" r="2"/><circle cx="170" cy="88" r="2"/><circle cx="176" cy="88" r="2"/></g><rect x="181" y="83" width="2" height="10" fill="#1F5FD6"/><rect x="146" y="112" width="50" height="20" rx="8" fill="#1F5FD6"/><path d="M214 46h56a10 10 0 0 1 10 10v22a10 10 0 0 1-10 10h-34l-12 10v-10h-10a10 10 0 0 1-10-10V56a10 10 0 0 1 10-10z" fill="#FFC83D"/><circle cx="230" cy="67" r="4" fill="#121A2B"/><circle cx="242" cy="67" r="4" fill="#121A2B"/><circle cx="254" cy="67" r="4" fill="#121A2B"/><circle cx="98" cy="112" r="20" fill="#2EB872"/><path d="M89 112l6 6l12-12" stroke="#fff" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>''';
  static const _art2 = '''<svg viewBox="0 0 342 170" xmlns="http://www.w3.org/2000/svg"><circle cx="171" cy="92" r="72" fill="#fff" opacity=".08"/><ellipse cx="171" cy="164" rx="56" ry="6" fill="#163F8F" opacity=".6"/><rect x="128" y="24" width="86" height="138" rx="18" fill="#163F8F"/><rect x="132" y="18" width="78" height="134" rx="16" fill="#0E1730"/><rect x="160" y="23" width="22" height="4" rx="2" fill="#2A3656"/><rect x="138" y="32" width="66" height="112" rx="10" fill="#fff"/><rect x="153" y="84" width="36" height="30" rx="7" fill="#1F5FD6"/><path d="M161 84v-8a10 10 0 0 1 20 0v8" stroke="#1F5FD6" stroke-width="6" fill="none"/><circle cx="171" cy="98" r="4" fill="#fff"/><rect x="169" y="99" width="4" height="8" rx="2" fill="#fff"/><circle cx="246" cy="62" r="22" fill="#2EB872"/><path d="M236 62l7 7l13-13" stroke="#fff" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>''';

  Widget _dot(bool on) => Container(
        width: on ? 22 : 6, height: 6, margin: const EdgeInsets.only(right: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: on ? 1 : .4), borderRadius: BorderRadius.circular(999)),
      );

  Widget _top() => Padding(
        padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 18, 24, 0),
        child: Column(children: [
          GestureDetector(
            onTap: () {
              if (++_taps >= 7) {
                _taps = 0;
                _serverDialog();
              }
            },
            child: SvgPicture.string(_step == 1 ? _art1 : _art2, height: 140),
          ),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _dot(_step == 1),
            _dot(_step == 2),
            Text('ধাপ $_step/2', style: hs(12, w: w7, color: Colors.white.withValues(alpha: .8))),
          ]),
          const SizedBox(height: 8),
          Text(_step == 1 ? 'স্বাগতম! 👋' : _partner ? 'পাসওয়ার্ড দিন' : 'পিন দিন', style: hs(28, w: w8, color: Colors.white, h: 1.25)),
          Text(_step == 1 ? 'আপনার ফোন নম্বর দিন' : _partner ? 'পার্টনার প্যানেলের পাসওয়ার্ড' : 'আপনার 4 ডিজিটের গোপন পিন', style: hs(14, color: Colors.white.withValues(alpha: .85))),
        ]),
      );

  Widget _pill(String t) => Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
        decoration: BoxDecoration(color: _redSoft, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 22, height: 22, alignment: Alignment.center, decoration: const BoxDecoration(color: _red, shape: BoxShape.circle),
              child: Text('!', style: hs(13, w: w8, color: Colors.white))),
          const SizedBox(width: 8),
          Flexible(child: Text(t, style: hs(13, w: w7, color: _red))),
        ]),
      );

  String _fmt(String x) => x.length > 5 ? '${x.substring(0, 5)}-${x.substring(5)}' : x;

  Widget _phoneBox() {
    final shown = _fmt(_phone);
    final tmpl = _fmt(_phone + '01XXXXXXXXX'.substring(_phone.length));
    final ring = _phoneBad ? _red : _phoneFull ? _green : _blue;
    final halo = _phoneBad ? _redSoft : _phoneFull ? const Color(0xFFE4F6EC) : const Color(0xFFEAF0FF);
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(18),
        border: Border.all(color: ring, width: 2.5),
        boxShadow: [BoxShadow(color: halo, spreadRadius: 5)],
      ),
      child: Row(children: [
        Text('🇧🇩 +880', style: hs(17, w: w7, num: true)),
        Container(width: 1.5, height: 28, margin: const EdgeInsets.symmetric(horizontal: 12), color: const Color(0xFFD5DBE5)),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text.rich(TextSpan(children: [
              TextSpan(text: shown, style: hs(24, w: w7, color: _ink, ls: 1, num: true)),
              TextSpan(text: tmpl.substring(shown.length), style: hs(24, w: w7, color: const Color(0xFFC3C9D4), ls: 1, num: true)),
            ])),
          ),
        ),
        if (_phoneFull)
          Container(width: 28, height: 28, alignment: Alignment.center, decoration: const BoxDecoration(color: _green, shape: BoxShape.circle),
              child: Text('✓', style: hs(15, w: w8, color: Colors.white))),
      ]),
    );
  }

  Widget _who() {
    final ini = _name.isEmpty ? '?' : String.fromCharCodes(_name.runes.take(1));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: _key, borderRadius: BorderRadius.circular(18)),
      child: Row(children: [
        Stack(clipBehavior: Clip.none, children: [
          Container(width: 46, height: 46, alignment: Alignment.center, decoration: BoxDecoration(color: _blue, borderRadius: BorderRadius.circular(16)),
              child: Text(ini, style: hs(18, w: w7, color: Colors.white))),
          Positioned(right: -4, bottom: -4, child: Container(
            width: 18, height: 18, alignment: Alignment.center,
            decoration: BoxDecoration(color: _green, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
            child: Text('✓', style: hs(9, w: w8, color: Colors.white)),
          )),
        ]),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_name, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w7, color: _ink)),
          Text('+880 ${_fmt(_phone.substring(1))}', style: hs(13, w: w6, color: const Color(0xFF4A5568), num: true)),
        ])),
        GestureDetector(
          onTap: () => setState(() {
            _step = 1;
            _pin = '';
            _pinBad = false;
            _error = null;
          }),
          child: Container(
            height: 32, padding: const EdgeInsets.symmetric(horizontal: 10), alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFFEAF1FF), borderRadius: BorderRadius.circular(10)),
            child: Text('বদলান', style: hs(13, w: w7, color: _blue2)),
          ),
        ),
      ]),
    );
  }

  Widget _pinDots() => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) const SizedBox(width: 14),
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 58, height: 62, alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: _pinBad ? _redSoft : i < _pin.length ? _blue : Colors.white,
              border: Border.all(
                color: _pinBad ? _red : i < _pin.length ? _blue : i == _pin.length ? _blue2 : const Color(0xFFE2E7EF),
                width: _pinBad ? 2 : i == _pin.length ? 2.5 : 1.5,
              ),
              boxShadow: i == _pin.length && !_pinBad ? const [BoxShadow(color: Color(0xFFEAF1FF), spreadRadius: 5)] : null,
            ),
            child: _pinBad
                ? Container(width: 10, height: 10, decoration: BoxDecoration(color: _red.withValues(alpha: .5), shape: BoxShape.circle))
                : i < _pin.length
                    ? Container(width: 14, height: 14, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle))
                    : i == _pin.length
                        ? Container(width: 2, height: 24, color: _blue2)
                        : Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFFD5DBE5), shape: BoxShape.circle)),
          ),
        ],
      ]);

  Widget _pad() {
    final h = _step == 1 ? 64.0 : 54.0;
    Widget key(String k) {
      final Widget face = k == 'clr'
          ? Text('মুছুন', style: hs(15, w: w7, color: _red))
          : k == 'del'
              ? Text('⌫', style: hs(_step == 1 ? 26 : 24, color: const Color(0xFF4A5568)))
              : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(k, style: hs(_step == 1 ? 28 : 24, w: w7, color: _ink, h: 1.05, num: true)),
                  Text(_bn[int.parse(k)], style: hs(_step == 1 ? 11 : 10, w: w6, color: _blue2.withValues(alpha: .55), h: 1.1)),
                ]);
      final plain = k == 'clr' || k == 'del';
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Material(
            color: plain ? Colors.transparent : _key,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: _busy ? null : () => _tap(k),
              child: SizedBox(height: h, child: Center(child: face)),
            ),
          ),
        ),
      );
    }

    const rows = [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9'], ['clr', '0', 'del']];
    return Column(children: [
      for (var r = 0; r < rows.length; r++) ...[
        if (r > 0) SizedBox(height: _step == 1 ? 10 : 8),
        Row(children: [for (final k in rows[r]) key(k)]),
      ],
    ]);
  }

  Widget _go() {
    final on = _step == 1 ? _phoneFull : _ready;
    final t = _busy
        ? (_step == 1 ? 'খুঁজছি…' : 'লগইন হচ্ছে…')
        : _step == 1
            ? (on ? 'পরের ধাপ  →' : 'নম্বর দিন (${_phone.length}/11)')
            : (on ? 'লগইন করুন →' : _partner ? 'পাসওয়ার্ড দিন' : 'পিন দিন (${_pin.length}/4)');
    return GestureDetector(
      onTap: on && !_busy ? (_step == 1 ? _next : _login) : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 54, alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? _blue : const Color(0xFFEEF1F6),
          borderRadius: BorderRadius.circular(16),
          boxShadow: on ? const [BoxShadow(color: Color(0xB31A3FD6), blurRadius: 24, offset: Offset(0, 12), spreadRadius: -10)] : null,
        ),
        child: Text(t, style: hs(17, w: w7, color: on ? Colors.white : const Color(0xFF9AA3B2))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: _blue,
        body: LayoutBuilder(
          builder: (context, c) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: c.maxHeight),
              child: IntrinsicHeight(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _top(),
                  const SizedBox(height: 18),
                  Expanded(
                    child: Container(
                      padding: EdgeInsets.fromLTRB(24, 24, 24, 18 + MediaQuery.of(context).padding.bottom),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                        boxShadow: [BoxShadow(color: Color(0x4D000000), blurRadius: 30, offset: Offset(0, -10), spreadRadius: -12)],
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (_step == 1) ...[
                          Text('মোবাইল নম্বর', style: hs(12, w: w7, color: const Color(0xFF9AA3B2), ls: .5)),
                          const SizedBox(height: 8),
                          _phoneBox(),
                          if (_phoneBad || _error != null) ...[
                            const SizedBox(height: 10),
                            Align(alignment: Alignment.centerLeft, child: _pill(_phoneBad ? 'নম্বর 01 দিয়ে শুরু হবে' : _error!)),
                          ],
                        ] else ...[
                          _who(),
                          const SizedBox(height: 14),
                          if (_partner) _passBox() else _pinDots(),
                          if (_pinBad) ...[
                            const SizedBox(height: 10),
                            Center(child: _pill(_error ?? 'ভুল পিন · আবার চেষ্টা করুন')),
                          ],
                        ],
                        const Spacer(),
                        const SizedBox(height: 14),
                        if (_step == 1 || !_partner) ...[_pad(), const SizedBox(height: 14)],
                        _go(),
                        const SizedBox(height: 14),
                        Center(
                          child: GestureDetector(
                            onTap: _help,
                            child: Text.rich(TextSpan(children: [
                              TextSpan(text: _step == 1 ? 'সমস্যা হলে কল করুন ' : _partner ? 'পাসওয়ার্ড ভুলে গেছেন? ' : 'পিন ভুলে গেছেন? ', style: hs(13, color: _muted)),
                              TextSpan(text: 'হেল্পলাইন', style: hs(13, w: w7, color: _blue)),
                            ])),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
