import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/offline.dart';
import '../core/session.dart';
import '../core/store.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/motion.dart';
import '../ui/pwa_kit.dart';
import 'memo_share.dart';
import 'shop_edit.dart';
import 'sr_motion.dart';
import 'sr_pages.dart' show qtyText;

Color _tint(Object? hex) {
  final s = (hex ?? '').toString().replaceFirst('#', '');
  final v = int.tryParse(s.length == 6 ? 'FF$s' : s, radix: 16);
  return v == null ? const Color(0xFFEEF2FB) : Color(v);
}

String _trim(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);

/// One product in the cart: pieces + the money the SR settles on (the difference to the base price is the O/C).
class _Line {
  _Line(this.p, {this.pcs = 0, this.total = 0}) : qpu = int0(p['qty_per_unit']).clamp(1, 100000);
  final Map<String, dynamic> p;
  final int qpu;
  int pcs;
  double total;

  double get rate => num0(p['pc_price']);
  double get base => pcs * rate;
  double get oc => total - base;
  double get perPc => pcs > 0 ? total / pcs : rate;
  String get unit => unitBn('${p['unit_type']}');
  String get qty => qtyText(pcs, qpu, unit);

  /// Card badge: "২ কার্টন + ৩ পি." / "১২ পিস".
  String get badge {
    if (qpu == 1 || pcs < qpu) return '${bn(pcs)} পিস';
    final u = pcs ~/ qpu, e = pcs % qpu;
    return e > 0 ? '${bn(u)} $unit + ${bn(e)} পি.' : '${bn(u)} $unit';
  }

  _Line copy() => _Line(p, pcs: pcs, total: total);
}

Widget _thumb(Map<String, dynamic> p, double size, double radius, {Color? bg}) => Container(
      width: size, height: size,
      decoration: BoxDecoration(color: bg ?? _tint(p['tint']), borderRadius: BorderRadius.circular(radius)),
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.all(size > 50 ? 8 : 4),
      child: NetImage(ApiClient.asset(p['image']), fit: BoxFit.contain,
          fallback: Center(child: Text('${p['code'] ?? '${p['name']}'.characters.first}', style: hs(size > 50 ? 16 : 12, w: w8, color: HC.ink2)))),
    );

/// Number pad entry for a stepper value (long counts are faster to type than to tap).
Future<int?> _askNumber(BuildContext context, String title, int value) async {
  final c = TextEditingController(text: value == 0 ? '' : '$value');
  final r = await showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: hs(16, w: w7)),
      content: TextField(
        controller: c, autofocus: true, keyboardType: TextInputType.number, textAlign: TextAlign.center,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly], style: hs(24, w: w8, num: true),
        onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v) ?? 0),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('বাতিল')),
        FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(c.text) ?? 0), child: const Text('ঠিক আছে')),
      ],
    ),
  );
  c.dispose();
  return r;
}

/// SR3 · অর্ডার নিন (design): blue head with the shop and its phone, grid (2 or 3 across) of products the SR
/// can arrange (long press), white cart pill; SR3খ product sheet; cart; "পাঠানো হচ্ছে… → সফল হয়েছে!" sheet.
class OrderEditorPage extends StatefulWidget {
  const OrderEditorPage({super.key, required this.shop, required this.products, this.existing});
  final Map<String, dynamic> shop;
  final List<Map<String, dynamic>> products;
  final Map<String, dynamic>? existing;
  @override
  State<OrderEditorPage> createState() => _OrderEditorPageState();
}

class _OrderEditorPageState extends State<OrderEditorPage> {
  static const _icSearch = '<circle cx="11" cy="11" r="6"/><path d="M20 20l-4-4"/>';
  static const _icClose = '<path d="M6 6l12 12M18 6L6 18"/>';
  static const _icGrid2 = '<path d="M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z"/>';
  static const _icGrid3 = '<path d="M4 5h4v4H4zM10 5h4v4h-4zM16 5h4v4h-4zM4 11h4v4H4zM10 11h4v4h-4zM16 11h4v4h-4zM4 17h4v4H4zM10 17h4v4h-4zM16 17h4v4h-4z"/>';
  static const _recentKey = 'sr_recent_products';
  static const _orderKey = 'sr_product_order';
  static const _colsKey = 'sr_product_cols';

  final Map<String, _Line> _cart = {};
  bool _phoneAsked = false;
  final _search = TextEditingController();
  final _cartKey = GlobalKey();
  String _q = '';
  int? _orderId; // set once saved online, so a second save updates the same order
  bool _searchOpen = false;
  List<String> _recent = [];
  List<String> _arranged = []; // product ids in the SR's own order
  late bool _three = LocalStore.getString(_colsKey) == '3';
  bool _arranging = false;
  String? _picked; // product being moved while arranging
  int _bump = 0;

  bool get _editing => _orderId != null;
  bool get _locked => widget.existing != null && widget.existing!['editable'] != true;

