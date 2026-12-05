import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/tracker.dart';
import '../ui/common.dart';
import '../ui/hkit.dart';
import '../ui/pwa_kit.dart';

/// A Bangladeshi mobile number in any format (01…, +880…, 880…) as 01XXXXXXXXX, or null when it is not one.
String? bdPhone(String? v) {
  var d = (v ?? '').replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('880')) {
    d = '0${d.substring(3)}';
  } else if (d.length == 10 && d.startsWith('1')) {
    d = '0$d';
  }
  return RegExp(r'^01[3-9]\d{8}$').hasMatch(d) ? d : null;
}

/// "এই দোকানের নম্বর ঠিক নেই": asked before a product is added to a shop whose phone is wrong.
/// Returns true when the SR chose to fix it now.
Future<bool> showPhoneWarning(BuildContext context, Map<String, dynamic> shop) async {
  final phone = '${shop['phone'] ?? ''}'.trim();
  final r = await showHSheet<bool>(context, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 6),
        Center(child: Container(
          width: 64, height: 64, alignment: Alignment.center,
          decoration: const BoxDecoration(color: HC.redSoft2, shape: BoxShape.circle),
          child: const Svg('<path d="M12 4 2.5 20h19z"/><path d="M12 10v4M12 17h.01"/>', size: 30, color: HC.red2, stroke: 2.2),
        )),
        const SizedBox(height: 14),
        Text('এই দোকানের নম্বর ঠিক নেই', textAlign: TextAlign.center, style: hs(19, w: w8)),
        const SizedBox(height: 6),
        Text(phone.isEmpty ? '${shop['name']}-এর কোনো মোবাইল নম্বর দেওয়া নেই।' : '${shop['name']} · ${bn(phone)} — এটি সঠিক বাংলাদেশি মোবাইল নম্বর নয়।',
            textAlign: TextAlign.center, style: hs(14, color: HC.muted)),
        const SizedBox(height: 4),
        Text('অর্ডার নিতে আগে দোকানের নম্বর ঠিক করুন।', textAlign: TextAlign.center, style: hs(14, w: w6, color: HC.ink)),
        const SizedBox(height: 20),
        Row(children: [
          SizedBox(width: 100, child: HBtn('পরে', kind: HBtnKind.white, height: 56, radius: 18, onTap: () => Navigator.pop(ctx, false))),
          const SizedBox(width: 10),
          Expanded(child: HBtn('নম্বর ঠিক করুন', kind: HBtnKind.sky, height: 56, radius: 18, icon: _icPen, onTap: () => Navigator.pop(ctx, true))),
        ]),
      ]));
  return r == true;
}

const _icPen = '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13 7l4 4"/>';

/// Opens the shop editor; returns the saved shop (as the server sends it) or null.
Future<Map<String, dynamic>?> showShopEdit(BuildContext context, Map<String, dynamic> shop) =>
    showHSheet<Map<String, dynamic>>(context, builder: (_) => _ShopEdit(shop: shop));

/// "দোকানের তথ্য": photo, shop name, owner, mobile, address and location — all editable.
class _ShopEdit extends StatefulWidget {
  const _ShopEdit({required this.shop});
  final Map<String, dynamic> shop;
  @override
  State<_ShopEdit> createState() => _ShopEditState();
}

class _ShopEditState extends State<_ShopEdit> {
  late final _name = TextEditingController(text: '${widget.shop['name'] ?? ''}');
  late final _owner = TextEditingController(text: '${widget.shop['owner_name'] ?? ''}');
  late final _phone = TextEditingController(text: bdPhone('${widget.shop['phone']}') ?? '${widget.shop['phone'] ?? ''}'.trim());
  late final _address = TextEditingController(text: '${widget.shop['address'] ?? ''}');
  late double _lat = num0(widget.shop['lat']), _lng = num0(widget.shop['lng']);
  Uint8List? _photo;
  bool _locating = false, _moved = false, _tried = false;

