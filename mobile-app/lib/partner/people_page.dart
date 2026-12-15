import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../ui/account.dart';
import '../ui/common.dart' show NetImage, confirm;
import '../ui/hkit.dart';
import 'pkit.dart';

/// PMDM — ডেলিভারি ম্যান: attendance, wage, ledger of the month.
class PeoplePage extends StatefulWidget {
  const PeoplePage({super.key});
  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> with PLoad {
  @override
  String get cacheKey => 'people';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/delivery-men');

  @override
  Widget build(BuildContext context) {
    final rows = pl(data?['rows']);
    return PPage(
      title: 'ডেলিভারি ম্যান', sub: '${monthYearBn()} · হাজিরা · মজুরি · লেজার', trailing: PHeadBtn('＋ নতুন', onTap: _new),
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      children: () => [
        if (rows.isEmpty) const PEmpty('কোনো ডেলিভারি ম্যান নেই।') else PRows([
          for (final d in rows)
            PRow(
              opacity: d['active'] == true ? 1 : .5, lead: PAvatar(ini(d['name']), size: 44, image: ApiClient.asset(d['photo'])), title: '${d['name']}',
              sub: '${d['phone']} · ${pm(d['totals'])['present']} দিন উপস্থিত${d['in_today'] == true ? ' · আজ এসেছে' : ''}',
              end: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(num0(d['net']) < 0 ? 'দেবে' : 'পাবে', style: hs(11, color: PC.mut)),
                Text(tkp(num0(d['net']).abs()), style: nt(15, color: num0(d['net']) < 0 ? PC.red : num0(d['net']) > 0 ? PC.green : PC.faint)),
              ]),
              chevron: true,
              onTap: () async {
                await showHSheet<void>(context, builder: (_) => _DmSheet(d));
                reload();
              },
            ),
        ]),
      ],
    );
  }

  Future<void> _new() {
    final name = TextEditingController(), phone = TextEditingController(), wage = TextEditingController(text: '500'), pass = TextEditingController();
    return pSheet(context, (s, set) {
      final ok = name.text.trim().isNotEmpty && bn(phone.text).replaceAll(RegExp('[^0-9]'), '').length >= 11 && typed(wage.text) > 0 && pass.text.length >= 6;
      return PCol([
        const PSheetHead(title: 'নতুন ডেলিভারি ম্যান'),
        PInput(name, 'নাম *', onChanged: (_) => set(() {})),
        PInput(phone, 'ফোন * (এই নম্বরে অ্যাপে লগইন)', phone: true, onChanged: (_) => set(() {})),
        PInput(wage, 'দৈনিক মজুরি (৳) *', number: true, onChanged: (_) => set(() {})),
        PInput(pass, 'পাসওয়ার্ড * (কমপক্ষে 6 অক্ষর)', onChanged: (_) => set(() {})),
        const PHint('সেভ করলে এই ফোন নম্বর ও পিন 1234 দিয়ে ডেলিভারি অ্যাপে লগইন করা যাবে। আজ থেকে হাজিরা গোনা শুরু হবে।'),
        PBig('সেভ করুন', onTap: !ok ? null : () async {
          final r = await pAct(s, () => pSend('POST', '/delivery-men', {'name': name.text.trim(), 'number': bn(phone.text.trim()), 'salary': 0, 'daily_wage': typed(wage.text), 'password': pass.text}), ok: '${name.text.trim()} যোগ হলো · অ্যাপে লগইন করতে পারবে');
          if (r == null) return;
          if (s.mounted) Navigator.pop(s);
          reload();
        }),
      ]);
    });
  }
}

class _DmSheet extends StatefulWidget {
  const _DmSheet(this.row);
  final Map<String, dynamic> row;
  @override
  State<_DmSheet> createState() => _DmSheetState();
}

