import 'dart:io';
import 'dart:math' as math;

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
import '../ui/printer_page.dart';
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

/// Ring with "৫৯% লক্ষ্য" in the middle (SR1).
class _Ring extends StatelessWidget {
  const _Ring(this.pct);
  final int pct;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'দৈনিক লক্ষ্যের ${bn(pct)}% হয়েছে',
        child: SizedBox(
          width: 84, height: 84,
          child: CustomPaint(
            painter: _RingPainter(pct / 100),
            child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${bn(pct)}%', style: hs(18, w: w7, color: Colors.white, h: 1.1)),
              Text('লক্ষ্য', style: hs(10, color: HC.onSky, h: 1.1)),
            ])),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v);
  final double v;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const r = 36.0;
    final base = Paint()..color = const Color(0x33FFFFFF)..style = PaintingStyle.stroke..strokeWidth = 8;
    final fg = Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 8..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, base);
    if (v > 0) canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * v.clamp(0, 1), false, fg);
  }

  @override
  bool shouldRepaint(covariant _RingPainter o) => o.v != v;
}

/// SR1 · আজ (design): who + bell, today's sale + target ring, মেমো · দোকান · ওভার · কমিশন, "নতুন অর্ডার".
class SrDashboardPage extends StatelessWidget {
  const SrDashboardPage({super.key, required this.onNewOrder, required this.onHistory});
  final VoidCallback onNewOrder, onHistory;

  static const icBell = '<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20a2 2 0 0 0 4 0"/>';
  static const icNew = '<circle cx="12" cy="12" r="9"/><path d="M12 8v8M8 12h8"/>';

  @override
  Widget build(BuildContext context) {
    final photo = ApiClient.asset(context.watch<AuthState>().profile['photo']);
    return AsyncBody(
      sky: true,
      load: () => loadCached('sr_dashboard', () => ApiClient.get('/sr/dashboard')),
      builder: (context, d, reload) {
        final profile = _m(d['profile']);
        final today = _m(d['today']);
        final todayValue = num0(today['value']);
        final target = num0(profile['daily_target']);
        final pct = target > 0 ? (todayValue / target * 100).round().clamp(0, 100) : 0;
        final name = '${profile['name'] ?? ''}';
        final date = '${d['date'] ?? todayYmd()}';
        return SkyBox(
          height: 290,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SkyHead(
              leading: LetterAvatar(name, size: 44, bg: HC.lilac, fg: HC.ink, fontSize: 17, image: photo == null ? null : NetImage(photo)),
              kicker: 'SR · ${profile['company']} · ${profile['partner'] ?? ''}',
              title: name,
              trailing: GlassBtn(
                icon: icBell, label: 'নোটিফিকেশন', dot: int0(d['unread']) > 0,
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SrNotificationsPage()));
                  reload();
                },
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('আজকের বিক্রি · ${dateBn(date)}', style: hs(12, color: HC.onSky)),
                  const SizedBox(height: 2),
                  FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                      child: Text(tk(todayValue), style: hs(36, w: w8, color: Colors.white, ls: -.5, h: 1.15, num: true))),
                ])),
                const SizedBox(width: 16),
                _Ring(pct),
              ]),
            ),
            gap12,
            HCard(
              lift: true, padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              child: HStrip(style: StripStyle.plain, valueSize: 20, [
                HStat('মেমো', bn(int0(today['orders'])), labelOnTop: false),
                HStat('দোকান', bn(int0(today['retailers'])), color: HC.ink2, labelOnTop: false),
                HStat('ওভার', '+${tk(today['over_oc'])}', color: HC.blue, labelOnTop: false),
                HStat('কমিশন', '−${tk(num0(today['comm_oc']).abs())}', color: HC.red, labelOnTop: false),
              ]),
            ),
            gap12,
            HBtn('নতুন অর্ডার', icon: icNew, onTap: onNewOrder, height: 52, radius: 18, fontSize: 17),
          ]),
        );
      },
    );
  }
}