  @override
  void initState() {
    super.initState();
    _recent = (LocalStore.getString(_recentKey) ?? '').split('\n').where((x) => x.isNotEmpty).toList();
    _arranged = (LocalStore.getString(_orderKey) ?? '').split(',').where((x) => x.isNotEmpty).toList();
    if (widget.existing != null) {
      _orderId = int0(widget.existing!['id']);
      for (final it in (widget.existing!['items'] as List? ?? const [])) {
        final m = Map<String, dynamic>.from(it as Map);
        for (final p in widget.products) {
          if ('${p['id']}' == '${m['product_id']}') _cart['${p['id']}'] = _Line(p, pcs: int0(m['pcs']), total: num0(m['total']));
        }
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<_Line> get _lines => _cart.values.where((l) => l.pcs > 0).toList();
  double get _sum => _lines.fold(0, (a, l) => a + l.total);

  /// Products in the SR's arranged order (new products after the arranged ones, in catalogue order).
  List<Map<String, dynamic>> get _ordered {
    final at = {for (final (i, id) in _arranged.indexed) id: i};
    final list = [...widget.products];
    list.sort((a, b) => (at['${a['id']}'] ?? 1 << 20).compareTo(at['${b['id']}'] ?? 1 << 20));
    return list;
  }

  void _saveArrangement(List<String> ids) {
    _arranged = ids;
    LocalStore.setString(_orderKey, ids.join(','));
  }

  /// "সম্প্রতি": the last 3 product names added to an order on this phone.
  void _remember(String name) {
    _recent = [name, ..._recent.where((x) => x != name)].take(3).toList();
    LocalStore.setString(_recentKey, _recent.join('\n'));
  }

  Future<void> _openProduct(Map<String, dynamic> p) async {
    if (_locked) {
      toast(context, 'এই অর্ডার ট্রিপে চলে গেছে — আর পরিবর্তন করা যাবে না।', error: true);
      return;
    }
    // A shop without a valid Bangladeshi number: offer to fix it once; the order can go on without fixing.
    if (!_phoneAsked && bdPhone('${widget.shop['phone']}') == null) {
      _phoneAsked = true;
      if (await showPhoneWarning(context, widget.shop) && mounted) await _editShop();
      if (!mounted) return;
    }
    final key = '${p['id']}';
    final res = await showHSheet<_Line>(context, builder: (_) => _ProductSheet(line: (_cart[key] ?? _Line(p)).copy(), existing: _cart.containsKey(key)));
    if (!mounted || res == null) return;
    final added = res.pcs > 0 && (_cart[key]?.pcs ?? 0) != res.pcs;
    if (res.pcs > 0) _remember('${p['name']}');
    setState(() => res.pcs <= 0 ? _cart.remove(key) : _cart[key] = res);
    if (!added) return;
    // The product flies into the cart pill, which then bounces.
    final size = MediaQuery.of(context).size;
    final box = _cartKey.currentContext?.findRenderObject() as RenderBox?;
    final to = box != null && box.attached ? box.localToGlobal(box.size.center(Offset.zero)) : Offset(48, size.height - 60);
    await flyToCart(context, _thumb(p, 80, 22), Offset(size.width / 2, size.height * .62), to);
    if (mounted) setState(() => _bump++);
  }

  /// "দোকানের তথ্য" popup; true when saved (the shop map here is updated in place).
  Future<bool> _editShop() async {
    final r = await showShopEdit(context, widget.shop);
    if (r == null || !mounted) return false;
    setState(() => widget.shop.addAll(r));
    return true;
  }

  Future<void> _longPress(Map<String, dynamic> p) async {
    if (_arranging) return;
    HapticFeedback.mediumImpact();
    final ids = _ordered.map((x) => '${x['id']}').toList();
    final r = await showHSheet<String>(context, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text('${p['name']}', style: hs(17, w: w8)),
      const SizedBox(height: 10),
      _sheetOption('⭐', const Color(0xFFFFF4D6), HC.ink, 'সবার উপরে রাখুন', () => Navigator.pop(ctx, 'top')),
      const SizedBox(height: 10),
      _sheetOption('⠿', HC.soft, HC.sky, 'নিজের মতো সাজান', () => Navigator.pop(ctx, 'arrange')),
      const SizedBox(height: 4),
      TextButton(onPressed: () => Navigator.pop(ctx), child: Text('বাতিল', style: hs(15, w: w6, color: const Color(0xFF6B7486)))),
    ]));
    if (!mounted) return;
    if (r == 'top') {
      setState(() => _saveArrangement(['${p['id']}', ...ids.where((x) => x != '${p['id']}')]));
    } else if (r == 'arrange') {
      setState(() {
        _arranging = true;
        _picked = null;
      });
    }
  }

  Widget _sheetOption(String icon, Color bg, Color fg, String label, VoidCallback onTap) => Material(
        color: const Color(0xFFF6F8FC),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            height: 56, padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Container(width: 34, height: 34, alignment: Alignment.center, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                  child: Text(icon, style: hs(17, w: w8, color: fg, h: 1))),
              const SizedBox(width: 12),
              Text(label, style: hs(15, w: w7)),
            ]),
          ),
        ),
      );

  /// Arranging: first tap picks a product, the second puts it where that product is.
  void _arrangeTap(Map<String, dynamic> p) {
    final id = '${p['id']}';
    HapticFeedback.selectionClick();
    if (_picked == null) return setState(() => _picked = id);
    if (_picked == id) return setState(() => _picked = null);
    final ids = _ordered.map((x) => '${x['id']}').toList();
    final from = ids.indexOf(_picked!), to = ids.indexOf(id);
    ids.removeAt(from);
    ids.insert(to, _picked!);
    setState(() {
      _saveArrangement(ids);
      _picked = null;
    });
  }

  Future<void> _openCart() async {
    final go = await showHSheet<String>(context, builder: (_) => _CartSheet(
          lines: _lines, editing: _editing && !_locked,
          onChange: (l) => setState(() => l.pcs <= 0 ? _cart.remove('${l.p['id']}') : _cart['${l.p['id']}'] = l),
        ));
    if (!mounted) return;
    if (go == 'send') {
      await _save();
    } else if (go == 'cancel') {
      await _cancel();
    }
  }

  Future<void> _save() async {
    final lines = _lines;
    if (lines.isEmpty) {
      toast(context, 'কমপক্ষে একটি পণ্য যোগ করুন।', error: true);
      return;
    }
    for (final l in lines) {
      if (l.total <= 0) {
        toast(context, '${l.p['name']}-এর মোট টাকা দিন।', error: true);
        return;
      }
    }
    final body = {
      'retailer_id': int0(widget.shop['id']),
      'items': [for (final l in lines) {'product_id': int0(l.p['id']), 'pcs': l.pcs, 'total': l.total}],
      'at': DateTime.now().millisecondsSinceEpoch ~/ 1000,
    };
    // The server keeps one open order per shop and day, so an offline save (queued) safely replaces it later.
    Future<WriteResult> send() => _editing
        ? OfflineQueue.write('PUT', '/sr/orders/$_orderId', body: body, label: '${widget.shop['name']}-এর অর্ডার পরিবর্তন')
        : OfflineQueue.write('POST', '/sr/orders', body: body, label: '${widget.shop['name']}-এর অর্ডার');
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x730A0F1E),
      builder: (_) => _SendSheet(
        shop: widget.shop,
        lines: [for (final l in lines) l.copy()],
        sr: '${context.read<AuthState>().profile['name'] ?? ''}',
        send: send,
        onSaved: (order) {
          if (order != null) _orderId = int0(order['id']);
        },
      ),
    );
    if (done == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _cancel() async {
    if (!await confirm(context, 'অর্ডার বাতিল করবেন?', body: '${widget.shop['name']}-এর আজকের অর্ডার মুছে যাবে।', danger: true, yes: 'বাতিল করুন')) return;
    if (!mounted) return;
    final r = await busy(context, () => OfflineQueue.write('DELETE', '/sr/orders/$_orderId', label: '${widget.shop['name']}-এর অর্ডার বাতিল'));
    if (r != null && mounted) {
      toast(context, r.queued ? 'ইন্টারনেট এলে বাতিল হবে।' : (r.data['message'] ?? 'বাতিল হয়েছে।').toString());
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) => IntroOnce(
        id: 'sr3',
        loader: const ProductsLoader(),
        builder: (_, _) => _page(),
      );

  Widget _glass(String icon, String label, VoidCallback onTap) => GlassBtn(icon: icon, label: label, onTap: onTap);

  Widget _page() {
    final q = _q.trim().toLowerCase();
    final shown = _ordered.where((p) => q.isEmpty || '${p['name']} ${p['code']}'.toLowerCase().contains(q)).toList();
    final count = _lines.length;
    final bottom = MediaQuery.of(context).padding.bottom;
    final top = MediaQuery.of(context).padding.top;
    final phone = '${widget.shop['phone'] ?? ''}'.trim();
    return SkyStatusBar(
      child: PopScope(
        canPop: !_arranging,
        onPopInvokedWithResult: (did, _) {
          if (!did) setState(() => _arranging = false);
        },
        child: Scaffold(
          backgroundColor: HC.bg,
          body: Stack(children: [
            CustomScrollView(slivers: [
              // Flat blue head (132 px under the status bar, rounded bottom) like the design.
              SliverToBoxAdapter(
                child: Stack(children: [
                  Positioned(left: 0, right: 0, top: 0, height: 132 + top,
                      child: const DecoratedBox(decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.vertical(bottom: Radius.circular(30))))),
                  Padding(
                    padding: EdgeInsets.fromLTRB(18, top + 12, 18, 0),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Rise(index: 1, child: Row(children: [
                        const SkyBack(),
                        const SizedBox(width: 10),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${widget.shop['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(19, w: w8, color: Colors.white, h: 1.2)),
                          const SizedBox(height: 4),
                          Row(children: [
                            Flexible(child: Text(phone.isEmpty ? 'নম্বর নেই' : bn(phone), maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: hs(12, color: bdPhone(phone) == null ? const Color(0xFFFFC2BF) : HC.onSky, ls: .3, num: true))),
                            const SizedBox(width: 6),
                            Semantics(
                              button: true, label: 'দোকানের তথ্য বদলান',
                              child: GestureDetector(
                                onTap: _editShop,
                                child: Container(
                                  width: 22, height: 22, alignment: Alignment.center,
                                  decoration: BoxDecoration(color: const Color(0x2EFFFFFF), borderRadius: BorderRadius.circular(7)),
                                  child: const Svg('<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13 7l4 4"/>', size: 12, color: Colors.white, stroke: 2.4),
                                ),
                              ),
                            ),
                          ]),
                        ])),
                        const SizedBox(width: 10),
                        _glass(_three ? _icGrid3 : _icGrid2, 'গ্রিড / তালিকা', () {
                          setState(() => _three = !_three);
                          LocalStore.setString(_colsKey, _three ? '3' : '2');
                        }),
                        const SizedBox(width: 10),
                        _glass(_icSearch, 'পণ্য খুঁজুন', () => setState(() => _searchOpen = !_searchOpen)),
                      ])),
                      if (_searchOpen || _q.isNotEmpty) ...[gap12, _searchPanel()],
                      SizedBox(height: _searchOpen || _q.isNotEmpty ? 0 : 132 + top - (top + 12) - 46),
                    ]),
                  ),
                ]),
              ),
              if (_locked)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
                    child: HCard(color: HC.redSoft, border: false, child: Text('এই অর্ডার ট্রিপে চলে গেছে — আর পরিবর্তন করা যাবে না।', style: hs(13, w: w6, color: HC.red))),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                sliver: SliverToBoxAdapter(child: Rise(index: 2, child: Text(q.isEmpty ? 'সব পণ্য' : 'খোঁজার ফলাফল', style: hs(17, w: w8)))),
              ),
              if (shown.isEmpty)
                const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.symmetric(horizontal: 18), child: HEmpty('কোনো পণ্য পাওয়া যায়নি', body: 'অন্য নামে খুঁজুন।')))
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(18, 0, 18, 110 + bottom),
                  sliver: SliverGrid.builder(
                    itemCount: shown.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: _three ? 3 : 2, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: _three ? 152 : 182),
                    itemBuilder: (_, i) => Rise(key: ValueKey('p${shown[i]['id']}'), index: 3 + i, child: _gridCard(shown[i], i)),
                  ),
                ),
            ]),
            if (_arranging) Positioned(left: 12, right: 12, top: top + 8, child: _arrangeBar()),
            if (count > 0 && !_arranging)
              Positioned(left: 14, right: 14, bottom: 14 + bottom, child: Bump(tick: _bump, peak: 1.04, child: _cartBar(count))),
          ]),
        ),
      ),
    );
  }

  /// White search card: input + close, then "সম্প্রতি" chips.
  Widget _searchPanel() => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: HC.lift),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            height: 46, padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
            decoration: BoxDecoration(color: HC.bg, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Svg(_icSearch, size: 18, color: HC.muted, stroke: 1.8),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _search, autofocus: _q.isEmpty, onChanged: (v) => setState(() => _q = v), textInputAction: TextInputAction.search,
                  style: hs(14), decoration: InputDecoration(hintText: 'পণ্যের নাম লিখুন…', hintStyle: hs(14, color: HC.faint), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, isDense: true, filled: false, contentPadding: EdgeInsets.zero),
                ),
              ),
              Semantics(button: true, label: 'বন্ধ করুন', child: GestureDetector(
                onTap: () => setState(() {
                  _search.clear();
                  _q = '';
                  _searchOpen = false;
                }),
                child: Container(width: 34, height: 34, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                    child: const Center(child: Svg(_icClose, size: 16, color: HC.ink, stroke: 1.8))),
              )),
            ]),
          ),
          if (_recent.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('সম্প্রতি:', style: hs(12, color: HC.muted)),
              for (final r in _recent)
                GestureDetector(
                  onTap: () => setState(() {
                    _search.text = r;
                    _q = r;
                  }),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: HC.soft, borderRadius: BorderRadius.circular(999)),
                    child: Text(r, style: hs(12, w: w6, color: HC.blue)),
                  ),
                ),
            ]),
          ],
        ]),
      );

  ({String text, bool low}) _stock(Map<String, dynamic> p) {
    final avail = int0(p['available_pcs']);
    final low = avail <= int0(p['qty_per_unit']).clamp(1, 100000) * 2;
    return (text: low ? 'স্টক ${bn(avail < 0 ? 0 : avail)} · কম' : 'স্টক ${bn(avail)}', low: low);
  }

  /// SR3 card: picture box (badge when in the order), name, piece price, stock pill. Long press: arrange menu.
  Widget _gridCard(Map<String, dynamic> p, int i) {
    final id = '${p['id']}';
    final inCart = _cart[id];
    final st = _stock(p);
    final picked = _picked == id;
    final selected = inCart != null && inCart.pcs > 0;
    final border = picked ? HC.sky : (selected ? HC.sky : (_arranging ? const Color(0xFFDDE5F7) : const Color(0xFFEEF1F5)));
    final small = _three;
    return Wiggle(
      on: _arranging && !picked,
      index: i,
      child: AnimatedScale(
        scale: picked ? 1.06 : 1,
        duration: const Duration(milliseconds: 200),
        child: Press(
          child: Material(
            color: selected ? const Color(0xFFF5F8FF) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: border, width: 1.5)),
            shadowColor: const Color(0xB31A3FD6),
            elevation: selected || picked ? 6 : 0,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _arranging ? _arrangeTap(p) : _openProduct(p),
              onLongPress: () => _longPress(p),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(
                    height: small ? 78 : 108,
                    child: Stack(children: [
                      Positioned.fill(child: Container(
                        decoration: BoxDecoration(color: selected ? HC.soft : const Color(0xFFEEF2FB), borderRadius: BorderRadius.circular(16)),
                        clipBehavior: Clip.antiAlias,
                        padding: EdgeInsets.all(small ? 8 : 12),
                        child: NetImage(ApiClient.asset(p['image']), fit: BoxFit.contain,
                            fallback: Center(child: Text('${p['code'] ?? '${p['name']}'.characters.first}', style: hs(16, w: w8, color: HC.ink2)))),
                      )),
                      if (selected)
                        Positioned(right: 6, top: 6, left: small ? 6 : null, child: Align(
                          alignment: Alignment.topRight,
                          child: Container(
                            height: 24, padding: const EdgeInsets.symmetric(horizontal: 10), alignment: Alignment.center,
                            decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Colors.white, spreadRadius: 2)]),
                            child: FittedBox(child: Text(inCart.badge, style: hs(11, w: w7, color: Colors.white, h: 1, num: true))),
                          ),
                        )),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(small ? 13 : 14.5, w: w7, h: 1.25)),
                      const SizedBox(height: 4),
                      Row(children: [
                        Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
                            child: Text(tk(p['pc_price']), style: hs(small ? 15 : 17, w: w8, num: true, h: 1.2)))),
                        if (!small)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: st.low ? HC.redSoft2 : const Color(0xFFF1F4F9), borderRadius: BorderRadius.circular(999)),
                            child: Text(st.text, style: hs(11, w: st.low ? w7 : w5, color: st.low ? HC.red : HC.muted, num: true)),
                          ),
                      ]),
                      if (small)
                        Text(st.text, maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(10.5, w: st.low ? w7 : w5, color: st.low ? HC.red : HC.muted, num: true)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// "সাজাচ্ছেন" bar over the head while arranging.
  Widget _arrangeBar() => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 300),
        builder: (_, k, child) => Opacity(opacity: k, child: Transform.translate(offset: Offset(0, -10 * (1 - k)), child: child)),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.circular(18),
              boxShadow: const [BoxShadow(color: Color(0xB31A3FD6), blurRadius: 30, offset: Offset(0, 14), spreadRadius: -12)]),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('সাজাচ্ছেন', style: hs(14, w: w8, color: Colors.white, h: 1.3)),
              Text(_picked != null ? 'এখন যেখানে রাখবেন সেই পণ্যে চাপুন' : 'যে পণ্য সরাবেন সেটায় চাপুন', style: hs(12, color: Colors.white.withValues(alpha: .85), h: 1.3)),
            ])),
            GestureDetector(
              onTap: () => setState(() {
                _saveArrangement([]);
                _picked = null;
              }),
              child: Container(height: 34, padding: const EdgeInsets.symmetric(horizontal: 10), alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0x29FFFFFF), borderRadius: BorderRadius.circular(10)),
                  child: Text('আগের মতো', style: hs(12, w: w7, color: Colors.white))),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => setState(() {
                _arranging = false;
                _picked = null;
              }),
              child: Container(height: 34, padding: const EdgeInsets.symmetric(horizontal: 12), alignment: Alignment.center,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                  child: Text('✓ শেষ', style: hs(13, w: w8, color: HC.sky))),
            ),
          ]),
        ),
      );

  /// White pill: cart icon with a red count, the first three product pictures, "৳মোট · কার্ট ›".
  Widget _cartBar(int count) {
    final lines = _lines;
    return Semantics(
      button: true, label: 'কার্ট খুলুন',
      child: GestureDetector(
        onTap: _locked ? null : _openCart,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 7, 7, 7),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: HC.sky, width: 2),
              boxShadow: const [BoxShadow(color: Color(0x731A3FD6), blurRadius: 30, offset: Offset(0, 14), spreadRadius: -14)]),
          child: Row(children: [
            SizedBox(
              key: _cartKey, width: 34, height: 40,
              child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                const Svg('<circle cx="9" cy="20" r="1.5"/><circle cx="18" cy="20" r="1.5"/><path d="M3 4h2l2.5 11h11L21 7H6.5"/>', size: 22, color: HC.sky, stroke: 2.2),
                Positioned(top: -6, right: -6, child: Bump(
                  tick: _bump, peak: 1.6,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 20), height: 20, padding: const EdgeInsets.symmetric(horizontal: 4), alignment: Alignment.center,
                    decoration: BoxDecoration(color: HC.red2, borderRadius: BorderRadius.circular(10)),
                    child: Text(bn(count), style: hs(11, w: w8, color: Colors.white, h: 1)),
                  ),
                )),
              ]),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Row(children: [
                for (var i = 0; i < lines.length && i < 3; i++)
                  Transform.translate(
                    offset: Offset(-10.0 * i, 0),
                    child: Container(
                      width: 34, height: 34, padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(color: const Color(0xFFF1F4F9), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                      clipBehavior: Clip.antiAlias,
                      child: NetImage(ApiClient.asset(lines[i].p['image']), fit: BoxFit.contain,
                          fallback: Center(child: Text('${lines[i].p['name']}'.characters.first, style: hs(11, w: w8, color: HC.ink2)))),
                    ),
                  ),
                if (lines.length > 3)
                  Transform.translate(
                    offset: const Offset(-30, 0),
                    child: Container(
                      width: 34, height: 34, alignment: Alignment.center,
                      decoration: BoxDecoration(color: const Color(0xFFEEF1F6), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                      child: Text('+${bn(lines.length - 3)}', style: hs(12, w: w7, color: HC.muted)),
                    ),
                  ),
              ]),
            ),
            Container(
              height: 44, padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${tk(_sum)} · কার্ট', style: hs(14, w: w8, color: Colors.white, num: true)),
                const SizedBox(width: 3),
                const Svg('<path d="M9 5l7 7-7 7"/>', size: 16, color: Colors.white, stroke: 2.4),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// SR3খ — carton / loose pieces, rate per carton, O/C and the total (editable); the difference to the base
/// price is the SR's over (more) or commission (less).
class _ProductSheet extends StatefulWidget {
  const _ProductSheet({required this.line, required this.existing});
  final _Line line;
  final bool existing;
  @override
  State<_ProductSheet> createState() => _ProductSheetState();
}

class _ProductSheetState extends State<_ProductSheet> {
  int _ct = 0, _pc = 0;
  late final _rate = TextEditingController();
  late final _total = TextEditingController();
  final _totalFocus = FocusNode();
  bool _manual = false;

  _Line get l => widget.line;
  int get _pcs => _ct * l.qpu + _pc;
  double get _base => _pcs * l.rate;
  double get _totalVal => double.tryParse(_total.text) ?? 0;

  @override
  void initState() {
    super.initState();
    if (widget.existing) {
      _ct = l.pcs ~/ l.qpu;
      _pc = l.pcs % l.qpu;
      _total.text = _trim(l.total);
      _manual = (l.total - l.pcs * l.rate).abs() > 0.009;
    } else {
      if (l.qpu > 1) {
        _ct = 1;
      } else {
        _pc = 1;
      }
      _total.text = _trim(_base);
    }
    _syncRate();
    _totalFocus.addListener(() {
      if (_totalFocus.hasFocus) _total.selection = TextSelection(baseOffset: 0, extentOffset: _total.text.length);
      setState(() {});
    });
  }

  @override
  void dispose() {
    _rate.dispose();
    _total.dispose();
    _totalFocus.dispose();
    super.dispose();
  }

  /// rate shown per carton (or per piece when the product has no carton)
  void _syncRate() {
    final perPc = _pcs > 0 ? _totalVal / _pcs : l.rate;
    _rate.text = _trim(perPc * l.qpu);
  }

  void _onQty() {
    if (_manual && _pcs > 0) {
      final r = double.tryParse(_rate.text) ?? 0; // keep the agreed rate, scale the total
      _total.text = _trim(r / l.qpu * _pcs);
    } else {
      _total.text = _pcs == 0 ? '' : _trim(_base);
    }
    _syncRate();
    setState(() {});
  }

  void _onRate(String v) {
    final r = double.tryParse(v) ?? 0;
    _manual = true;
    _total.text = _pcs == 0 ? '' : _trim(r / l.qpu * _pcs);
    setState(() {});
  }

  void _onTotal(String v) {
    _manual = true;
    _syncRate();
    setState(() {});
  }

  void _save() {
    if (_pcs <= 0) {
      if (widget.existing) return Navigator.pop(context, _Line(l.p));
      toast(context, 'পরিমাণ দিন।', error: true);
      return;
    }
    if (_totalVal <= 0) {
      toast(context, 'মোট টাকা দিন।', error: true);
      return;
    }
    Navigator.pop(context, _Line(l.p, pcs: _pcs, total: _totalVal));
  }

  Widget _qb(String t, bool plus, VoidCallback onTap) => Semantics(
        button: true, label: plus ? 'বাড়ান' : 'কমান',
        child: Press(child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            width: 46, height: 46, alignment: Alignment.center,
            decoration: BoxDecoration(
              color: plus ? HC.sky : Colors.white, borderRadius: BorderRadius.circular(14),
              border: plus ? null : Border.all(color: const Color(0xFFDDE5F7), width: 1.5),
            ),
            child: Text(t, style: hs(22, w: w7, color: plus ? Colors.white : HC.sky, h: 1)),
          ),
        )),
      );

  Widget _qtyRow(String title, String sub, int value, void Function(int) set, VoidCallback inc) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        decoration: BoxDecoration(color: const Color(0xFFF6F8FC), borderRadius: BorderRadius.circular(18)),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: hs(16, w: w8)),
            Text(sub, style: hs(12, color: const Color(0xFF6B7486), num: true)),
          ])),
          _qb('−', false, () {
            set((value - 1).clamp(0, 1 << 30));
            _onQty();
          }),
          GestureDetector(
            onTap: () async {
              final v = await _askNumber(context, title, value);
              if (v != null && mounted) {
                set(v);
                _onQty();
              }
            },
            child: SizedBox(width: 52, child: Text(bn(value), textAlign: TextAlign.center, style: hs(24, w: w8, num: true))),
          ),
          _qb('+', true, () {
            inc();
            _onQty();
          }),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final p = l.p;
    final unit = l.unit;
    final oc = _totalVal - _base;
    final avail = int0(p['available_pcs']);
    final low = avail <= l.qpu * 2;
    final hasUnit = l.qpu > 1;
    final ocText = oc.abs() < .005 ? '৳0' : '${oc > 0 ? '+' : '−'}${tk(oc.abs())} ${oc > 0 ? 'ওভার' : 'কমিশন'}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _thumb(p, 72, 20, bg: const Color(0xFFEEF2FB)),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: hs(19, w: w8, h: 1.25)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            if (hasUnit) HChip('${bn(l.qpu)} পিস/$unit', bg: HC.bg, fg: HC.muted, size: 12),
            HChip(low ? 'স্টক কম · ${bn(avail < 0 ? 0 : avail)}' : 'স্টক ${bn(avail)}', bg: low ? HC.redSoft2 : HC.soft, fg: low ? HC.red2 : HC.sky, size: 12),
          ]),
        ])),
        GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(width: 40, height: 40, decoration: const BoxDecoration(color: HC.bg, shape: BoxShape.circle),
              child: const Center(child: Svg('<path d="M6 6l12 12M18 6L6 18"/>', size: 18, color: HC.ink, stroke: 2.2))),
        ),
      ]),
      const SizedBox(height: 16),
      if (hasUnit) ...[
        _qtyRow(unit, '1 = ${bn(l.qpu)} পিস', _ct, (v) => _ct = v, () => _ct++),
        const SizedBox(height: 8),
        _qtyRow('খোলা পিস', '$unit-এর বাইরে', _pc, (v) {
          _ct += v ~/ l.qpu;
          _pc = v % l.qpu;
        }, () {
          if (_pc + 1 >= l.qpu) {
            _ct++;
            _pc = 0;
          } else {
            _pc++;
          }
        }),
      ] else
        _qtyRow('পিস', 'খুচরা', _pc, (v) => _pc = v, () => _pc++),
      if (_pcs > avail && avail >= 0)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text('${bn(_pcs)} পিস — স্টকের চেয়ে বেশি!', style: hs(12.5, w: w6, color: HC.red))),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE6EBF4), width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(hasUnit ? 'প্রতি $unit দর' : 'প্রতি পিস দর', style: hs(14, color: HC.muted))),
            Container(
              width: 140, height: 42, padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: const Color(0xFFF6F8FC), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Text('৳', style: hs(16, w: w8, color: HC.sky)),
                Expanded(child: TextField(
                  controller: _rate, onChanged: _onRate, textAlign: TextAlign.right,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  style: hs(17, w: w7, num: true),
                  decoration: const InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, isDense: true, filled: false, contentPadding: EdgeInsets.zero),
                )),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text('ওভার / কমিশন', style: hs(14, color: HC.muted))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
              decoration: BoxDecoration(color: oc > .005 ? HC.greenSoft : (oc < -.005 ? HC.redSoft2 : HC.bg), borderRadius: BorderRadius.circular(999)),
              child: Text(ocText, style: hs(13, w: w7, color: oc > .005 ? HC.green : (oc < -.005 ? HC.red2 : const Color(0xFF6B7486)), num: true)),
            ),
          ]),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFEEF1F6)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text.rich(TextSpan(style: hs(15, w: w6), children: [
              const TextSpan(text: 'মোট টাকা '),
              TextSpan(text: '(${bn(_pcs)} পিস)', style: hs(12, w: w5, color: const Color(0xFF6B7486), num: true)),
            ]))),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 170, height: 48, padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _totalFocus.hasFocus ? HC.soft : Colors.transparent, borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _totalFocus.hasFocus ? HC.sky : Colors.transparent, width: 1.5),
              ),
              child: Row(children: [
                Text('৳', style: hs(24, w: w8, color: HC.sky)),
                Expanded(child: TextField(
                  controller: _total, focusNode: _totalFocus, onChanged: _onTotal, textAlign: TextAlign.right,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
                  style: hs(26, w: w8, color: HC.sky, num: true),
                  decoration: const InputDecoration(border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, isDense: true, filled: false, contentPadding: EdgeInsets.zero),
                )),
              ]),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 16),
      Row(children: [
        SizedBox(
          width: 100,
          child: widget.existing
              ? HBtn('সরান', kind: HBtnKind.danger, height: 58, radius: 18, onTap: () => Navigator.pop(context, _Line(l.p)))
              : HBtn('বাতিল', kind: HBtnKind.white, height: 58, radius: 18, onTap: () => Navigator.pop(context)),
        ),
        const SizedBox(width: 10),
        Expanded(child: HBtn('${widget.existing ? 'আপডেট' : 'অর্ডারে যোগ'} · ${tk(_totalVal)}', kind: HBtnKind.sky, height: 58, radius: 18, fontSize: 16, onTap: _save)),
      ]),
    ]);
  }
}