class _DmSheetState extends State<_DmSheet> {
  late Map<String, dynamic> _d = widget.row;
  List<Map<String, dynamic>>? _ledger;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ApiClient.get('/partner/delivery-men/${_d['id']}/ledger');
      if (mounted) {
        setState(() {
          _d = pm(r['row']);
          _ledger = pl(r['ledger']);
        });
      }
    } on ApiException catch (e) {
      if (mounted) pToast(context, e.message, error: true);
    }
  }

  Future<void> _entry(String type, String label) async {
    final amt = TextEditingController(), note = TextEditingController();
    final ok = await pSheet<bool>(context, (s, set) => PCol([
          PSheetHead(title: label, sub: '${_d['name']} · আজ'),
          PMoneyBox(controller: amt, label: 'কত টাকা?', onChanged: (_) => set(() {})),
          PPick<String>(cols: 4, items: const [('200', '৳200'), ('500', '৳500'), ('1000', '৳1,000'), ('2000', '৳2,000')], value: amt.text, onTap: (v) => set(() => amt.text = v)),
          PInput(note, 'নোট (ঐচ্ছিক)'),
          PBig('সেভ করুন', onTap: typed(amt.text) <= 0 ? null : () async {
            final r = await pAct(s, () => pSend('POST', '/delivery-men/${_d['id']}/entries', {'type': type, 'amount': typed(amt.text), 'note': note.text.trim(), 'date': todayYmd()}));
            if (r != null && s.mounted) Navigator.pop(s, true);
          }),
        ]));
    if (ok == true) _load();
  }

  Future<void> _pay() async {
    final net = num0(_d['net']);
    if (!await confirm(context, '${_d['name']}-কে ${tkp(net)} দেবেন?', body: 'এই মাসের পাওনা থেকে বেতন হিসেবে লেখা হবে।', yes: 'বেতন দিন') || !mounted) return;
    final r = await pAct(context, () => pSend('POST', '/delivery-men/${_d['id']}/entries', {'type': 'payment', 'amount': net, 'note': '', 'date': todayYmd()}), ok: '${_d['name']}-কে ${tkp(net)} বেতন দেওয়া হলো');
    if (r != null) _load();
  }

  /// Tap a day: present → half → absent → holiday → present.
  Future<void> _day(Map d) async {
    const next = {'present': 'half', 'half': 'absent', 'absent': 'holiday'};
    final r = await pAct(context, () => pSend('POST', '/delivery-men/${_d['id']}/days', {'date': d['date'], 'status': next[d['status']] ?? 'present'}), quiet: true);
    if (r != null) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final net = num0(_d['net']);
    return PCol([
      PSheetHead(lead: PAvatar(ini(_d['name']), size: 48, image: ApiClient.asset(_d['photo'])), title: '${_d['name']}', sub: '${_d['phone']} · দিনে ${tkp(_d['daily_wage'])}'),
      PSeg(items: const ['হিসাব', 'হাজিরা', 'লেজার'], index: _tab, onTap: (i) => setState(() => _tab = i)),
      if (_tab == 0) ..._account(net),
      if (_tab == 1) ..._days(),
      if (_tab == 2) ..._book(),
      PBig(net > 0 ? '✓ বেতন দিন · ${tkp(net)}' : 'এখন দেওয়ার মতো বেতন নেই', color: PC.green, height: 54, size: 16, onTap: net > 0 ? _pay : null),
    ]);
  }

  List<Widget> _account(double net) {
    Widget row(String k, String v, Color c) => DecoratedBox(decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFFE6EAF2)))), child: PKv(k, v, color: c, size: 14.5, vpad: 10));
    return [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), decoration: BoxDecoration(color: PC.tile, borderRadius: BorderRadius.circular(18)),
        child: Column(children: [
          row('মজুরি (${numTrim(pm(_d['totals'])['worked'])} দিন হাজিরা)', tks(_d['wage']), PC.green),
          row('অ্যাডভান্স নিয়েছে', tkp(-num0(_d['advance'])), PC.red),
          row('ক্যাশ শর্ট', tkp(-num0(_d['short'])), PC.red),
          row('বাড়তি / অন্যান্য', tks(_d['over']), PC.green),
          if (num0(_d['paid']) > 0) row('বেতন দেওয়া হয়েছে', tkp(-num0(_d['paid'])), PC.red),
          PKv(net < 0 ? 'দেবে' : 'পাবে', tkp(net.abs()), bold: true, size: 18, vpad: 12, color: net < 0 ? PC.red : PC.green),
        ]),
      ),
      Text('নতুন এন্ট্রি', style: hs(13, w: w7)),
      Row(children: [
        Expanded(child: PBig.line('💵 অ্যাডভান্স', fg: PC.red, height: 46, size: 12.5, onTap: () => _entry('advance', 'অ্যাডভান্স'))),
        const SizedBox(width: 8),
        Expanded(child: PBig.line('＋ বাড়তি', fg: PC.green, height: 46, size: 12.5, onTap: () => _entry('over', 'বাড়তি'))),
        const SizedBox(width: 8),
        Expanded(child: PBig.line('− শর্ট', fg: PC.red, height: 46, size: 12.5, onTap: () => _entry('short', 'ক্যাশ শর্ট'))),
      ]),
    ];
  }

  List<Widget> _days() {
    const look = {'present': (PC.greenSoft, PC.green), 'half': (PC.amberSoft, Color(0xFFD97706)), 'absent': (PC.redSoft, PC.red), 'holiday': (PC.soft, PC.blue), 'pending': (Colors.white, PC.ink)};
    final t = pm(_d['totals']), days = pl(_d['days']).where((d) => d['status'] != 'future').toList();
    Widget key(String l, Object? n, Color c) => Text('■ $l ${bn(n)}', style: hs(11.5, w: w7, color: c));
    return [
      Wrap(spacing: 10, runSpacing: 4, children: [key('উপস্থিত', t['present'], PC.green), key('হাফ ডে', t['half'], const Color(0xFFD97706)), key('অনুপস্থিত', t['absent'], PC.red), key('ছুটি', t['holiday'], PC.blue)]),
      GridView.count(
        crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero, mainAxisSpacing: 5, crossAxisSpacing: 5, childAspectRatio: 1.3,
        children: [
          for (final d in days)
            GestureDetector(
              onTap: d['status'] == 'none' ? null : () => _day(d),
              child: Container(
                alignment: Alignment.center,
                decoration: BoxDecoration(color: look[d['status']]?.$1 ?? PC.tile, borderRadius: BorderRadius.circular(9), border: d['status'] == 'pending' ? Border.all(color: PC.blue, width: 1.5) : null),
                child: Text('${d['day']}', style: nt(12, color: look[d['status']]?.$2 ?? PC.chev)),
              ),
            ),
        ],
      ),
      PHint('দিনে চাপ দিলে অবস্থা বদলায় · 💼 হাজিরা অনুযায়ী মজুরি ${tkp(_d['wage'])}'),
    ];
  }

  static const _types = {'advance': 'অ্যাডভান্স নিয়েছে', 'short': 'ক্যাশ শর্ট', 'over': 'বাড়তি', 'payment': 'বেতন দেওয়া'};

  List<Widget> _book() => _ledger == null
      ? const [Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: PC.blue)))]
      : [
          for (final l in _ledger!)
            Row(children: [
              SizedBox(width: 52, child: Text(dShort(l['type'] == 'wage' ? l['to'] : l['date']), style: hs(12, w: w7, color: PC.mut))),
              Expanded(child: Text(l['type'] == 'wage' ? 'মজুরি · ${numTrim(l['worked'])} দিন' : '${_types[l['type']] ?? l['type']}${'${l['note'] ?? ''}'.isEmpty ? '' : ' · ${l['note']}'}', style: hs(13.5))),
              const SizedBox(width: 8),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(tks(l['amount']), style: nt(13.5, color: num0(l['amount']) < 0 ? PC.red : PC.green)), Text(tkp(l['balance']), style: nt(10.5, color: PC.faint, w: w6))]),
            ]),
        ];
}

