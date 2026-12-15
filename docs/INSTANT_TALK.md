# Instant Talk — admin live voice (listen phase)

Admin page **`/admin/instant-talk`** lists every active partner / SR / DSR. The admin clicks the mic on a
person → that person's app turns on the microphone and streams it live to the admin. The worker always sees a
red banner ("অ্যাডমিন লাইভ শুনছে") and the OS mic indicator — nothing is silent; this is a stated staff policy.

**Listen-only for now:** audio goes app → admin. Two-way talk + mute is the next phase.

## How it works

WebRTC. The admin is the receiver and makes the offer; the app answers with its mic. Only the *signaling*
(offer / answer / ICE) goes through our servers — the audio itself is device-to-device, or through a TURN relay.

Signaling rides on the existing realtime channels (no new socket server):

```
admin  --POST /admin/instant-talk/signal-->  PHP  --publish user:<workerUserId>-->  Node SSE  -->  app (/rt/app, event: rtc)
app    --POST /api/v1/rtc/signal----------->  PHP  --publish admin:<adminUserId>-->  Node SSE  -->  admin (/rt/admin, event: rtc)
```

`rtc` event payload: `{ from, call, kind, sdp?, candidate? }`, `kind ∈ offer|answer|ice|hangup|ping|pong`.
`call` is a per-session id so stale messages are ignored. `ping/pong` is presence (who's online).

## Pieces

| Where | File |
|---|---|
| Node | `services/node/src/realtime.mjs`, `server.mjs` — new `/rt/admin` stream |
| PHP admin | `app/Controllers/Admin/InstantTalkController.php` (`index`, `channels`, `signal`), route in `routes/admin.php` |
| PHP app | `app/Controllers/Api/RtcController.php` (`config`, `signal`), route in `routes/api.php` |
| Config | `config/voice.php` — ICE servers (STUN + optional TURN from `.env`) |
| Admin UI | `app/Views/admin/instant-talk.php`, `public/assets/admin/js/pages/instant-talk.js`, CSS in `admin.css` |
| App | `mobile-app/lib/core/voice.dart`, hooked in `core/realtime.dart`; banner in `main.dart`; `flutter_webrtc` dep; `RECORD_AUDIO` + `FOREGROUND_SERVICE_MICROPHONE` in the Android manifest |

## Before it works for real

1. **TURN server** — STUN alone connects only on friendly / same networks. On mobile carriers a TURN relay
   (`coturn`) is needed. Set `VOICE_TURN_URL`, `VOICE_TURN_USER`, `VOICE_TURN_PASS` in `.env`.
2. **`/rt/admin` must be proxied to Node**, same as `/rt/app` and `/rt/partner` already are in production.
3. **Rebuild the APK** — `flutter_webrtc` is native; the live app must be rebuilt and reinstalled.
4. **Android only** when the app is in the background (a running foreground service keeps it alive). On iPhone
   the app must be open.

## Limits (phase 1)

- One call at a time per admin.
- No recording / history yet.
- Presence shows green only after a ping round-trip; a phone with the app closed stays grey.
