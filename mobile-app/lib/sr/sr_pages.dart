import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../core/session.dart';
import '../ui/account.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/motion.dart';
import '../ui/printer_page.dart';
import '../ui/pwa_kit.dart';
import 'sr_motion.dart';
import 'sr_notifications.dart';
import 'sr_report.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

const icLogout = '<path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/>';

Future<void> signOut(BuildContext context) async {
  final q = OfflineQueue.instance.ops.length;
  if (await confirm(context, 'সাইন আউট করবেন?', body: q > 0 ? 'এখনো ${bn(q)}টি কাজ সিঙ্ক হয়নি। সাইন আউট করলে সেগুলো মুছে যাবে।' : null, danger: true, yes: 'সাইন আউট')) {
    if (context.mounted) await context.read<AuthState>().logout();
  }
}

/// "আজকের অর্ডার কাটা শেষ" (or open the day again). Returns true when the server (or the queue) took it.
Future<bool> completeDay(BuildContext context, {required bool reopen}) async {
  final ok = await confirm(context, reopen ? 'আজকের দিন আবার খুলবেন?' : 'আজকের অর্ডার কাটা শেষ করবেন?',
      body: reopen ? 'খুললে অর্ডার যোগ বা পরিবর্তন করতে পারবেন।' : 'শেষ করলে পার্টনারকে জানানো হবে, অর্ডারগুলো ডেলিভারি ট্রিপের জন্য প্রস্তুত হবে।',
      yes: reopen ? 'খুলুন' : 'শেষ করুন');
  if (!ok || !context.mounted) return false;
  final r = await busy(context, () => OfflineQueue.write('POST', reopen ? '/sr/orders/reopen' : '/sr/orders/complete',
      body: {'at': DateTime.now().millisecondsSinceEpoch ~/ 1000}, label: reopen ? 'দিন আবার খোলা' : 'আজকের অর্ডার সম্পন্ন', queueable: !reopen));
  if (r == null || !context.mounted) return false;
  toast(context, r.queued ? 'ইন্টারনেট এলে পার্টনারকে জানানো হবে।' : (r.data['message'] ?? 'হয়েছে।').toString());
  return true;
}

/// "X কার্টন Y পিস" / "Y পিস".
String qtyText(int pcs, int qpu, String unit) {
  if (qpu <= 1 || pcs < qpu) return '${bn(pcs)} পিস';
  final u = pcs ~/ qpu, e = pcs % qpu;
  return '${bn(u)} $unit${e > 0 ? ' ${bn(e)} পিস' : ''}';
}

/// SR1 · আজ (design SR1গ): avatar + name + bell on the light page, blue sales card with the Happy mark and a
/// target line, then "আজকের হিসাব" — memos, over, commission.
class SrDashboardPage extends StatelessWidget {
  const SrDashboardPage({super.key, required this.onProfile});
  final VoidCallback onProfile;

  static const icBell = '<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20a2 2 0 0 0 4 0"/>';
  static const _icMemo = '<path d="M6 3h9l4 4v14H6z"/><path d="M9 12h7M9 16h7"/>';
  static const _icUp = '<path d="M12 19V5M6 11l6-6 6 6"/>';
  static const _icDown = '<path d="M12 5v14M6 13l6 6 6-6"/>';