/// Cart: lines with − / + (one piece), total, "অর্ডার পাঠান →" (and cancel for a saved order).
class _CartSheet extends StatefulWidget {
  const _CartSheet({required this.lines, required this.editing, required this.onChange});
  final List<_Line> lines;
  final bool editing;
  final ValueChanged<_Line> onChange;
  @override
  State<_CartSheet> createState() => _CartSheetState();
}

class _CartSheetState extends State<_CartSheet> {
  late final List<_Line> _lines = [for (final l in widget.lines) l.copy()];

  void _step(_Line l, int d) {
    final per = l.perPc;
    l.pcs = (l.pcs + d).clamp(0, 1 << 30);
    l.total = per * l.pcs;
    widget.onChange(l.copy());
    setState(() {
      if (l.pcs == 0) _lines.remove(l);
    });
    if (_lines.isEmpty) Navigator.pop(context);
  }

  Widget _btn(String t, bool plus, VoidCallback onTap) => Press(child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          width: 32, height: 32, alignment: Alignment.center,
          decoration: BoxDecoration(color: plus ? HC.sky : HC.soft, borderRadius: BorderRadius.circular(10)),
          child: Text(t, style: hs(18, w: w7, color: plus ? Colors.white : HC.sky, h: 1)),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final sum = _lines.fold<double>(0, (a, l) => a + l.total);
    final pcs = _lines.fold<int>(0, (a, l) => a + l.pcs);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(child: Text('কার্ট', style: hs(22, w: w8))),
        Text('${bn(_lines.length)}টি পণ্য · ${bn(pcs)} পিস', style: hs(13, color: HC.muted, num: true)),
      ]),
      const SizedBox(height: 14),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: SingleChildScrollView(
          child: Column(children: [
            for (final l in _lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${l.p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w8)),
                    Text('${l.qty} · ${tk(l.total)}', style: hs(12.5, color: HC.muted, num: true)),
                  ])),
                  _btn('−', false, () => _step(l, -1)),
                  SizedBox(width: 40, child: Text(bn(l.pcs), textAlign: TextAlign.center, style: hs(15, w: w8, num: true))),
                  _btn('+', true, () => _step(l, 1)),
                ]),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      const Divider(height: 1, color: Color(0xFFEEF1F5)),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: Text('মোট', style: hs(15))),
        Text(tk(sum), style: hs(28, w: w8, num: true)),
      ]),
      const SizedBox(height: 14),
      HBtn(widget.editing ? 'অর্ডার আপডেট করুন →' : 'অর্ডার পাঠান →', kind: HBtnKind.sky, height: 58, radius: 18, fontSize: 17, onTap: () => Navigator.pop(context, 'send')),
      if (widget.editing) ...[
        gap8,
        HBtn('অর্ডারটি বাতিল করুন', kind: HBtnKind.danger, height: 48, onTap: () => Navigator.pop(context, 'cancel')),
      ],
    ]);
  }
}

