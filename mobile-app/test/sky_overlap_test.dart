import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_bangladesh/sr/order_editor.dart';

import 'fakes.dart';

/// The product grid must start below the blue sky, not under it.
void main() {
  for (final top in [0.0, 24.0, 48.0]) {
    testWidgets('order page: products below the sky (status bar $top)', (t) async {
      await setupEnv();
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = 3;
      t.view.padding = FakeViewPadding(top: top * 3);
      addTearDown(t.view.reset);
      final onError = FlutterError.onError;
      FlutterError.onError = (d) => d.exception.toString().contains('overflowed') ? null : onError?.call(d); // test font is wider than Noto
      addTearDown(() => FlutterError.onError = onError);
      Map<String, dynamic> p(int id, String name) => {'id': '$id', 'name': name, 'unit_type': 'Pcs', 'qty_per_unit': 1, 'unit_price': 105, 'pc_price': 105, 'available_pcs': 44, 'image': null, 'tint': 'blue', 'code': 'OL', 'category': null};
      await t.pumpWidget(MaterialApp(home: OrderEditorPage(shop: const {'id': '1', 'name': 'zuper'}, products: [p(1, 'oil 1L'), p(2, 'Oil 5L')])));
      await t.pump();
      final skyBottom = 128 + top; // SkyBox(height: 128) paints down to height + status bar
      final cardTop = t.getTopLeft(find.text('oil 1L')).dy - 84 - 8 - 8; // name sits under the 84px picture + paddings
      expect(cardTop, greaterThanOrEqualTo(skyBottom), reason: 'card top $cardTop is under the sky (ends $skyBottom)');
    });
  }
}