  @override
  Widget build(BuildContext context) {
    final photo = ApiClient.asset(context.watch<AuthState>().profile['photo']);
    return AsyncBody(
      sky: true,
      bottom: 110,
      load: () => loadCached('sr_dashboard', () => ApiClient.get('/sr/dashboard')),
      builder: (context, d, reload) {
        final profile = _m(d['profile']);
        final today = _m(d['today']);
        final value = num0(today['value']);
        final target = num0(profile['daily_target']);
        final pct = target > 0 ? (value / target * 100).round().clamp(0, 100) : 0;
        final name = '${profile['name'] ?? ''}';
        final blocks = <Widget>[
          // head
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Semantics(
                button: true, label: 'আমি',
                child: GestureDetector(
                  onTap: onProfile,
                  child: LetterAvatar(name, size: 48, bg: HC.sky, fg: Colors.white, fontSize: 19, image: photo == null ? null : NetImage(photo)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(20, w: w8, h: 1.2))),
              Semantics(
                button: true, label: 'নোটিফিকেশন',
                child: GestureDetector(
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SrNotificationsPage()));
                    reload();
                  },
                  child: Container(
                    width: 48, height: 48,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Stack(alignment: Alignment.center, children: [
                      const Svg(icBell, size: 22, color: HC.ink, stroke: 1.9),
                      if (int0(d['unread']) > 0)
                        Positioned(top: 11, right: 12, child: Container(width: 10, height: 10,
                            decoration: BoxDecoration(color: HC.red2, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)))),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
          // sales hero
          Container(
            height: 170,
            decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.circular(26),
                boxShadow: const [BoxShadow(color: Color(0xCC1A3FD6), blurRadius: 32, offset: Offset(0, 18), spreadRadius: -18)]),
            clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              const Positioned(right: -40, bottom: -56, child: IgnorePointer(child: HappyMark())),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF5BE38F), shape: BoxShape.circle)),
                    const SizedBox(width: 8),
                    Text('আজকের বিক্রি', style: hs(14, color: Colors.white.withValues(alpha: .9))),
                  ]),
                  const SizedBox(height: 14),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                      child: Text(tk(value), style: hs(44, w: w8, color: Colors.white, h: 1, ls: -1.3, num: true))),
                  const Spacer(),
                  if (target > 0)
                    Row(children: [
                      Expanded(child: GrowBar(value: pct / 100)),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                        child: Text('${bn(pct)}%', style: hs(13, w: w8, color: HC.sky, num: true)),
                      ),
                    ]),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text('আজকের হিসাব', style: hs(13, w: w7, color: const Color(0xFF8A93A6))),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24),
                boxShadow: const [BoxShadow(color: Color(0x59121A2B), blurRadius: 28, offset: Offset(0, 10), spreadRadius: -20)]),
            child: Column(children: [
              _HRow(icon: _icMemo, bg: HC.soft, fg: HC.sky, label: 'আজকের মেমো', value: bn(int0(today['orders']))),
              _HRow(icon: _icUp, bg: HC.greenSoft, fg: HC.green, label: 'ওভার', value: '+${tk(today['over_oc'])}', valueColor: HC.green, top: true),
              _HRow(icon: _icDown, bg: HC.redSoft2, fg: HC.red2, label: 'কমিশন', value: '−${tk(num0(today['comm_oc']).abs())}', valueColor: HC.red2, top: true),
            ]),
          ),
        ];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < blocks.length; i++) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 12), child: Rise(index: i + 1, child: blocks[i])),
        ]);
      },
    );
  }
}

class _HRow extends StatelessWidget {
  const _HRow({required this.icon, required this.bg, required this.fg, required this.label, required this.value, this.valueColor = HC.ink, this.top = false});
  final String icon, label, value;
  final Color bg, fg, valueColor;
  final bool top;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(border: top ? const Border(top: BorderSide(color: Color(0xFFF0F2F6))) : null),
        child: Row(children: [
          Container(width: 48, height: 48, alignment: Alignment.center, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
              child: Svg(icon, size: 22, color: fg, stroke: 2)),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: hs(16, w: w6))),
          Text(value, style: hs(22, w: w8, color: valueColor, num: true)),
        ]),
      );
}