/// PMSettings — সেটিংস: business info, companies, people, due rule, account.
class PartnerSettingsPage extends StatefulWidget {
  const PartnerSettingsPage({super.key});
  @override
  State<PartnerSettingsPage> createState() => _PartnerSettingsPageState();
}

class _PartnerSettingsPageState extends State<PartnerSettingsPage> with PLoad {
  final _name = TextEditingController(), _owner = TextEditingController(), _phone = TextEditingController(), _lic = TextEditingController(), _addr = TextEditingController();
  final _limit = TextEditingController(), _daysC = TextEditingController();
  bool _filled = false;
  List<int>? _logo;

  @override
  String get cacheKey => 'settings';
  @override
  Future<Map<String, dynamic>> fetch() => ApiClient.get('/partner/settings');

  /// Form fields are filled once, so a background refresh never wipes what is being typed.
  void _fill() {
    if (_filled || data == null) return;
    _filled = true;
    final p = pm(data!['partner']), d = pm(data!['due']);
    _name.text = '${p['name'] ?? ''}';
    _owner.text = '${p['owner_name'] ?? ''}';
    _phone.text = '${p['phone'] ?? ''}';
    _lic.text = '${p['trade_license'] ?? ''}';
    _addr.text = '${p['address'] ?? ''}';
    _limit.text = plain(num0(d['limit']));
    _daysC.text = '${int0(d['days'])}';
  }