/// SR5 · সামারি tab: net (my due), memo · total, over / commission / net, product table.
class SrDaySummary extends StatelessWidget {
  const SrDaySummary(this.day, {super.key});
  final Map<String, dynamic> day;
  @override
  Widget build(BuildContext context) {
    final s = _m(day['stats']);
    final products = (day['products'] as List?)?.map(_m).toList() ?? [];
    final net = num0(s['oc']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      HCard(
        lift: true, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('নিট · আমার পাওনা', style: hs(12, color: HC.muted)),
              Text(sMoney(net), style: hs(30, w: w8, color: net < 0 ? HC.red : HC.blue, h: 1.1, num: true)),
            ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${bn(int0(s['orders']))}টি মেমো · মোট অর্ডার', style: hs(12, color: HC.muted)),
              Text(tk(s['value']), style: hs(17, w: w7, num: true)),
            ]),
          ]),
          gap12,
          HStrip(style: StripStyle.soft, [
            HStat('ওভার', '+${tk(s['over_oc'])}', color: HC.blue),
            HStat('কমিশন', '−${tk(num0(s['comm_oc']).abs())}', color: HC.red),
            HStat('নিট', sMoney(net)),
          ]),
        ]),
      ),
      gap12,
      HCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _ProdRow(['পণ্য', 'অর্ডার', 'গেছে', 'নিয়েছে'], head: true),
          if (products.isEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('এই তারিখে কোনো পণ্যের হিসাব নেই।', textAlign: TextAlign.center, style: hs(12, color: HC.muted)))
          else
            for (var i = 0; i < products.length; i++)
              _ProdRow([
                '${products[i]['name']}',
                bn(int0(products[i]['ordered_pcs'])),
                int0(products[i]['dispatched_pcs']) > 0 ? bn(int0(products[i]['dispatched_pcs'])) : '—',
                int0(products[i]['delivered_pcs']) > 0 ? bn(int0(products[i]['delivered_pcs'])) : '—',
              ], first: i == 0, soft: i.isOdd),
          if (products.isNotEmpty && products.every((x) => int0(x['dispatched_pcs']) == 0))
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('ডেলিভারি কাল · গেছে/নিয়েছে তখন আসবে', style: hs(11, color: HC.muted))),
        ]),
      ),
    ]);
  }
}

/// SR7 · আমি (design): photo, name + ID, this month's target, links, version, logout.
class SrProfilePage extends StatefulWidget {
  const SrProfilePage({super.key});
  @override
  State<SrProfilePage> createState() => _SrProfilePageState();
}

class _SrProfilePageState extends State<SrProfilePage> {
  static const _months = ['জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', 'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'];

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
        return SkyBox(
          height: 250,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Semantics(
                button: true, label: 'ছবি পরিবর্তন করুন',
                child: GestureDetector(
                  onTap: () => _pickPhoto(reload),
                  child: Stack(clipBehavior: Clip.none, children: [
                    LetterAvatar(name, size: 72, ring: true, fontSize: 28, image: photo == null ? null : NetImage(photo)),
                    Positioned(right: -2, bottom: -2, child: Container(
                      width: 24, height: 24,
                      decoration: BoxDecoration(color: HC.ink, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                      child: const Icon(Icons.photo_camera_rounded, size: 12, color: Colors.white),
                    )),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(20, w: w7, color: Colors.white)),
            Text('SR · ${p['company']} · ${p['partner']} · ID ${p['code'] ?? ''}', textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(12, color: HC.onSky)),
            const SizedBox(height: 20),
            HCard(
              lift: true, padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text('${_months[now.month - 1]}ের লক্ষ্য', style: hs(14, w: w7))),
                  if (monthTarget > 0) HChip('${bn(monthPct)}%', size: 12),
                ]),
                gap12,
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                      child: Text(tk(monthValue), style: hs(26, w: w8, num: true, h: 1.1)))),
                  if (monthTarget > 0) Text('/ ${tk(monthTarget)}', style: hs(13, color: HC.muted, num: true)),
                ]),
                gap12,
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Container(
                    height: 10, color: HC.chip, alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: monthPct / 100,
                      child: Container(decoration: const BoxDecoration(gradient: LinearGradient(colors: [HC.sky, Color(0xFF5B8CFF)]))),
                    ),
                  ),
                ),
                gap12,
                Text(monthTarget <= 0
                    ? 'মাসিক লক্ষ্য নির্ধারিত নেই'
                    : (monthValue >= monthTarget ? 'লক্ষ্য অর্জিত ✓' : 'আর ${tk(monthTarget - monthValue)} বাকি · ${bn(daysLeft)} দিন আছে'),
                    style: hs(12, color: HC.muted, num: true)),
              ]),
            ),
            gap12,
            HCard(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(children: [
                _Link('দিনের রিপোর্ট', () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SrDayReportPage()))),
                _Link('পাসওয়ার্ড পরিবর্তন', top: true, () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordPage()))),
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
          ]),
        );
      },
    );
  }
}

class _ProdRow extends StatelessWidget {
  const _ProdRow(this.cells, {this.head = false, this.first = false, this.soft = false});
  final List<String> cells;
  final bool head, first, soft;
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(vertical: head ? 0 : 9).copyWith(bottom: head ? 4 : 9),
        decoration: BoxDecoration(border: head || first ? null : const Border(top: BorderSide(color: HC.line))),
        child: Row(children: [
          Expanded(
            flex: 11,
            child: head
                ? Text(cells[0], style: hs(11, color: HC.muted))
                : Row(children: [
                    LetterAvatar(cells[0], size: 26, radius: 8, bg: soft ? HC.soft : HC.chip, fg: soft ? HC.blue : HC.ink2, fontSize: 10),
                    const SizedBox(width: 8),
                    Expanded(child: Text(cells[0], maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(13, w: w6))),
                  ]),
          ),
          for (var i = 1; i < cells.length; i++)
            Expanded(flex: 4, child: Text(cells[i], textAlign: TextAlign.right,
                style: head ? hs(11, color: HC.muted) : hs(13, w: i == 1 ? w7 : FontWeight.w400, color: i == 1 ? HC.ink : HC.muted, num: true))),
        ]),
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
