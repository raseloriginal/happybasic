import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';
import 'sr_history.dart';

Map<String, dynamic> _m(Object? v) => Map<String, dynamic>.from((v ?? {}) as Map);

const _icTruck = '<path d="M3 7h11v9H3zM14 10h4l3 3v3h-7"/><circle cx="7" cy="17.5" r="1.8"/><circle cx="17" cy="17.5" r="1.8"/>';
const _icTick = '<path d="M5 12l5 5 9-10"/>';
const _icX = '<path d="M6 6l12 12M18 6L6 18"/>';
const _icMinus = '<path d="M6 12h12"/>';

/// SR bell: van left, delivered / less taken, cancelled at the shop. Marked seen 1.5s after opening.
class SrNotificationsPage extends StatefulWidget {
  const SrNotificationsPage({super.key});
  @override
  State<SrNotificationsPage> createState() => _SrNotificationsPageState();
}

class _SrNotificationsPageState extends State<SrNotificationsPage> {
  Timer? _seen;

  @override
  void initState() {
    super.initState();
    _seen = Timer(const Duration(milliseconds: 1500), () => ApiClient.send('POST', '/sr/notifications/seen').catchError((_) => <String, dynamic>{}));
  }

  @override
  void dispose() {
    _seen?.cancel();
    super.dispose();
  }

  /// The memo of that order: the day's history holds the full order.
  Future<void> _open(Map<String, dynamic> e) async {
    final date = '${e['date']}';
    final res = await busy(context, () => ApiClient.get('/sr/history', query: {'date': date}));
    if (res == null || !mounted) return;
    final order = (res['orders'] as List).map(_m).where((o) => int0(o['id']) == int0(e['order_id'])).firstOrNull;
    if (order == null) {
      toast(context, 'অর্ডারটি পাওয়া যায়নি।');
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SrOrderDetailPage(order: order, date: date)));
  }

  @override
  Widget build(BuildContext context) {
    return SkyStatusBar(
      child: Scaffold(
        backgroundColor: HC.bg,
        body: Frame(
          color: HC.outer,
          child: ColoredBox(
            color: HC.bg,
            child: AsyncBody(
              sky: true,
              load: () => loadCached('sr_notif', () => ApiClient.get('/sr/notifications')),
              builder: (context, d, reload) {
                final events = (d['events'] as List).map(_m).toList();
                final unread = int0(d['unread']);
                String when(Map<String, dynamic> e) => e['group'] == 'আজ' ? '${e['when']}' : '${e['group']} · ${e['when']}';
                return SkyBox(
                  height: 200,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SkyHead(leading: const SkyBack(), kicker: unread > 0 ? '${bn(unread)}টি নতুন' : 'সব দেখা হয়েছে', title: 'নোটিফিকেশন'),
                    gap16,
                    HCard(
                      lift: true, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: events.isEmpty
                          ? Padding(padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Text('গত ১৪ দিনে কোনো খবর নেই', textAlign: TextAlign.center, style: hs(13, color: HC.muted)))
                          : Column(children: [
                              for (var i = 0; i < events.length; i++)
                                Container(
                                  decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: HC.line))),
                                  child: _Row(
                                    e: events[i], when: when(events[i]),
                                    onTap: events[i]['order_id'] == null ? null : () => _open(events[i]),
                                  ),
                                ),
                            ]),
                    ),
                  ]),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.e, required this.when, this.onTap});
  final Map<String, dynamic> e;
  final String when;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final unread = e['unread'] == true;
    final (icon, bg, fg) = switch ('${e['kind']}') {
      'delivered' => (_icTick, HC.blue, Colors.white),
      'partial' => (_icMinus, HC.soft, HC.blue),
      'cancelled' => (_icX, HC.redSoft, HC.red),
      _ => (_icTruck, unread ? HC.soft : HC.bg, unread ? HC.blue : HC.muted),
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          Container(
            width: 44, height: 44, alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
            child: Svg(icon, size: 20, color: fg, stroke: 2.2),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(14, w: unread ? w7 : w6)),
            Text('${e['sub'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(12, color: HC.muted, num: true)),
          ])),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(when, style: hs(11, color: HC.muted)),
            if (unread) ...[const SizedBox(height: 4), Container(width: 8, height: 8, decoration: const BoxDecoration(color: HC.blue, shape: BoxShape.circle))],
          ]),
        ]),
      ),
    );
  }
}