  @override
  void dispose() {
    _name.dispose();
    _owner.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource src) async {
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1000, imageQuality: 85);
    if (x == null) return;
    final b = await x.readAsBytes();
    if (mounted) setState(() => _photo = b);
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    final p = await Tracker.currentOnce();
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (p != null) {
        _lat = p.latitude;
        _lng = p.longitude;
        _moved = true;
      }
    });
    if (p == null) toast(context, Tracker.instance.problem ?? 'লোকেশন পাওয়া যায়নি।', error: true);
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    final phone = bdPhone(_phone.text);
    if (_name.text.trim().isEmpty || _address.text.trim().isEmpty || phone == null) return;
    if (_lat == 0 && _lng == 0) {
      toast(context, 'দোকানের লোকেশন নিন।', error: true);
      return;
    }
    final r = await busy(context, () => ApiClient.form('/sr/retailers/${widget.shop['id']}', {
          'name': _name.text.trim(),
          'owner_name': _owner.text.trim(),
          'phone': phone,
          'address': _address.text.trim(),
          'lat': '$_lat',
          'lng': '$_lng',
        }, fileField: _photo == null ? null : 'photo', bytes: _photo));
    if (r == null || !mounted) return;
    toast(context, (r['message'] ?? 'সংরক্ষিত হয়েছে।').toString());
    Navigator.pop(context, Map<String, dynamic>.from((r['retailer'] ?? {}) as Map));
  }

  Widget _field(String label, TextEditingController c, {TextInputType? type, String? error, String? hint}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: hs(13, w: w7, color: HC.ink2)),
        const SizedBox(height: 6),
        TextField(
          controller: c, keyboardType: type, onChanged: (_) => setState(() {}),
          style: hs(15, w: w6, num: type == TextInputType.phone),
          decoration: InputDecoration(
            hintText: hint, hintStyle: hs(14, color: HC.faint),
            isDense: true, filled: true, fillColor: const Color(0xFFF6F8FC), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: error == null ? BorderSide.none : const BorderSide(color: HC.red2, width: 1.5)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: error == null ? HC.sky : HC.red2, width: 1.5)),
          ),
        ),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 5), child: Text(error, style: hs(12, w: w6, color: HC.red2))),
      ]);

  Widget _photoBtn(String label, IconData icon, ImageSource src) => Expanded(
        child: GestureDetector(
          onTap: () => _pick(src),
          child: Container(
            height: 40, alignment: Alignment.center,
            decoration: BoxDecoration(color: HC.soft, borderRadius: BorderRadius.circular(12)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: HC.sky),
              const SizedBox(width: 6),
              Text(label, style: hs(13, w: w7, color: HC.sky)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final current = ApiClient.asset(widget.shop['photo']);
    final phoneTyped = _phone.text.trim();
    final phoneErr = !_tried && phoneTyped.isEmpty
        ? null
        : (bdPhone(phoneTyped) == null ? 'সঠিক বাংলাদেশি মোবাইল নম্বর দিন (01 দিয়ে শুরু, 11 সংখ্যা)' : null);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('দোকানের তথ্য', style: hs(19, w: w8)),
          Text('সব কিছু ঠিক করে সংরক্ষণ করুন', style: hs(12.5, color: HC.muted)),
        ])),
        GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(width: 40, height: 40, decoration: const BoxDecoration(color: HC.bg, shape: BoxShape.circle),
              child: const Center(child: Svg('<path d="M6 6l12 12M18 6L6 18"/>', size: 18, color: HC.ink, stroke: 2.2))),
        ),
      ]),
      const SizedBox(height: 16),
      Row(children: [
        Container(
          width: 84, height: 84,
          decoration: BoxDecoration(color: const Color(0xFFEEF2FB), borderRadius: BorderRadius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: _photo != null
              ? Image.memory(_photo!, fit: BoxFit.cover)
              : (current != null
                  ? NetImage(current, fit: BoxFit.cover)
                  : Center(child: Text(_name.text.trim().isEmpty ? '•' : _name.text.trim().characters.first, style: hs(30, w: w8, color: HC.sky)))),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('দোকানের ছবি', style: hs(13, w: w7, color: HC.ink2)),
          const SizedBox(height: 8),
          Row(children: [
            _photoBtn('ছবি তুলুন', Icons.photo_camera_rounded, ImageSource.camera),
            const SizedBox(width: 8),
            _photoBtn('গ্যালারি', Icons.photo_library_rounded, ImageSource.gallery),
          ]),
        ])),
      ]),
      const SizedBox(height: 16),
      _field('দোকানের নাম', _name, error: _tried && _name.text.trim().isEmpty ? 'দোকানের নাম দিন' : null),
      const SizedBox(height: 12),
      _field('মালিকের নাম', _owner, hint: 'যেমন: এনামুল হক'),
      const SizedBox(height: 12),
      _field('মোবাইল নম্বর', _phone, type: TextInputType.phone, hint: '01XXXXXXXXX', error: phoneErr),
      const SizedBox(height: 12),
      _field('ঠিকানা', _address, error: _tried && _address.text.trim().isEmpty ? 'ঠিকানা দিন' : null),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFE6EBF4), width: 1.5)),
        child: Row(children: [
          Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: _moved ? HC.greenSoft : HC.soft, borderRadius: BorderRadius.circular(12)),
              child: Icon(_moved ? Icons.check_rounded : Icons.location_on_rounded, size: 20, color: _moved ? HC.green : HC.sky)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_moved ? 'নতুন লোকেশন নেওয়া হয়েছে' : 'দোকানের লোকেশন', style: hs(14, w: w7)),
            Text(_lat == 0 && _lng == 0 ? 'লোকেশন নেই' : '${_lat.toStringAsFixed(5)}, ${_lng.toStringAsFixed(5)}', style: hs(12, color: HC.muted, num: true)),
          ])),
          HBtn(_locating ? 'খুঁজছি…' : 'এখানকার লোকেশন', kind: HBtnKind.line, expand: false, height: 40, radius: 12, fontSize: 13, onTap: _locating ? null : _locate),
        ]),
      ),
      const SizedBox(height: 18),
      HBtn('সংরক্ষণ করুন', kind: HBtnKind.sky, height: 58, radius: 18, fontSize: 16, onTap: _save),
    ]);
  }
}
