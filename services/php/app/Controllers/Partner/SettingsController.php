<?php

declare(strict_types=1);

namespace App\Controllers\Partner;

use App\Models\User;
use App\Support\HttpError;
use App\Support\ImageUpload;
use App\Support\Phone;
use Core\Database;
use Core\Request;
use Core\Response;

/** Partner settings: business info (name, owner, mobile, licence, address, logo) and which companies are switched on. */
final class SettingsController extends PartnerController
{
    public function index(): Response
    {
        $pid = $this->partnerId();

        return $this->view('partner.settings', [
            'title' => 'সেটিংস',
            'activeNav' => 'settings',
            'partner' => Database::getInstance()->fetch('SELECT * FROM partners WHERE id = ?', [$pid]),
            'companies' => Database::getInstance()->fetchAll(
                "SELECT c.id, c.name, pc.is_active,
                        (SELECT COUNT(*) FROM products p WHERE p.partner_id = pc.partner_id AND p.company_id = c.id AND p.deleted_at IS NULL) AS products,
                        (SELECT GROUP_CONCAT(p.name ORDER BY p.name SEPARATOR ', ') FROM products p
                          WHERE p.partner_id = pc.partner_id AND p.company_id = c.id AND p.deleted_at IS NULL) AS names
                 FROM partner_companies pc JOIN companies c ON c.id = pc.company_id
                 WHERE pc.partner_id = ? AND c.deleted_at IS NULL AND c.status = 'active' ORDER BY c.name",
                [$pid]
            ),
        ]);
    }

    /** POST /partner/settings/info (multipart, optional logo). */
    public function saveInfo(Request $request): Response
    {
        return $this->action(function () use ($request): array {
            $data = $this->check($request, [
                'name' => 'required|string|max:150',
                'owner_name' => 'nullable|string|max:150',
                'phone' => 'required|string|max:30',
                'trade_license' => 'nullable|string|max:100',
                'address' => 'nullable|string|max:255',
            ], ['name.required' => 'ব্যবসার নাম দিন।', 'phone.required' => 'মোবাইল নম্বর দিন।']);
            $phone = Phone::normalize((string) $data['phone']);
            if ($phone === null) {
                throw new HttpError('সঠিক মোবাইল নম্বর দিন।', 422, ['phone' => ['সঠিক মোবাইল নম্বর দিন।']]);
            }

            $p = Database::getInstance()->fetch('SELECT * FROM partners WHERE id = ?', [$this->partnerId()]);
            $logo = $p['logo_path'];
            $file = $request->file('logo');
            if ($file !== null && ($file['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_NO_FILE) {
                $logo = ImageUpload::store($request, 'logo', 'logos', 256);
            } elseif ($request->input('remove_logo') === '1') {
                $logo = null;
            }

            $clean = static fn($v): ?string => $v !== null && trim((string) $v) !== '' ? trim((string) $v) : null;
            Database::getInstance()->transaction(function (Database $db) use ($p, $data, $phone, $logo, $clean): void {
                // Mobile is also the login: keep the user account in sync (also checks it is not taken).
                User::syncAccount((int) $p['user_id'], trim((string) $data['name']), $phone, (string) $p['status']);
                $db->execute(
                    'UPDATE partners SET name = ?, owner_name = ?, phone = ?, trade_license = ?, address = ?, logo_path = ? WHERE id = ?',
                    [trim((string) $data['name']), $clean($data['owner_name'] ?? null), $phone, $clean($data['trade_license'] ?? null), $clean($data['address'] ?? null), $logo, $p['id']]
                );
            });
            if ($logo !== $p['logo_path'] && $p['logo_path'] && str_starts_with((string) $p['logo_path'], 'uploads/logos/')) {
                @unlink(base_path('public/' . $p['logo_path']));
            }
            $this->log('Updated', 'Partner', 'Partner updated business info in settings');

            return ['message' => 'ব্যবসার তথ্য সেভ হয়েছে।'];
        });
    }

    /** POST /partner/settings/companies/{id}/toggle: off = hidden when adding new lots. */
    public function toggleCompany(int $id): Response
    {
        return $this->action(function () use ($id): array {
            $db = Database::getInstance();
            $row = $db->fetch(
                'SELECT pc.id, pc.is_active, c.name FROM partner_companies pc JOIN companies c ON c.id = pc.company_id WHERE pc.partner_id = ? AND pc.company_id = ?',
                [$this->partnerId(), $id]
            );
            if ($row === null) {
                throw new HttpError('কোম্পানি পাওয়া যায়নি।', 404);
            }
            $on = (int) $row['is_active'] === 1 ? 0 : 1;
            $db->execute('UPDATE partner_companies SET is_active = ? WHERE id = ?', [$on, $row['id']]);
            $this->log('Updated', 'Company', "Partner switched {$row['name']} " . ($on ? 'on' : 'off'));

            return ['message' => $row['name'] . ($on ? ' চালু হলো।' : ' বন্ধ হলো — নতুন লটে আর দেখাবে না।'), 'on' => (bool) $on];
        });
    }
}
