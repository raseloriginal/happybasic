<?php

declare(strict_types=1);

namespace App\Support;

use App\Models\ActivityLog;
use App\Models\UserSession;
use Core\Database;
use Core\Request;
use Core\Session;

/**
 * Phone + password sign-in for the partner and SR panels.
 *
 * Each panel keeps its own tracked session token (independent of Core\Auth and of
 * the admin console), so an admin, a partner and an SR can be signed in side by side.
 */
final class PanelAuth
{
    private const MAX_FAILED = 5;
    /** Everyone (SR / DSR / shop) can open their app account with this PIN; the password keeps working too. */
    public const DEFAULT_PIN = '1234';
    private const LOCK_MINUTES = 15;

    /** @var array<string, array<string, mixed>> resolved user per panel for this request */
    private static array $users = [];

    public static function tokenKey(string $panel): string
    {
        return "panel_{$panel}_token";
    }

    private static function rememberKey(string $panel): string
    {
        return "panel_{$panel}_remember";
    }

    private static function cookie(string $panel): string
    {
        return "hb_{$panel}_remember";
    }

    /**
     * Verifies phone + password for a role and starts the panel session.
     *
     * @return array<string, mixed> the user row
     */
    public static function attempt(Request $request, string $panel, string $role, string $phoneInput, string $password, bool $remember): array
    {
        $user = self::verify($request, $panel, $role, $phoneInput, $password);

        $ip = $request->ip();
        Session::regenerate();
        $token = UserSession::start((int) $user['id'], $remember, $ip, (string) $request->header('User-Agent', ''));
        Session::set(self::tokenKey($panel), $token);
        Session::set(self::rememberKey($panel), $remember);

        if ($remember) {
            setcookie(self::cookie($panel), $token, [
                'expires' => time() + UserSession::REMEMBER_DAYS * 86400,
                'path' => '/',
                'secure' => $request->header('X-Forwarded-Proto') === 'https' || !empty($_SERVER['HTTPS']),
                'httponly' => true,
                'samesite' => 'Lax',
            ]);
        }

        ActivityLog::record('Login', 'Auth', "Signed in to {$panel} panel", (int) $user['id']);
        unset($user['password']);

        return $user;
    }

    /**
     * Mobile app sign-in: one phone + password for every role. The role is whatever the account has
     * (SR, DSR, retailer or partner), so the app opens the matching panel. Returns a bearer token, no cookie/session.
     *
     * @return array{user: array<string, mixed>, token: string}
     */
    public static function attemptApp(Request $request, string $phoneInput, string $password): array
    {
        $ip = $request->ip();
        if (ActivityLog::recentFailedLogins($ip, self::LOCK_MINUTES) >= self::MAX_FAILED) {
            throw new HttpError('অনেকবার ভুল চেষ্টা হয়েছে। ' . self::LOCK_MINUTES . ' মিনিট পর আবার চেষ্টা করুন।', 429);
        }

        $db = Database::getInstance();
        $user = null;
        $pinTyped = $password === self::DEFAULT_PIN;
        $phone = Phone::normalize($phoneInput);
        if ($phone !== null) {
            $user = $db->fetch(
                "SELECT * FROM users WHERE phone = ? AND role IN ('sr', 'dsr', 'retailer', 'partner') AND deleted_at IS NULL LIMIT 1",
                [$phone]
            );
        }
        if ($user === null) {
            // Retailers: shop phone in any format, the same number is the password, account created on first sign-in.
            $shopPhone = \App\Models\Retailer::loginPhone($phoneInput);
            if ($shopPhone !== null) {
                \App\Models\Retailer::ensureAccount($shopPhone);
                $user = $db->fetch("SELECT * FROM users WHERE phone = ? AND role = 'retailer' AND deleted_at IS NULL LIMIT 1", [$shopPhone]);
                $password = \App\Models\Retailer::phoneKey($password);
            }
        } elseif ($user['role'] === 'retailer') {
            $password = \App\Models\Retailer::phoneKey($password);
        }

        if (($user['role'] ?? null) === 'partner') {
            $pinTyped = false; // the shared PIN never opens a partner's money and stock: web panel password only
        }
        if ($user === null || !self::secretOk($user, $password, $pinTyped)) {
            ActivityLog::record('Failed', 'Auth', 'Failed app sign-in for ' . mb_substr($phoneInput, 0, 40), $user !== null ? (int) $user['id'] : null);
            throw new HttpError('ভুল পিন বা পাসওয়ার্ড', 422);
        }
        if ($user['status'] !== 'active') {
            throw new HttpError('এই অ্যাকাউন্টটি সচল নয়। অ্যাডমিনের সাথে যোগাযোগ করুন।', 403);
        }

        $token = UserSession::start((int) $user['id'], true, $ip, (string) $request->header('User-Agent', ''));
        ActivityLog::record('Login', 'Auth', 'Signed in to the mobile app', (int) $user['id']);
        unset($user['password'], $user['pin']);

        return ['user' => $user, 'token' => $token];
    }

    /** Password, or the account's own PIN. The shared PIN works only while no own PIN is set. */
    private static function secretOk(array $user, string $typed, bool $sharedPinTyped): bool
    {
        $pin = in_array($user['role'], ['sr', 'dsr'], true) ? (string) ($user['pin'] ?? '') : '';
        if ($pin !== '' ? password_verify($typed, $pin) : $sharedPinTyped) {
            return true;
        }

        return password_verify($typed, (string) $user['password']);
    }

    /** Mobile app sign-out: revokes the token the request came with. */
    public static function revokeBearer(): void
    {
        $token = self::bearer();
        if ($token !== null) {
            UserSession::revokeToken($token);
        }
    }

