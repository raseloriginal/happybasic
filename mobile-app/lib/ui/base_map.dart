import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import 'pwa_kit.dart';

/// Street map background: Google Maps raster tiles (roadmap, Bengali labels).
/// Used by every map in the app — DSR delivery, SR order / shop, partner memo.
/// `lyrs=m` = roadmap; `hl=bn&gl=BD` = Bengali place names for Bangladesh.
class BaseMapLayer extends StatelessWidget {
  const BaseMapLayer({super.key});

  @override
  Widget build(BuildContext context) => TileLayer(
        urlTemplate: 'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}&hl=bn&gl=BD',
        subdomains: const ['0', '1', '2', '3'],
        userAgentPackageName: 'com.happybangladesh.happy_bangladesh',
        maxNativeZoom: 20,
        tileProvider: NetworkTileProvider(),
      );
}

class MapCredit extends StatelessWidget {
  const MapCredit({super.key, this.bottom = 4});
  final double bottom;
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomLeft,
        child: Container(
          margin: EdgeInsets.only(left: 4, bottom: bottom),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          color: const Color(0xB3FFFFFF),
          child: Text('Google Maps', style: ts(9, color: const Color(0xFF4B5563))),
        ),
      );
}
