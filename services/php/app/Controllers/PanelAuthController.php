<?php

declare(strict_types=1);

namespace App\Controllers;

use App\Controllers\Concerns\JsonActions;
use App\Models\ActivityLog;
use App\Support\PanelAuth;
use Core\Controller;
use Core\Csrf;
use Core\Request;
use Core\Response;

/** Phone + password sign-in pages for the partner (/partner/login) and SR (/sr/login) panels. */
final class PanelAuthController extends Controller
{
    use JsonActions;

    private const PANELS = [
        'partner' => ['role' => 'partner', 'title' => 'পার্টনার প্যানেল', 'home' => '/partner/orders'],
        'sr' => ['role' => 'sr', 'title' => 'SR অ্যাপ', 'home' => '/sr/order'],
        'dsr' => ['role' => 'dsr', 'title' => 'DSR ডেলিভারি', 'home' => '/dsr/dashboard'],
        'retailer' => ['role' => 'retailer', 'title' => 'দোকান প্যানেল', 'home' => '/retailer'],
    ];

    public function showRetailer(): Response
    {
        if (PanelAuth::user('retailer', 'retailer') !== null) {
            return $this->redirect('/retailer');
        }

        return $this->view('auth.pin-login', ['panelTitle' => self::PANELS['retailer']['title'], 'action' => url('/retailer/login'), 'lookup' => url('/retailer/login/lookup'), 'home' => url('/retailer')]);
    }

    public function retailerLogin(Request $request): Response
    {
        return $this->login($request, 'retailer');
    }

    public function retailerLogout(): Response
    {
        return $this->logout('retailer');
    }

    public function showPartner(): Response
    {
        return $this->show('partner');
    }

    public function showSr(): Response
    {
        return $this->show('sr');
    }

    public function showDsr(): Response
    {
        return $this->show('dsr');
    }

    public function dsrLogin(Request $request): Response
    {
        return $this->login($request, 'dsr');
    }

    public function dsrLogout(): Response
    {
        return $this->logout('dsr');
    }

    public function partnerLogin(Request $request): Response
    {
        return $this->login($request, 'partner');
    }

    public function srLogin(Request $request): Response
    {
        return $this->login($request, 'sr');
    }

    public function partnerLogout(): Response
    {
        return $this->logout('partner');
    }

    public function srLogout(): Response
    {
        return $this->logout('sr');
    }

    public function srLookup(Request $request): Response
    {
        return $this->lookup($request, 'sr');
    }

    public function dsrLookup(Request $request): Response
    {
        return $this->lookup($request, 'dsr');
    }

    public function retailerLookup(Request $request): Response
    {
        return $this->lookup($request, 'retailer');
    }

    /** PIN login step 1: the name behind a phone for this panel. */
    private function lookup(Request $request, string $panel): Response
    {
        return $this->action(function () use ($request, $panel): array {
            $data = $this->check($request, ['phone' => 'required|string|max:30']);
            $u = PanelAuth::lookup((string) $data['phone'], [self::PANELS[$panel]['role']]);
            if ($u === null) {
                throw new HttpError('এই নম্বরে কোনো অ্যাকাউন্ট নেই।', 404);
            }

            return ['name' => $u['name']];
        });
    }

    private function show(string $panel): Response
    {
        $cfg = self::PANELS[$panel];
        if (PanelAuth::user($panel, $cfg['role']) !== null) {
            return $this->redirect($cfg['home']);
        }

        if ($panel !== 'partner') {
            return $this->view('auth.pin-login', ['panelTitle' => $cfg['title'], 'action' => url("/{$panel}/login"), 'lookup' => url("/{$panel}/login/lookup"), 'home' => url($cfg['home'])]);
        }

        return $this->view('auth.panel-login', [
            'panelTitle' => $cfg['title'],
            'action' => url("/{$panel}/login"),
            'home' => url($cfg['home']),
            'isBn' => in_array($panel, ['partner', 'sr', 'dsr'], true),
        ]);
    }

    private function login(Request $request, string $panel): Response
    {
        return $this->action(function () use ($request, $panel): array {
            $data = $this->check($request, [
                'phone' => 'required|string|max:30',
                'password' => 'required|string|max:255',
            ]);
            PanelAuth::attempt(
                $request,
                $panel,
                self::PANELS[$panel]['role'],
                (string) $data['phone'],
                (string) $data['password'],
                (bool) $request->input('remember', false)
            );

            return ['message' => 'Signed in.', 'redirect' => url(self::PANELS[$panel]['home']), 'csrf' => Csrf::token()];
        });
    }

    private function logout(string $panel): Response
    {
        $user = PanelAuth::user($panel, self::PANELS[$panel]['role']);
        if ($user !== null) {
            ActivityLog::record('Logout', 'Auth', "Signed out of {$panel} panel", (int) $user['id']);
        }
        PanelAuth::logout($panel);

        return $this->redirect("/{$panel}/login");
    }
}
