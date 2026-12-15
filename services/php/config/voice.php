<?php

declare(strict_types=1);

/**
 * Instant Talk (admin <-> app live voice) — WebRTC ICE servers.
 *
 * STUN alone lets two devices find each other on friendly networks; mobile carriers usually need a TURN
 * relay. Set the TURN values in .env once a coturn server is running:
 *   VOICE_TURN_URL=turn:your-vps-ip:3478
 *   VOICE_TURN_USER=happy
 *   VOICE_TURN_PASS=secret
 * Without TURN the feature still works on the same Wi-Fi / LAN for testing.
 */

$ice = [
    ['urls' => (string) env('VOICE_STUN_URL', 'stun:stun.l.google.com:19302')],
];

$turnUrl = (string) env('VOICE_TURN_URL', '');
if ($turnUrl !== '') {
    $ice[] = [
        'urls' => $turnUrl,
        'username' => (string) env('VOICE_TURN_USER', ''),
        'credential' => (string) env('VOICE_TURN_PASS', ''),
    ];
}

return [
    'ice' => $ice,
    // How long (seconds) the app shows its "admin connected" banner with no new signal before it hangs up.
    'idle_timeout' => (int) env('VOICE_IDLE_TIMEOUT', 40),
];
