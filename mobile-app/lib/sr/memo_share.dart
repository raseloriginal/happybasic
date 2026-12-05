import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/format.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';

/// One product line of a memo sent to the shop.
class MemoRow {
  const MemoRow({required this.name, required this.qty, required this.pcs, required this.rate, required this.total});
  final String name;
  /// "২ কার্টন ৩ পিস" (or "১২ পিস").
  final String qty;
  final int pcs;
  final double rate; // per piece
  final double total;
}

/// The shop's memo as a chat message (no over / commission).
String memoMessage({required String code, required DateTime at, required String shop, required String phone, required String sr, required List<MemoRow> rows}) {
  const line = '━━━━━━━━━━━━━━';
  const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final h = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final when = '${at.day.toString().padLeft(2, '0')} ${mo[at.month - 1]} ${at.year}, $h:${at.minute.toString().padLeft(2, '0')} ${at.hour < 12 ? 'AM' : 'PM'}';
  final total = rows.fold<double>(0, (a, r) => a + r.total);
  final pcs = rows.fold<int>(0, (a, r) => a + r.pcs);
  return [
    '🧾 *Happy Bangladesh — অর্ডার মেমো*',
    line,
    if (code.isNotEmpty) 'মেমো নং : #${bn(code)}',
    'তারিখ   : ${bn(when)}',
    'দোকান   : *$shop*',
    if (phone.isNotEmpty) 'ফোন     : ${bn(phone)}',
    if (sr.isNotEmpty) 'SR      : $sr',
    line,
    for (var i = 0; i < rows.length; i++)
      '${bn(i + 1)}. ${rows[i].name}\n    ${rows[i].qty}${rows[i].qty.contains('কার্টন') || rows[i].qty.contains('বস্তা') ? ' (${bn(rows[i].pcs)} পিস)' : ''} × ${tk(rows[i].rate)} = *${tk(rows[i].total)}*',
    line,
    'পণ্য: ${bn(rows.length)}টি  ·  মোট পিস: ${bn(pcs)}',
    '*সর্বমোট: ${tk(total)}*',
    line,
    'ধন্যবাদ 🙏',
  ].join('\n');
}

/// "দোকানে মেমো পাঠান": preview bubble, WhatsApp · Telegram · SMS · imo, copy.
Future<void> showMemoShare(BuildContext context, {required String shop, required String phone, required String message}) =>
    showHSheet(context, builder: (_) => _MemoShare(shop: shop, phone: phone, message: message));

class _MemoShare extends StatefulWidget {
  const _MemoShare({required this.shop, required this.phone, required this.message});
  final String shop, phone, message;
  @override
  State<_MemoShare> createState() => _MemoShareState();
}

class _MemoShareState extends State<_MemoShare> {
  bool _copied = false;

  String get _digits => widget.phone.replaceAll(RegExp(r'[^0-9]'), '');
  String get _intl => _digits.startsWith('880') ? _digits : (_digits.startsWith('0') ? '88$_digits' : _digits);
  String get _plain => widget.message.replaceAll('*', '');

  Future<void> _open(Uri uri, {bool copyFirst = false}) async {
    if (copyFirst) await Clipboard.setData(ClipboardData(text: _plain));
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok) {
      await Clipboard.setData(ClipboardData(text: _plain));
      if (mounted) toast(context, 'অ্যাপটি খোলা যায়নি — মেমো কপি হয়েছে, যেকোনো অ্যাপে পেস্ট করুন।');
    } else if (copyFirst && mounted) {
      toast(context, 'মেমো কপি হয়েছে — চ্যাটে পেস্ট করুন।');
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _plain));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = Uri.encodeComponent(widget.message);
    Widget app(String label, Color bg, Color fg, Widget icon, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Column(children: [
              Container(width: 58, height: 58, alignment: Alignment.center, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)), child: IconTheme(data: IconThemeData(color: fg, size: 28), child: icon)),
              const SizedBox(height: 8),
              Text(label, style: hs(13, w: w7)),
            ]),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('দোকানে মেমো পাঠান', style: hs(18, w: w8)),
          Text(widget.phone.isEmpty ? widget.shop : '${widget.shop} · ${bn(widget.phone)}', style: hs(12.5, color: HC.muted)),
        ])),
        GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(width: 38, height: 38, decoration: const BoxDecoration(color: HC.bg, shape: BoxShape.circle), child: const Icon(Icons.close_rounded, size: 18, color: HC.ink)),
        ),
      ]),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFEEF6EF), borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Container(
            constraints: const BoxConstraints(maxHeight: 230),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.only(topLeft: Radius.circular(12), topRight: Radius.circular(12), bottomRight: Radius.circular(12), bottomLeft: Radius.circular(4)),
              boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 2, offset: Offset(0, 1))],
            ),
            child: SingleChildScrollView(child: Text(_plain, style: hs(12.5, w: w5, color: const Color(0xFF1C2433), h: 1.55))),
          ),
          const SizedBox(height: 6),
          Text('দোকানদার এমন দেখবে', style: hs(11, color: HC.muted)),
        ]),
      ),
      const SizedBox(height: 18),
      Row(children: [
        app('WhatsApp', const Color(0xFFE3F7EA), const Color(0xFF1C9E4F), const Icon(Icons.chat_rounded),
            () => _open(Uri.parse(_digits.isEmpty ? 'https://wa.me/?text=$m' : 'https://wa.me/$_intl?text=$m'))),
        app('Telegram', const Color(0xFFE3F1FB), const Color(0xFF2481C4), const Icon(Icons.send_rounded),
            () => _open(Uri.parse('https://t.me/share/url?url=%20&text=$m'))),
        app('SMS', HC.soft, HC.sky, const Icon(Icons.sms_rounded),
            () => _open(Uri(scheme: 'sms', path: _digits.isEmpty ? null : '+$_intl', queryParameters: {'body': _plain}))),
        app('imo', const Color(0xFFE6F4FF), const Color(0xFF1677D9), Text('imo', style: hs(17, w: w8, color: const Color(0xFF1677D9))),
            () => _open(Uri.parse('imo://'), copyFirst: true)),
      ]),
      const SizedBox(height: 18),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
        decoration: BoxDecoration(color: const Color(0xFFF6F8FC), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Expanded(child: Text('পুরো মেমো লেখা হিসেবে কপি করুন', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(12.5, color: HC.muted))),
          const SizedBox(width: 10),
          HBtn(_copied ? '✓ কপি হয়েছে' : 'মেমো কপি', kind: HBtnKind.sky, expand: false, height: 36, radius: 10, fontSize: 13, onTap: _copy),
        ]),
      ),
    ]);
  }
}