    /** Bearer token of the current request (mobile app), or null for a normal browser session. */
    public static function bearer(): ?string
    {
        $h = \Core\App::request()?->header('Authorization');
        if ($h !== null && preg_match('/^Bearer\s+([A-Fa-f0-9]{64})$/', trim($h), $m) === 1) {
            return $m[1];
        }

        return null;
    }

    /**
     * Login step 1 (app and PWA): whose phone is this? Returns the name + role, or null.
     *
     * @param list<string> $roles
     * @return array{name: string, role: string}|null
     */
    public static function lookup(string $phoneInput, array $roles = ['sr', 'dsr', 'retailer', 'partner']): ?array
    {
        $db = Database::getInstance();
        $phone = Phone::normalize($phoneInput);
        $u = null;
        if ($phone !== null) {
            $in = "'" . implode("','", array_map('addslashes', $roles)) . "'";
            $u = $db->fetch("SELECT name, role, phone FROM users WHERE phone = ? AND role IN ({$in}) AND status = 'active' AND deleted_at IS NULL LIMIT 1", [$phone]);
        }
        if ($u === null && in_array('retailer', $roles, true) && ($shop = \App\Models\Retailer::loginPhone($phoneInput)) !== null) {
            $r = $db->fetch("SELECT name, phone FROM retailers WHERE phone = ? AND status = 'active' LIMIT 1", [$shop]);

            return $r === null ? null : ['name' => (string) $r['name'], 'role' => 'retailer'];
        }
        if ($u !== null && $u['role'] === 'retailer') {
            $shop = $db->fetch("SELECT name FROM retailers WHERE phone = ? AND status = 'active' LIMIT 1", [$u['phone']]);
            $u['name'] = $shop['name'] ?? $u['name'];
        }

        return $u === null ? null : ['name' => (string) $u['name'], 'role' => (string) $u['role']];
    }

    /** @return array<string, mixed> the user row after checking the phone + password of a role */
    private static function verify(Request $request, string $panel, string $role, string $phoneInput, string $password): array
    {
        $ip = $request->ip();
        if (ActivityLog::recentFailedLogins($ip, self::LOCK_MINUTES) >= self::MAX_FAILED) {
            throw new HttpError('Too many failed attempts. Please try again in ' . self::LOCK_MINUTES . ' minutes.', 429);
        }

        $pinTyped = $password === self::DEFAULT_PIN && in_array($role, ['sr', 'dsr', 'retailer'], true);
        $phone = Phone::normalize($phoneInput);
        if ($role === 'retailer') {
            // Retailers sign in with their shop phone (any format) and the same number as password;
            // the account is created on first sign-in.
            $phone = \App\Models\Retailer::loginPhone($phoneInput);
            $password = \App\Models\Retailer::phoneKey($password);
            if ($phone !== null) {
                \App\Models\Retailer::ensureAccount($phone);
            }
        }
        $user = $phone === null ? null : Database::getInstance()->fetch(
            'SELECT * FROM users WHERE phone = ? AND role = ? AND deleted_at IS NULL LIMIT 1',
            [$phone, $role]
        );

        if ($user === null || !self::secretOk($user, $password, $pinTyped)) {
            ActivityLog::record('Failed', 'Auth', "Failed {$panel} sign-in for " . mb_substr($phoneInput, 0, 40), $user !== null ? (int) $user['id'] : null);
            throw new HttpError(in_array($role, ['sr', 'dsr', 'retailer'], true) ? 'ভুল পিন বা পাসওয়ার্ড' : 'Invalid phone number or password.', 422);
        }
        if ($user['status'] !== 'active') {
            throw new HttpError('This account is not active. Please contact your administrator.', 403);
        }

        return $user;
    }

    /** @return array<string, mixed>|null active user of the given role signed in to this panel */
    public static function user(string $panel, string $role): ?array
    {
        if (isset(self::$users[$panel])) {
            return self::$users[$panel];
        }

        $bearer = self::bearer();
        if ($bearer === null && \Core\App::isApi()) {
            return null; // the API has no CSRF check, so a browser cookie must never sign a call in
        }
        $remember = $bearer !== null || (bool) Session::get(self::rememberKey($panel), false);
        $token = $bearer ?? Session::get(self::tokenKey($panel));
        $row = is_string($token) ? UserSession::findValid($token) : null;

        if ($row === null && $bearer === null && is_string($_COOKIE[self::cookie($panel)] ?? null)) {
            $token = (string) $_COOKIE[self::cookie($panel)];
            $row = UserSession::findValid($token);
            if ($row !== null) {
                Session::set(self::tokenKey($panel), $token);
                Session::set(self::rememberKey($panel), true);
                $remember = true;
            }
        }
        if ($row === null) {
            return null;
        }

        $user = Database::getInstance()->fetch(
            "SELECT id, name, phone, role, status FROM users WHERE id = ? AND role = ? AND status = 'active' AND deleted_at IS NULL",
            [$row['user_id'], $role]
        );
        if ($user === null) {
            return null;
        }

        UserSession::touch($row, $remember);
        return self::$users[$panel] = $user;
    }

    public static function logout(string $panel): void
    {
        $token = Session::get(self::tokenKey($panel));
        if (is_string($token)) {
            UserSession::revokeToken($token);
        }
        self::forget($panel);
    }

    public static function forget(string $panel): void
    {
        unset(self::$users[$panel]);
        if (\Core\App::isApi()) {
            return;
        }
        Session::remove(self::tokenKey($panel));
        Session::remove(self::rememberKey($panel));
        if (isset($_COOKIE[self::cookie($panel)])) {
            setcookie(self::cookie($panel), '', ['expires' => time() - 3600, 'path' => '/', 'httponly' => true, 'samesite' => 'Lax']);
        }
    }
}