/// "পাঠানো হচ্ছে…" (plane) while the order is saved, then "সফল হয়েছে!" with the memo, a hidden O/C row and
/// "দোকানে পাঠান". Pops true once closed after a save, null when saving failed.
class _SendSheet extends StatefulWidget {
  const _SendSheet({required this.shop, required this.lines, required this.sr, required this.send, required this.onSaved});
  final Map<String, dynamic> shop;
  final List<_Line> lines;
  final String sr;
  final Future<WriteResult> Function() send;
  final ValueChanged<Map<String, dynamic>?> onSaved;
  @override
  State<_SendSheet> createState() => _SendSheetState();
}

class _SendSheetState extends State<_SendSheet> {
  bool _done = false, _queued = false, _showOc = false;
  Map<String, dynamic>? _order;
  final _at = DateTime.now();

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final results = await Future.wait([widget.send(), Future.delayed(const Duration(milliseconds: 1600))]);
      final r = results.first as WriteResult;
      if (!mounted) return;
      if (!r.queued) {
        final warnings = (r.data['warnings'] as List?)?.map((e) => '$e').toList() ?? [];
        if (warnings.isNotEmpty) toast(context, warnings.join('\n'));
        if (r.data['order'] is Map) _order = Map<String, dynamic>.from(r.data['order'] as Map);
      }
      widget.onSaved(_order);
      HapticFeedback.mediumImpact();
      setState(() {
        _queued = r.queued;
        _done = true;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, e.message, error: true);
    } catch (_) {
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'কিছু একটা সমস্যা হয়েছে। আবার চেষ্টা করুন।', error: true);
    }
  }

  List<MemoRow> get _rows => [
        for (final l in widget.lines) MemoRow(name: '${l.p['name']}', qty: l.qty, pcs: l.pcs, rate: l.perPc, total: l.total),
      ];

  void _share() {
    final phone = '${widget.shop['phone'] ?? ''}';
    showMemoShare(context, shop: '${widget.shop['name']}', phone: phone,
        message: memoMessage(code: '${_order?['code'] ?? ''}', at: _at, shop: '${widget.shop['name']}', phone: phone, sr: widget.sr, rows: _rows));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final total = widget.lines.fold<double>(0, (a, l) => a + l.total);
    return PopScope(
      canPop: _done,
      child: Container(
        margin: EdgeInsets.fromLTRB(10, 0, 10, 10 + bottom),
        constraints: BoxConstraints(minHeight: 340, maxHeight: MediaQuery.of(context).size.height * .88),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(34), bottom: Radius.circular(40))),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 300),
          curve: kEase,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Stack(alignment: Alignment.center, children: [
                Container(width: 44, height: 5, decoration: BoxDecoration(color: const Color(0xFFE1E6EF), borderRadius: BorderRadius.circular(3))),
                if (_done)
                  Align(alignment: Alignment.centerRight, child: GestureDetector(
                    onTap: () => Navigator.pop(context, true),
                    child: Container(width: 40, height: 40, decoration: const BoxDecoration(color: HC.bg, shape: BoxShape.circle),
                        child: const Center(child: Svg('<path d="M6 6l12 12M18 6L6 18"/>', size: 18, color: HC.ink, stroke: 2.2))),
                  )),
              ]),
              if (!_done) ...[
                const SizedBox(height: 20),
                const PlaneFly(),
                const SizedBox(height: 8),
                Text('পাঠানো হচ্ছে…', style: hs(20, w: w8)),
                const SizedBox(height: 8),
                Text('${widget.shop['name']}-এর মেমো পাঠানো হচ্ছে', textAlign: TextAlign.center, style: hs(14, color: HC.muted)),
                const SizedBox(height: 40),
              ] else ..._success(total),
            ]),
          ),
        ),
      ),
    );
  }

  List<Widget> _success(double total) {
    final over = widget.lines.fold<double>(0, (a, l) => a + (l.oc > 0 ? l.oc : 0));
    final comm = widget.lines.fold<double>(0, (a, l) => a + (l.oc < 0 ? l.oc : 0));
    final net = over + comm;
    final code = _order?['code'];
    final sub = hs(12, color: HC.muted, num: true);
    Widget cols(List<String> c, TextStyle s, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(children: [
            Expanded(child: Text(c[0], maxLines: 1, overflow: TextOverflow.ellipsis, style: s)),
            SizedBox(width: 92, child: Text(c[1], textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: s)),
            SizedBox(width: 48, child: Text(c[2], textAlign: TextAlign.right, style: s)),
            SizedBox(width: 62, child: Text(c[3], textAlign: TextAlign.right, style: bold ? s.copyWith(fontWeight: w6) : s)),
          ]),
        );
    return [
      const SizedBox(height: 6),
      const SuccessBadge(),
      const SizedBox(height: 8),
      Text(_queued ? 'ফোনে সংরক্ষিত হয়েছে' : 'সফল হয়েছে!', style: hs(22, w: w8)),
      const SizedBox(height: 6),
      Text(_queued ? 'ইন্টারনেট এলে ${tk(total)} এর মেমো পার্টনারের কাছে যাবে' : '${tk(total)} এর মেমো পাঠানো হয়েছে', textAlign: TextAlign.center, style: hs(14, color: HC.muted, num: true)),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: const Color(0xFFFCFCFD), borderRadius: BorderRadius.circular(18), border: Border.all(color: HC.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('${widget.shop['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: hs(15, w: w8))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: HC.ink, width: 1.5)),
              child: Text('অর্ডার মেমো', style: hs(11.5, w: w7)),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('${code == null ? 'মেমো' : 'মেমো #${bn(code)}'} · ${dateBn(ymd(_at))}', style: sub)),
            if (widget.sr.isNotEmpty) Flexible(child: Text('SR ${widget.sr}', maxLines: 1, overflow: TextOverflow.ellipsis, style: sub)),
          ]),
          const SizedBox(height: 8),
          const HDashed(color: Color(0xFFCBD3E1)),
          const SizedBox(height: 8),
          cols(['পণ্য', 'পরিমাণ', 'দর/পিস', 'টাকা'], hs(12, color: HC.muted)),
          for (final l in widget.lines) cols(['${l.p['name']}', l.qty, tk(l.perPc), tk(l.total)], hs(12.5, num: true), bold: true),
          const SizedBox(height: 6),
          Container(height: 1.5, color: HC.ink),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('মোট', style: hs(14, w: w8))),
            Text(tk(total), style: hs(22, w: w8, num: true)),
          ]),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: _showOc
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      Expanded(child: Text('ওভার / কমিশন', style: hs(13, color: HC.muted))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(color: net > .005 ? HC.greenSoft : (net < -.005 ? HC.redSoft2 : HC.bg), borderRadius: BorderRadius.circular(999)),
                        child: Text(net.abs() < .005 ? '৳0' : '${sMoney(net)} ${net > 0 ? 'ওভার' : 'কমিশন'}',
                            style: hs(12.5, w: w7, color: net > .005 ? HC.green : (net < -.005 ? HC.red2 : const Color(0xFF6B7486)), num: true)),
                      ),
                    ]),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: 8),
          Center(
            child: GestureDetector(
              onTap: () => setState(() => _showOc = !_showOc),
              child: Container(
                height: 30, padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: const Color(0xFFF1F4F9), borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_showOc ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 14, color: HC.muted),
                  const SizedBox(width: 6),
                  Text(_showOc ? 'ওভার/কমিশন লুকান' : 'ওভার/কমিশন দেখুন', style: hs(12, w: w6, color: HC.muted)),
                ]),
              ),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      HBtn('দোকানে পাঠান', kind: HBtnKind.dark, icon: '<path d="M4 12v7a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1v-7M12 3v12M7 8l5-5 5 5"/>', onTap: _share),
    ];
  }
}