/// SR5 · সামারি: total + memo count, over / commission / net, and what was ordered per product.
class SrDaySummary extends StatelessWidget {
  const SrDaySummary(this.day, {super.key});
  final Map<String, dynamic> day;
  @override
  Widget build(BuildContext context) {
    final s = _m(day['stats']);
    final products = ((day['products'] as List?)?.map(_m) ?? const <Map<String, dynamic>>[]).where((p) => int0(p['ordered_pcs']) > 0).toList();
    final net = num0(s['oc']);
    final over = num0(s['over_oc']), comm = num0(s['comm_oc']).abs();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Rise(index: 3, child: HCard(
        lift: true, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('মোট অর্ডার', style: hs(12, color: HC.muted)),
              FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(tk(s['value']), style: hs(30, w: w8, h: 1.15, num: true))),
            ])),
            HChip('${bn(int0(s['orders']))}টি মেমো', bg: HC.soft, fg: HC.sky, size: 12.5),
          ]),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFEEF1F6)))),
            child: HStrip(style: StripStyle.plain, [
              HStat('ওভার', '+${tk(over)}', color: HC.green),
              HStat('কমিশন', '−${tk(comm)}', color: HC.red2),
              HStat('নিট', sMoney(net), color: HC.sky),
            ]),
          ),
        ]),
      )),
      gap12,
      Rise(index: 4, child: HCard(
        radius: 22, padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Expanded(child: Text('পণ্য', style: hs(11, color: HC.muted))),
              Text('অর্ডার', style: hs(11, color: HC.muted)),
            ]),
          ),
          if (products.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('এই তারিখে কোনো অর্ডার নেই।', textAlign: TextAlign.center, style: hs(12, color: HC.muted)))
          else
            for (var i = 0; i < products.length; i++) _prodRow(products[i], i == 0),
        ]),
      )),
    ]);
  }

  Widget _prodRow(Map<String, dynamic> p, bool first) {
    final q = int0(p['ordered_pcs']);
    final k = int0(p['qty_per_unit']).clamp(1, 100000);
    final unit = unitBn('${p['unit_type']}');
    final tint = int.tryParse('FF${'${p['tint'] ?? ''}'.replaceFirst('#', '')}', radix: 16);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(border: first ? null : const Border(top: BorderSide(color: HC.line))),
      child: Row(children: [
        Container(
          width: 34, height: 34, padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: tint == null ? HC.soft : Color(tint), borderRadius: BorderRadius.circular(10)),
          clipBehavior: Clip.antiAlias,
          child: NetImage(ApiClient.asset(p['image']), fit: BoxFit.contain,
              fallback: Center(child: Text('${p['name']}'.characters.first, style: hs(14, w: w8, color: HC.ink2)))),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(13, w: w6))),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(qtyText(q, k, unit), style: hs(13, w: w7, num: true, h: 1.25)),
          Text(k > 1 && q >= k ? 'মোট ${bn(q)} পিস' : (k > 1 ? '1 $unit = ${bn(k)} পিস' : ''), style: hs(10.5, color: const Color(0xFF8A93A6), num: true, h: 1.25)),
        ]),
      ]),
    );
  }
}

/// SR7 · আমি: photo (tap to change), name + ID, this month's target, day report, "অর্ডার কাটা শেষ", settings.
class SrProfilePage extends StatefulWidget {
  const SrProfilePage({super.key});
  @override
  State<SrProfilePage> createState() => _SrProfilePageState();
}

class _SrProfilePageState extends State<SrProfilePage> {
  static const _months = ['জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', 'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'];
  static const _icReport = '<path d="M6 3h9l4 4v14H6z"/><path d="M9 12h7M9 16h7"/>';
  bool? _done; // shown state right after a tap, until the next load