  Future<void> _save() async {
    final r = await pAct(context, () async {
      await pForm('/settings/info', {'name': _name.text.trim(), 'owner_name': _owner.text.trim(), 'phone': bn(_phone.text.trim()), 'trade_license': _lic.text.trim(), 'address': _addr.text.trim()},
          fileField: _logo == null ? null : 'logo', bytes: _logo, filename: 'logo.jpg');
      return pSend('POST', '/dues/settings', {'limit': typed(_limit.text), 'days': typed(_daysC.text).round()});
    }, ok: 'সেটিংস সেভ হলো');
    if (r == null || !mounted) return;
    _logo = null;
    context.read<AuthState>().refreshProfile();
    reload();
  }

  @override
  Widget build(BuildContext context) {
    _fill();
    final srs = (data?['srs'] as List? ?? []).join(', ');
    return PPage(
      title: 'সেটিংস', sub: 'একবার ঠিক করলে সব পেজে কাজে লাগবে',
      loading: data == null, error: err, stale: stale, onRefresh: reload,
      children: () => [
        const PLabel('🏢 ব্যবসার তথ্য'),
        PCard(child: PCol(gap: 10, [
          Row(children: [
            Container(
              width: 58, height: 58, clipBehavior: Clip.antiAlias, alignment: Alignment.center, decoration: BoxDecoration(color: PC.blue, borderRadius: BorderRadius.circular(18)),
              child: _logo != null ? const Text('✓', style: TextStyle(color: Colors.white, fontSize: 24)) : SizedBox.expand(child: NetImage(ApiClient.asset(pm(data?['partner'])['logo']), fallback: Center(child: Text(ini(_name.text), style: hs(22, w: w8, color: Colors.white))))),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('লোগো', style: hs(15, w: w7)), Text(_logo != null ? 'সেভ চাপলে আপলোড হবে' : 'মেমো, ইনভয়েস আর লেজার প্রিন্টে যাবে', style: hs(11.5, color: PC.faint))])),
            const SizedBox(width: 8),
            SizedBox(width: 84, child: PBig.line('আপলোড', height: 38, size: 13, onTap: () async {
              final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 85);
              final b = await x?.readAsBytes();
              if (b != null && mounted) setState(() => _logo = b);
            })),
          ]),
          PInput(_name, 'ব্যবসার নাম'),
          Row(children: [Expanded(child: PInput(_owner, 'মালিকের নাম')), const SizedBox(width: 8), Expanded(child: PInput(_phone, 'মোবাইল (লগইন নম্বর)', phone: true))]),
          PInput(_lic, 'ট্রেড লাইসেন্স নং'),
          PInput(_addr, 'গুদামের ঠিকানা'),
        ])),
        const PLabel('🏭 কোন কোম্পানির মাল রাখি'),
        PRows([
          for (final c in pl(data?['companies']))
            PRow(lead: const PEmoji('🏭', size: 36), title: '${c['name']}', end: PSwitch(c['on'] == true, label: '${c['name']}', onTap: () => act(() => pSend('POST', '/settings/companies/${c['id']}/toggle')))),
        ]),
        const PLabel('🚚 লোকজন'),
        PRows([
          PRow(lead: const PEmoji('🚚', size: 36), title: 'ডেলিভারি ম্যান', sub: '${data?['dm_count']} জন · হাজিরা · মজুরি', chevron: true, onTap: () => pPush(context, const PeoplePage())),
          PRow(lead: const PEmoji('👥', size: 36), title: 'SR', sub: srs.isEmpty ? 'কোনো SR নেই' : srs),
        ]),
        const PLabel('⚙ বাকির নিয়ম'),
        PCard(child: PCol(gap: 10, [
          Text('সীমা বা দিন পার হলে দোকানটা লাল দেখাবে, আর DM বাকি চাইলে সতর্ক করবে।', style: hs(12, color: PC.mut)),
          Row(children: [Expanded(child: PInput(_limit, 'এক দোকানে সর্বোচ্চ বাকি (৳)', number: true)), const SizedBox(width: 8), Expanded(child: PInput(_daysC, 'সর্বোচ্চ কত দিন', number: true))]),
        ])),
        PBig('সেভ করুন', onTap: _save),
        const PLabel('📱 অ্যাপ ও অ্যাকাউন্ট'),
        const AccountCard(),
      ],
    );
  }
}
