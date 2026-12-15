import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';

import 'api.dart';
import 'realtime.dart';

/// Instant Talk — the app side of live voice. When an admin opens a listen session, their offer arrives on
/// this device's realtime channel (`rtc` event); the app turns on the microphone and streams it back over
/// WebRTC. The worker is told: a banner shows while the admin is connected (consent is part of the policy —
/// nothing here is silent). Audio goes device-to-device (or through TURN), never through our servers.
///
/// Listen-only for now: the app only sends its microphone; it does not play the admin's voice yet.
class Voice extends ChangeNotifier {
  Voice._();
  static final Voice instance = Voice._();

  RTCPeerConnection? _pc;
  MediaStream? _mic;
  String? _call; // the active call id
  final List<RTCIceCandidate> _pending = [];

  /// True while an admin is connected and the mic is live (drives the on-screen banner).
  bool get listening => _call != null;

  List<Map<String, dynamic>>? _ice; // cached ICE servers

  /// Called by [Realtime] for every `rtc` event on this device's channel.
  Future<void> onSignal(Map<String, dynamic> d) async {
    final kind = '${d['kind'] ?? ''}';
    final from = (d['from'] as num?)?.toInt() ?? 0;
    final call = '${d['call'] ?? ''}';

    switch (kind) {
      case 'ping': // presence: tell the admin this phone is reachable
        await _send(from, '', 'pong');
        return;
      case 'offer':
        await _answer(from, call, d['sdp']);
        return;
      case 'ice':
        await _addIce(call, d['candidate']);
        return;
      case 'hangup':
        if (call == _call) await _close();
        return;
    }
  }

  Future<List<Map<String, dynamic>>> _iceServers() async {
    if (_ice != null) return _ice!;
    try {
      final r = await ApiClient.get('/rtc/config');
      _ice = (r['ice'] as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ??
          [const {'urls': 'stun:stun.l.google.com:19302'}];
    } catch (_) {
      _ice = [const {'urls': 'stun:stun.l.google.com:19302'}];
    }
    return _ice!;
  }

  Future<void> _answer(int admin, String call, Object? sdp) async {
    if (sdp is! Map) return;
    await _close(); // one call at a time

    if (!await Permission.microphone.request().isGranted) {
      await _send(admin, call, 'hangup'); // can't talk without the mic
      return;
    }

    _call = call;
    _pending.clear();
    notifyListeners(); // banner up

    try {
      final pc = await createPeerConnection({'iceServers': await _iceServers(), 'sdpSemantics': 'unified-plan'});
      _pc = pc;
      _mic = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
      for (final t in _mic!.getTracks()) {
        await pc.addTrack(t, _mic!);
      }
      pc.onIceCandidate = (c) {
        if (c.candidate != null) _send(admin, call, 'ice', candidate: c.toMap());
      };
      pc.onConnectionState = (s) {
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateClosed ||
            s == RTCPeerConnectionState.RTCPeerConnectionStateFailed ||
            s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
          if (_call == call) _close();
        }
      };

      await pc.setRemoteDescription(RTCSessionDescription('${sdp['sdp']}', '${sdp['type']}'));
      for (final c in _pending) {
        await pc.addCandidate(c);
      }
      _pending.clear();

      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);
      await _send(admin, call, 'answer', sdp: {'sdp': answer.sdp, 'type': answer.type});
    } catch (e) {
      if (kDebugMode) debugPrint('voice: $e');
      await _close();
    }
  }

  Future<void> _addIce(String call, Object? c) async {
    if (call != _call || c is! Map) return;
    final cand = RTCIceCandidate('${c['candidate']}', c['sdpMid'] as String?, (c['sdpMLineIndex'] as num?)?.toInt());
    if (_pc != null && (await _pc!.getRemoteDescription()) != null) {
      await _pc!.addCandidate(cand);
    } else {
      _pending.add(cand);
    }
  }

  Future<void> _send(int admin, String call, String kind, {Object? sdp, Object? candidate}) async {
    try {
      await ApiClient.send('POST', '/rtc/signal', body: {
        'to': admin,
        'call': call,
        'kind': kind,
        if (sdp != null) 'sdp': sdp,
        if (candidate != null) 'candidate': candidate,
      });
    } catch (_) {/* best effort; the admin re-rings if signaling drops */}
  }

  /// Hang up and release the mic. Called on hangup, failure, or logout.
  Future<void> hangUp() => _close();

  Future<void> _close() async {
    final had = _call != null;
    _call = null;
    _pending.clear();
    try {
      await _mic?.dispose();
    } catch (_) {}
    _mic = null;
    try {
      await _pc?.close();
    } catch (_) {}
    _pc = null;
    if (had) notifyListeners(); // banner down
  }
}
