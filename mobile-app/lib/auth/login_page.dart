import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';

/// Login — matches the "লগইন (সব অ্যাপ)" design: sky header with greeting, white card,
/// 60px fields that turn blue when filled, solid sky button, help link at the bottom.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _show = false;
  String? _error;
  int _taps = 0;

  static const _field = Color(0xFFF8FAFD);
  static const _border = Color(0xFFDCE1EC);
  static const _green = Color(0xFF12805C);
  static const _lock = '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>';
  static const _eye = '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>';
  static const _eyeOff = '<path d="M3 3l18 18M10.6 5.1A10.4 10.4 0 0 1 12 5c6 0 10 7 10 7a17 17 0 0 1-3.2 3.9M6.6 6.6C3.8 8.4 2 12 2 12s4 7 10 7a9.6 9.6 0 0 0 5.4-1.6M9.9 9.9a3 3 0 0 0 4.2 4.2"/>';
  static const _tick = '<path d="M5 12l5 5L20 7"/>';

  @override
  void initState() {
    super.initState();
    _phone.addListener(_redraw);
    _pass.addListener(_redraw);
  }

  void _redraw() => setState(() {});

  @override
  void dispose() {
    _phone.dispose();
    _pass.dispose();
    super.dispose();
  }

  bool get _phoneOk => RegExp(r'^01[3-9]\d{8}$').hasMatch(_phone.text.trim());
  bool get _ready => _phone.text.trim().isNotEmpty && _pass.text.isNotEmpty;

  String get _greet {
    final h = DateTime.now().hour;
    return h < 12 ? 'শুভ সকাল' : h < 17 ? 'শুভ দুপুর' : 'শুভ সন্ধ্যা';
  }

  Future<void> _submit() async {
    if (!_ready) {
      setState(() => _error = 'মোবাইল নম্বর ও পাসওয়ার্ড লিখুন।');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthState>().login(_phone.text.trim(), _pass.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tap the logo 7 times: set the server address (for testing / a new domain).
  Future<void> _serverDialog() async {
    final c = TextEditingController(text: ApiClient.base);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('সার্ভার ঠিকানা'),
        content: TextField(controller: c, keyboardType: TextInputType.url, decoration: const InputDecoration(hintText: 'https://example.com')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('বাতিল')),
          FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(90, 42)), onPressed: () => Navigator.pop(d, true), child: const Text('সংরক্ষণ')),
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
          title: const Text('লগইন হচ্ছে না?'),
          content: const Text('পাসওয়ার্ড ভুলে গেলে বা অ্যাকাউন্ট বন্ধ থাকলে আপনার ডিস্ট্রিবিউটর / অফিসের সাথে যোগাযোগ করুন।'),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('ঠিক আছে'))],
        ),
      );

  /// 60px box: grey while empty, blue border + soft ring once filled.
  Widget _box({required bool active, required EdgeInsets padding, required List<Widget> children}) => AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 60,
        padding: padding,
        decoration: BoxDecoration(
          color: active ? Colors.white : _field,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: active ? HC.blue : _border, width: active ? 2 : 1.5),
          boxShadow: active ? const [BoxShadow(color: HC.soft, spreadRadius: 4)] : null,
        ),
        child: Row(children: children),
      );

  Widget _label(String t) => Text(t, style: hs(13, w: w6, color: HC.muted));

  // Override every border + fill the app theme sets, so only the outer 60px box shows.
  static const _bare = InputDecoration(
    border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
    errorBorder: InputBorder.none, disabledBorder: InputBorder.none, focusedErrorBorder: InputBorder.none,
    filled: false, isCollapsed: true, contentPadding: EdgeInsets.zero,
  );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final passOk = _pass.text.length >= 4;
    final on = _ready && !_busy;
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.outer,
        body: Frame(
          color: HC.outer,
          child: ColoredBox(
            color: HC.bg,
            child: CustomScrollView(slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(22, top + 14, 22, 24 + MediaQuery.of(context).viewInsets.bottom),
                sliver: SliverFillRemaining(
                  hasScrollBody: false,
                  child: SkyBox(
                    height: 330,
                    side: 22,
                    child: AutofillGroup(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        // Brand row (7 taps on the logo = server address).
                        Row(children: [
                          GestureDetector(
                            onTap: () {
                              if (++_taps >= 7) {
                                _taps = 0;
                                _serverDialog();
                              }
                            },
                            child: Container(
                              width: 36, height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .16),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white.withValues(alpha: .3)),
                              ),
                              child: Image.asset('assets/images/logo.png', width: 21, errorBuilder: (_, _, _) => const SizedBox()),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('Happy', style: hs(17, w: w7, color: Colors.white)),
                        ]),
                        const SizedBox(height: 26),
                        Text('$_greet 👋', style: hs(30, w: w7, color: Colors.white, h: 1.2)),
                        const SizedBox(height: 18),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: const [BoxShadow(color: Color(0x1F0A1640), blurRadius: 40, offset: Offset(0, 18))],
                          ),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Text('লগইন করুন', style: hs(17, w: w7)),
                            gap12,
                            _label('মোবাইল নম্বর / আইডি'),
                            gap8,
                            _box(active: _phoneOk, padding: const EdgeInsets.symmetric(horizontal: 14), children: [
                              Expanded(
                                child: TextField(
                                  controller: _phone, keyboardType: TextInputType.phone, textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.telephoneNumber, AutofillHints.username],
                                  style: hs(19, w: w7, ls: 1, num: true),
                                  decoration: _bare.copyWith(hintText: '01XXXXXXXXX', hintStyle: hs(19, w: w7, ls: 1, color: HC.faint)),
                                ),
                              ),
                              if (_phoneOk)
                                Container(
                                  width: 24, height: 24, alignment: Alignment.center,
                                  decoration: const BoxDecoration(color: _green, shape: BoxShape.circle),
                                  child: const Svg(_tick, size: 14, color: Colors.white, stroke: 3),
                                ),
                            ]),
                            const SizedBox(height: 14),
                            _label('পাসওয়ার্ড'),
                            gap8,
                            _box(active: passOk, padding: const EdgeInsets.only(left: 16, right: 8), children: [
                              const Svg(_lock, size: 20, color: HC.muted, stroke: 1.8),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _pass, obscureText: !_show, onSubmitted: (_) => _submit(),
                                  autofillHints: const [AutofillHints.password],
                                  style: hs(18, w: w7, ls: 2),
                                  decoration: _bare.copyWith(hintText: '••••••', hintStyle: hs(18, w: w7, ls: 2, color: HC.faint)),
                                ),
                              ),
                              IconButton(
                                onPressed: () => setState(() => _show = !_show),
                                tooltip: _show ? 'পাসওয়ার্ড লুকান' : 'পাসওয়ার্ড দেখুন',
                                style: IconButton.styleFrom(fixedSize: const Size(44, 44), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                                icon: Svg(_show ? _eyeOff : _eye, size: 20, color: HC.muted, stroke: 1.8),
                              ),
                            ]),
                            if (_error != null)
                              Container(
                                margin: const EdgeInsets.only(top: 14),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(color: HC.redSoft, borderRadius: BorderRadius.circular(12)),
                                child: Text(_error!, style: hs(14, color: HC.red)),
                              ),
                            const SizedBox(height: 14),
                            GestureDetector(
                              onTap: on ? _submit : null,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                height: 56,
                                decoration: BoxDecoration(
                                  color: on ? HC.sky : _border,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: on ? const [BoxShadow(color: Color(0x521A3FD6), blurRadius: 30, offset: Offset(0, 14))] : null,
                                ),
                                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                  Text(_busy ? 'লগইন হচ্ছে…' : 'লগইন', style: hs(16, w: w7, color: on ? Colors.white : const Color(0xFF8891AA))),
                                  const SizedBox(width: 8),
                                  Svg(Ic.chevRight, size: 18, color: on ? Colors.white : const Color(0xFF8891AA), stroke: 1.8),
                                ]),
                              ),
                            ),
                          ]),
                        ),
                        const Spacer(),
                        const SizedBox(height: 20),
                        Center(
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text('লগইন হচ্ছে না? ', style: hs(13, color: HC.muted)),
                            GestureDetector(onTap: _help, child: Text('সাহায্য নিন', style: hs(13, w: w7, color: HC.blue))),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