  Future<void> _pickPhoto(VoidCallback reload) async {
    final auth = context.read<AuthState>();
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
    if (x == null || !mounted) return;
    final r = await busy(context, () => ApiClient.upload('/sr/profile/photo', 'photo', File(x.path)));
    if (r != null && mounted) {
      toast(context, (r['message'] ?? 'ছবি সংরক্ষিত হয়েছে।').toString());
      await auth.refreshProfile();
      reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<AuthState>();
    return AsyncBody(
      sky: true,
      load: () => loadCached('sr_profile_last', () => ApiClient.get('/sr/profile')),
      builder: (context, d, reload) {
        final p = _m(d['profile']);
        final photo = ApiClient.asset(p['photo']);
        final month = _m(d['month']);
        final monthValue = num0(month['value']);
        final monthTarget = num0(p['monthly_target']);
        final monthPct = monthTarget > 0 ? (monthValue / monthTarget * 100).round().clamp(0, 100) : 0;
        final now = DateTime.tryParse('${d['today'] ?? ''}') ?? DateTime.now();
        final daysLeft = DateTime(now.year, now.month + 1, 0).day - now.day;
        final name = '${p['name'] ?? ''}';
        final done = _done ?? d['day_completed'] == true;
        final blocks = <Widget>[
          Column(children: [
            Semantics(
              button: true, label: 'ছবি পরিবর্তন করুন',
              child: GestureDetector(
                onTap: () => _pickPhoto(reload),
                child: LetterAvatar(name, size: 72, ring: true, fg: HC.blue, fontSize: 28, image: photo == null ? null : NetImage(photo)),
              ),
            ),
            const SizedBox(height: 10),
            Text(name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(20, w: w7, color: Colors.white)),
            Text('SR · ${p['company']} · ${p['partner']} · ID ${p['code'] ?? ''}', textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(12, color: HC.onSky)),
            const SizedBox(height: 8),
          ]),
          HCard(
            lift: true, padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text('${_months[now.month - 1]}ের লক্ষ্য', style: hs(14, w: w7))),
                if (monthTarget > 0) HChip('${bn(monthPct)}%', bg: HC.soft, fg: HC.blue, size: 12),
              ]),
              gap12,
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                    child: Text(tk(monthValue), style: hs(26, w: w8, num: true, h: 1.1)))),
                if (monthTarget > 0) Text('/ ${tk(monthTarget)}', style: hs(13, color: HC.muted, num: true)),
              ]),
              gap12,
              GrowBar(value: monthPct / 100, track: HC.chip, fill: HC.sky),
              gap12,
              Text(monthTarget <= 0
                  ? 'মাসিক লক্ষ্য নির্ধারিত নেই'
                  : (monthValue >= monthTarget ? 'লক্ষ্য অর্জিত ✓' : 'আর ${tk(monthTarget - monthValue)} বাকি · ${bn(daysLeft)} দিন আছে'),
                  style: hs(12, color: HC.muted, num: true)),
            ]),
          ),
          HBtn('দিনের রিপোর্ট তৈরি করুন', kind: HBtnKind.sky, icon: _icReport,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SrDayReportPage()))),
          _EndDayBtn(done: done, onTap: () async {
            if (await completeDay(context, reopen: done)) {
              setState(() => _done = !done);
              reload();
            }
          }),
          HCard(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(children: [
              _Link('পাসওয়ার্ড পরিবর্তন', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordPage()))),
              _Link('ব্লুটুথ প্রিন্টার', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrinterPage())), top: true),
              _Link('সিঙ্ক অবস্থা', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PendingPage())), top: true),
              Container(
                constraints: const BoxConstraints(minHeight: 46),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.line))),
                child: Row(children: [
                  Expanded(child: Text('অ্যাপ সংস্করণ', style: hs(13, color: HC.muted))),
                  Text('${ApiClient.versionName} (${ApiClient.buildNumber})', style: hs(13, color: HC.muted, num: true)),
                ]),
              ),
              InkWell(
                onTap: () => signOut(context),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 50), alignment: Alignment.centerLeft,
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: HC.line))),
                  child: Text('লগআউট', style: hs(15, w: w7, color: HC.red)),
                ),
              ),
            ]),
          ),
        ];
        return SkyBox(
          height: 250,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < blocks.length; i++) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 12), child: Rise(index: i + 1, child: blocks[i])),
          ]),
        );
      },
    );
  }
}

/// Red outlined "⏹ আজকের অর্ডার কাটা শেষ করুন"; once done it turns green (tap to open the day again).
class _EndDayBtn extends StatelessWidget {
  const _EndDayBtn({required this.done, required this.onTap});
  final bool done;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: Press(
          child: Material(
            color: done ? HC.greenSoft : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: done ? BorderSide.none : const BorderSide(color: HC.red2, width: 1.5)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Container(
                height: 54, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(done ? '✓ আজকের অর্ডার কাটা শেষ · পার্টনারকে জানানো হয়েছে' : '⏹ আজকের অর্ডার কাটা শেষ করুন',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(done ? 14 : 15, w: w7, color: done ? HC.green : HC.red2)),
              ),
            ),
          ),
        ),
      );
}

class _Link extends StatelessWidget {
  const _Link(this.label, this.onTap, {this.top = false});
  final String label;
  final VoidCallback onTap;
  final bool top;
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 50),
          decoration: BoxDecoration(border: top ? const Border(top: BorderSide(color: HC.line)) : null),
          child: Row(children: [
            Expanded(child: Text(label, style: hs(15, w: w7))),
            Text('›', style: hs(20, color: HC.muted)),
          ]),
        ),
      );
}
