<?php

declare(strict_types=1);

/**
 * Demo data for the whole system (admin → partners → dealers → SRs → DSRs → shops → orders → trips →
 * deliveries → settlements → dues → bank → day closing), made by running the real model code day by day,
 * so every number on every page is connected.
 *
 *   php database/seed-demo.php            add the demo (refuses if it already exists)
 *   php database/seed-demo.php --reset    remove the demo, then add it again
 *   php database/seed-demo.php --remove   only remove the demo
 *
 * Only rows of the demo partners / their people / their shops are written or removed.
 * Login for every demo account: the phone below + password demo1234
 */

$root = dirname(__DIR__);
require $root . '/services/php/core/App.php';
require __DIR__ . '/demo/images.php';
Core\App::boot(servicePath: $root . '/services/php', rootPath: $root);

use App\Models\{CompanyLedger, Company, DayClosing, Dealer, DeliveryMan, DsrMonitor, DsrDelivery, Due, DueRequest, Lot, Order, Partner,
    PlatformFee, Product, ReadySale, Retailer, Salesman, Trip, TripSettlement};
use Core\Database;

const PASS = 'demo1234';
mt_srand(20261202);

$db = Database::getInstance();
$public = $root . '/services/php/public/';
$args = array_slice($argv, 1);
// --db=name: run against another database (used to test on a copy first)
foreach ($args as $a) {
    if (str_starts_with($a, '--db=')) {
        $cfg = config('database');
        $pdo = new PDO(sprintf('mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4', $cfg['host'] ?? '127.0.0.1', $cfg['port'] ?? 3306, substr($a, 5)),
            $cfg['username'] ?? 'root', $cfg['password'] ?? '', [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC]);
        (new ReflectionProperty(Database::class, 'pdo'))->setValue($db, $pdo);
        $pdo->exec("SET time_zone = '" . date('P') . "'");
    }
}
say('Database: ' . $db->fetch('SELECT DATABASE() AS d')['d']);

// ---------------------------------------------------------------------------------------------------------------
// Demo definition
// ---------------------------------------------------------------------------------------------------------------
$COMPANIES = ['aci' => 'ACI Limited', 'pran' => 'Pran', 'bos' => 'Bosundhara Oil', 'trans' => 'Transcom', 'marico' => 'Merico'];
$CATS = ['salt' => 'আটা ও লবণ', 'spice' => 'মসলা ও সস', 'oil' => 'ভোজ্য তেল', 'drink' => 'পানীয়', 'snack' => 'স্ন্যাকস', 'care' => 'টয়লেট্রিজ'];

// [company, name, label, size, kind, colour, unit, pcs per unit, buy/pc, sell/pc, mrp, category]
$PRODUCTS = [
    ['aci', 'ACI পিওর লবণ 1 কেজি', 'ACI PURE SALT', '1 kg', 'sack', '#1F5FD6', 'Bag', 25, 38, 41, 42, 'salt'],
    ['aci', 'ACI আটা 2 কেজি', 'ACI ATTA', '2 kg', 'sack', '#C9862B', 'Bag', 10, 118, 124, 130, 'salt'],
    ['aci', 'ACI মরিচ গুঁড়া 200 গ্রাম', 'CHILLI POWDER', '200 g', 'jar', '#C2325E', 'Carton', 40, 72, 78, 85, 'spice'],
    ['aci', 'ACI হলুদ গুঁড়া 200 গ্রাম', 'TURMERIC POWDER', '200 g', 'jar', '#E5A800', 'Carton', 40, 64, 70, 75, 'spice'],
    ['aci', 'ACI এরোসল 475 মিলি', 'ACI AEROSOL', '475 ml', 'spray', '#7A3FD1', 'Carton', 24, 255, 270, 290, 'care'],
    ['pran', 'প্রাণ ম্যাংগো জুস 250 মিলি', 'PRAN MANGO', '250 ml', 'tetra', '#F08A24', 'Carton', 24, 22, 24, 25, 'drink'],
    ['pran', 'প্রাণ লিচি ড্রিংক 250 মিলি', 'PRAN LITCHI', '250 ml', 'tetra', '#D6336C', 'Carton', 24, 22, 24, 25, 'drink'],
    ['pran', 'প্রাণ চানাচুর 150 গ্রাম', 'PRAN CHANACHUR', '150 g', 'packet', '#E0414B', 'Carton', 30, 25, 28, 30, 'snack'],
    ['pran', 'প্রাণ পটাটা চিপস 25 গ্রাম', 'POTATA CHIPS', '25 g', 'packet', '#F2B705', 'Box', 48, 8, 9, 10, 'snack'],
    ['pran', 'প্রাণ টমেটো সস 340 গ্রাম', 'TOMATO SAUCE', '340 g', 'jar', '#C62828', 'Carton', 24, 88, 95, 105, 'spice'],
    ['bos', 'বসুন্ধরা সয়াবিন তেল 1 লি.', 'SOYBEAN OIL', '1 Litre', 'bottle', '#E8A317', 'Carton', 12, 178, 185, 190, 'oil'],
    ['bos', 'বসুন্ধরা সয়াবিন তেল 2 লি.', 'SOYBEAN OIL', '2 Litre', 'bottle', '#D4910F', 'Carton', 6, 352, 365, 375, 'oil'],
    ['bos', 'বসুন্ধরা সয়াবিন তেল 5 লি.', 'SOYBEAN OIL', '5 Litre', 'jerrycan', '#E8A317', 'Carton', 4, 860, 885, 910, 'oil'],
    ['bos', 'বসুন্ধরা আটা 2 কেজি', 'BASHUNDHARA ATTA', '2 kg', 'sack', '#2E7D32', 'Bag', 10, 112, 118, 125, 'salt'],
    ['trans', 'পেপসি 250 মিলি ক্যান', 'PEPSI', '250 ml can', 'can', '#0B4EA2', 'Carton', 24, 30, 33, 35, 'drink'],
    ['trans', 'সেভেন আপ 500 মিলি', '7UP', '500 ml', 'pet', '#0B7A40', 'Carton', 24, 32, 34, 35, 'drink'],
    ['trans', 'মাউন্টেন ডিউ 250 মিলি', 'MOUNTAIN DEW', '250 ml', 'pet', '#4CAF50', 'Carton', 24, 18, 20, 20, 'drink'],
    ['trans', 'অ্যাকুয়াফিনা পানি 500 মিলি', 'AQUAFINA', '500 ml', 'pet', '#1E88E5', 'Carton', 24, 14, 16, 17, 'drink'],
    ['marico', 'প্যারাসুট নারকেল তেল 100 মিলি', 'PARACHUTE', '100 ml', 'bottle', '#1565C0', 'Carton', 48, 52, 56, 60, 'care'],
    ['marico', 'প্যারাসুট নারকেল তেল 200 মিলি', 'PARACHUTE', '200 ml', 'bottle', '#0D47A1', 'Carton', 24, 98, 105, 115, 'care'],
    ['marico', 'লিভন সিল্কি পোশন 50 মিলি', 'LIVON SERUM', '50 ml', 'bottle', '#8E24AA', 'Box', 24, 135, 145, 160, 'care'],
    ['marico', 'হেয়ার কোড হেয়ার কালার', 'HAIR CODE', 'Natural Black', 'jar', '#37474F', 'Box', 36, 42, 46, 50, 'care'],
];

$OWNERS = ['রহিম মিয়া', 'আব্দুল করিম', 'জসিম উদ্দিন', 'মো. সালাম', 'হাবিবুর রহমান', 'নূর ইসলাম', 'বাবুল হোসেন', 'মনিরুল ইসলাম',
    'শফিকুল আলম', 'রফিক মিয়া', 'আলমগীর হোসেন', 'জাহাঙ্গীর আলম', 'কামরুল হাসান', 'মিজানুর রহমান', 'সাইফুল ইসলাম', 'আনোয়ার হোসেন',
    'মোস্তফা কামাল', 'হারুন অর রশিদ', 'শাহীন আলম', 'ইকবাল হোসেন', 'নজরুল ইসলাম', 'রুবেল মিয়া', 'আজিজুল হক', 'দেলোয়ার হোসেন'];
$SHOP_NAMES = ['রহিম স্টোর', 'জীবন স্টোর', 'মনিমুল স্টোর', 'বসির স্টোর', 'নূর স্টোর', 'মায়ের দোয়া স্টোর', 'করিম ট্রেডার্স',
    'বিসমিল্লাহ ভ্যারাইটিজ', 'সাথী জেনারেল স্টোর', 'মা ভ্যারাইটিজ', 'বাবুল স্টোর', 'হাসান ট্রেডার্স', 'স্বপ্ন সুপার শপ', 'জান্নাত স্টোর',
    'আল-আমিন স্টোর', 'ভাই ভাই স্টোর', 'সোনালী স্টোর', 'রুপালী জেনারেল', 'নিউ মডার্ন স্টোর', 'আলিফ ভ্যারাইটিজ', 'সততা স্টোর',
    'তাজ স্টোর', 'মদিনা স্টোর', 'রাজু স্টোর', 'হক জেনারেল স্টোর', 'শাহজালাল স্টোর', 'ফাতেমা স্টোর', 'আরাফাত স্টোর',
    'ইসলাম ট্রেডার্স', 'জননী স্টোর', 'মুন্না স্টোর', 'বন্ধু স্টোর', 'সবুজ বাংলা স্টোর', 'নিউ মা স্টোর', 'রাকিব ট্রেডার্স', 'তানিয়া স্টোর',
    'আদর্শ স্টোর', 'বিক্রমপুর স্টোর', 'দয়াল স্টোর', 'আল মদিনা ট্রেডার্স', 'মিতালী স্টোর', 'সুমি জেনারেল', 'হাজী স্টোর', 'ঢাকা স্টোর',
    'নিউ বিসমিল্লাহ স্টোর', 'শাপলা স্টোর'];

$PARTNERS = [
    [
        'key' => 'cd', 'name' => 'চারঘাট ডিস্ট্রিবিউশন', 'owner' => 'মো. রফিকুল ইসলাম', 'phone' => '01799100001', 'area' => 'Charghat',
        'address' => 'চারঘাট বাজার, রাজশাহী', 'license' => 'TL-RAJ-2024-0912', 'tin' => '512884220133', 'nid' => '8712345601',
        'office' => [24.2862, 88.7697], 'color' => '#1F5FD6', 'letters' => 'CD', 'days' => 14,
        'markets' => [['চারঘাট বাজার', 24.2862, 88.7697], ['সরদহ', 24.3035, 88.7448], ['ইউসুফপুর', 24.2711, 88.7905],
            ['মীরগঞ্জ', 24.2550, 88.7600], ['নন্দনগাছী', 24.3200, 88.7900]],
        'shops' => 30,
        'products' => 'all',
        'dealer' => ['company' => 'bos', 'name' => 'রহমান ট্রেডার্স', 'phone' => '01799100101', 'share' => 40, 'address' => 'সাহেব বাজার, রাজশাহী'],
        'srs' => [['aci', 'করিম উদ্দিন'], ['aci', 'রাশেদ মিয়া'], ['pran', 'সুমন হোসেন'], ['bos', 'জামাল হোসেন'], ['trans', 'নাঈম ইসলাম'], ['marico', 'তানভীর আহমেদ']],
        'dsrs' => [['সোহেল রানা', 'ভ্যান ১ · চারঘাট', 'রাজ ম-১১-২২৩৪'], ['রোহান কবির', 'ভ্যান ২ · সরদহ', 'রাজ ম-১৪-৫৬৭৮'], ['জাহিদ হাসান', 'ভ্যান ৩ · ইউসুফপুর', 'রাজ ম-১৫-৯০১২']],
        'groups' => [[0, 1], [2, 4], [3, 5]],   // which SRs (by index) ride with which DSR
    ],
    [
        'key' => 'bt', 'name' => 'বাঘা ট্রেডার্স', 'owner' => 'মো. আনোয়ার হোসেন', 'phone' => '01799200001', 'area' => 'Bagha',
        'address' => 'বাঘা বাজার, রাজশাহী', 'license' => 'TL-RAJ-2025-1187', 'tin' => '512884990244', 'nid' => '8712345602',
        'office' => [24.1935, 88.8355], 'color' => '#0B7A40', 'letters' => 'BT', 'days' => 7,
        'markets' => [['বাঘা বাজার', 24.1935, 88.8355], ['আড়ানী', 24.2350, 88.8650], ['মনিগ্রাম', 24.2120, 88.8000]],
        'shops' => 16,
        'products' => ['ACI পিওর লবণ 1 কেজি', 'ACI আটা 2 কেজি', 'ACI মরিচ গুঁড়া 200 গ্রাম', 'প্রাণ ম্যাংগো জুস 250 মিলি', 'প্রাণ চানাচুর 150 গ্রাম',
            'প্রাণ পটাটা চিপস 25 গ্রাম', 'প্যারাসুট নারকেল তেল 100 মিলি', 'প্যারাসুট নারকেল তেল 200 মিলি'],
        'dealer' => ['company' => 'pran', 'name' => 'নিউ রাজশাহী এন্টারপ্রাইজ', 'phone' => '01799200101', 'share' => 35, 'address' => 'লক্ষ্মীপুর, রাজশাহী'],
        'srs' => [['aci', 'সোহাগ রানা'], ['pran', 'হাবিব উল্লাহ'], ['marico', 'সাকিব হাসান']],
        'dsrs' => [['মামুন মিয়া', 'ভ্যান ১ · বাঘা', 'রাজ ন-১১-৪৪২১'], ['রিপন সরকার', 'ভ্যান ২ · আড়ানী', 'রাজ ন-১২-৭৭৩০']],
        'groups' => [[0], [1, 2]],
    ],
];

// ---------------------------------------------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------------------------------------------
function say(string $s): void { fwrite(STDOUT, $s . PHP_EOL); }
function pick(array $a): mixed { return $a[array_rand($a)]; }
function chance(int $pct): bool { return mt_rand(1, 100) <= $pct; }
function sqlNow(): string { return (string) Database::getInstance()->fetch('SELECT NOW() AS n')['n']; }

/** Demo partner ids (by their phones). */
function demoPartnerIds(array $partners): array
{
    $phones = array_column($partners, 'phone');
    $in = implode(',', array_fill(0, count($phones), '?'));

    return array_map('intval', array_column(Database::getInstance()->fetchAll("SELECT id FROM partners WHERE phone IN ({$in})", $phones), 'id'));
}

function ids(string $sql, array $p = []): string
{
    $r = array_map(static fn(array $x): int => (int) array_values($x)[0], Database::getInstance()->fetchAll($sql, $p));

    return $r === [] ? '0' : implode(',', $r);
}

/** Removes every row that belongs to the demo partners (FK checks off; every delete is scoped). */
function removeDemo(array $partners, array $cats, string $public): void
{
    $db = Database::getInstance();
    $P = demoPartnerIds($partners);
    if ($P === []) {
        say('No demo data found.');
        return;
    }
    $p = implode(',', $P);
    $trips = ids("SELECT id FROM trips WHERE partner_id IN ({$p})");
    $orders = ids("SELECT id FROM orders WHERE partner_id IN ({$p})");
    $lots = ids("SELECT id FROM lots WHERE partner_id IN ({$p})");
    $srs = ids("SELECT id FROM salesmen WHERE partner_id IN ({$p})");
    $dsrs = ids("SELECT id FROM delivery_men WHERE partner_id IN ({$p})");
    $dealers = ids("SELECT id FROM dealers WHERE partner_id IN ({$p})");
    $sales = ids("SELECT id FROM ready_sales WHERE partner_id IN ({$p})");
    $shops = ids("SELECT id FROM retailers WHERE created_by_sr_id IN ({$srs})");
    $users = ids("SELECT user_id FROM partners WHERE id IN ({$p}) UNION SELECT user_id FROM dealers WHERE id IN ({$dealers})
        UNION SELECT user_id FROM salesmen WHERE id IN ({$srs}) UNION SELECT user_id FROM delivery_men WHERE id IN ({$dsrs})");
    $shopPhones = $db->fetchAll("SELECT phone FROM retailers WHERE id IN ({$shops}) AND phone IS NOT NULL");
    $images = array_merge(
        array_column($db->fetchAll("SELECT image_path AS f FROM products WHERE partner_id IN ({$p})"), 'f'),
        array_column($db->fetchAll("SELECT photo_path AS f FROM delivery_men WHERE id IN ({$dsrs}) UNION SELECT photo_path FROM salesmen WHERE id IN ({$srs})
            UNION SELECT logo_path FROM partners WHERE id IN ({$p}) UNION SELECT challan_photo FROM lots WHERE id IN ({$lots})"), 'f')
    );

    $db->execute('SET FOREIGN_KEY_CHECKS = 0');
    $steps = [
        "DELETE FROM ready_sale_allocations WHERE ready_sale_id IN ({$sales})",
        "DELETE FROM ready_sales WHERE id IN ({$sales})",
        "DELETE FROM due_requests WHERE partner_id IN ({$p})",
        "DELETE FROM due_entries WHERE partner_id IN ({$p})",
        "DELETE FROM due_approvals WHERE order_id IN ({$orders})",
        "DELETE FROM due_limits WHERE partner_id IN ({$p})",
        "DELETE FROM delivery_damages WHERE trip_id IN ({$trips})",
        "DELETE FROM retailer_due_collections WHERE trip_id IN ({$trips})",
        "DELETE FROM trip_expenses WHERE trip_id IN ({$trips})",
        "DELETE FROM trip_settlements WHERE trip_id IN ({$trips})",
        "DELETE FROM trip_stock_allocations WHERE trip_id IN ({$trips})",
        "DELETE FROM trip_van_stocks WHERE trip_id IN ({$trips})",
        "DELETE FROM trip_srs WHERE trip_id IN ({$trips})",
        "DELETE FROM sr_oc_ledger WHERE partner_id IN ({$p})",
        "DELETE FROM order_items WHERE order_id IN ({$orders})",
        "DELETE FROM orders WHERE id IN ({$orders})",
        "DELETE FROM trips WHERE id IN ({$trips})",
        "DELETE FROM day_closings WHERE partner_id IN ({$p})",
        "DELETE FROM dsr_adjustments WHERE partner_id IN ({$p})",
        "DELETE FROM dsr_advances WHERE partner_id IN ({$p})",
        "DELETE FROM dsr_salary_payments WHERE partner_id IN ({$p})",
        "DELETE FROM dsr_attendance WHERE partner_id IN ({$p})",
        "DELETE FROM dsr_locations WHERE partner_id IN ({$p})",
        "DELETE FROM sr_locations WHERE partner_id IN ({$p})",
        "DELETE FROM company_ledger WHERE partner_id IN ({$p})",
        "DELETE FROM lot_items WHERE lot_id IN ({$lots})",
        "DELETE FROM lots WHERE id IN ({$lots})",
        "DELETE FROM products WHERE partner_id IN ({$p})",
        "DELETE FROM sr_order_days WHERE sr_id IN ({$srs})",
        "DELETE FROM retailers WHERE id IN ({$shops}) AND id NOT IN (SELECT retailer_id FROM orders WHERE retailer_id IS NOT NULL)",
        "DELETE FROM salesmen WHERE id IN ({$srs})",
        "DELETE FROM delivery_men WHERE id IN ({$dsrs})",
        "DELETE FROM platform_fee_history WHERE partner_id IN ({$p})",
        "DELETE FROM partner_companies WHERE partner_id IN ({$p})",
        "DELETE FROM dealers WHERE id IN ({$dealers})",
        "DELETE FROM partners WHERE id IN ({$p})",
        "DELETE FROM user_sessions WHERE user_id IN ({$users})",
        "DELETE FROM device_tokens WHERE user_id IN ({$users})",
        "DELETE FROM users WHERE id IN ({$users})",
    ];
    if ($shopPhones !== []) {
        $ph = implode(',', array_map(static fn(array $r): string => $db->pdo()->quote($r['phone']), $shopPhones));
        $steps[] = "DELETE FROM users WHERE role = 'retailer' AND phone IN ({$ph})";
    }
    foreach ($steps as $sql) {
        try {
            $db->execute($sql);
        } catch (Throwable $e) {
            if (!str_contains($e->getMessage(), "doesn't exist") && !str_contains($e->getMessage(), 'Unknown column')) {
                throw $e;
            }
        }
    }
    $db->execute('SET FOREIGN_KEY_CHECKS = 1');
    // demo categories nobody uses any more
    foreach ($cats as $name) {
        $db->execute('DELETE FROM categories WHERE name = ? AND id NOT IN (SELECT category_id FROM products)', [$name]);
    }
    foreach (array_filter($images) as $f) {
        if (str_contains((string) $f, '/demo-')) {
            @unlink($public . $f);
        }
    }
    say('Demo data removed (partners ' . $p . ').');
}

/** Moves every timestamp written since $since on the demo rows to $date (time of day per column). */
function stampDay(string $date, string $since, array $P, int $baseHour = 12): void
{
    static $cols = null;
    $db = Database::getInstance();
    if ($cols === null) {
        $cols = [];
        foreach ($db->fetchAll("SELECT TABLE_NAME t, COLUMN_NAME c FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE()
            AND DATA_TYPE IN ('timestamp', 'datetime') AND COLUMN_NAME <> 'deleted_at'") as $r) {
            $cols[$r['t']][] = $r['c'];
        }
        foreach ($db->fetchAll("SELECT TABLE_NAME t FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND COLUMN_NAME = 'id'") as $r) {
            $cols['__id'][$r['t']] = true;
        }
    }
    $p = implode(',', $P);
    $trips = "SELECT id FROM trips WHERE partner_id IN ({$p})";
    $orders = "SELECT id FROM orders WHERE partner_id IN ({$p})";
    $srs = "SELECT id FROM salesmen WHERE partner_id IN ({$p})";
    $scope = [
        'partners' => "id IN ({$p})", 'dealers' => "partner_id IN ({$p})", 'salesmen' => "partner_id IN ({$p})", 'delivery_men' => "partner_id IN ({$p})",
        'users' => "id IN (SELECT user_id FROM partners WHERE id IN ({$p}) UNION SELECT user_id FROM dealers WHERE partner_id IN ({$p})
            UNION SELECT user_id FROM salesmen WHERE partner_id IN ({$p}) UNION SELECT user_id FROM delivery_men WHERE partner_id IN ({$p}))",
        'partner_companies' => "partner_id IN ({$p})", 'platform_fee_history' => "partner_id IN ({$p})", 'products' => "partner_id IN ({$p})",
        'retailers' => "created_by_sr_id IN ({$srs})", 'lots' => "partner_id IN ({$p})", 'lot_items' => "lot_id IN (SELECT id FROM lots WHERE partner_id IN ({$p}))",
        'company_ledger' => "partner_id IN ({$p})", 'orders' => "partner_id IN ({$p})", 'order_items' => "order_id IN ({$orders})",
        'trips' => "partner_id IN ({$p})", 'trip_srs' => "trip_id IN ({$trips})", 'trip_van_stocks' => "trip_id IN ({$trips})",
        'trip_stock_allocations' => "trip_id IN ({$trips})", 'trip_settlements' => "trip_id IN ({$trips})", 'trip_expenses' => "trip_id IN ({$trips})",
        'delivery_damages' => "trip_id IN ({$trips})", 'retailer_due_collections' => "trip_id IN ({$trips})", 'due_entries' => "partner_id IN ({$p})",
        'due_approvals' => "order_id IN ({$orders})", 'due_limits' => "partner_id IN ({$p})", 'sr_order_days' => "sr_id IN ({$srs})",
        'sr_oc_ledger' => "partner_id IN ({$p})", 'dsr_adjustments' => "partner_id IN ({$p})", 'dsr_advances' => "partner_id IN ({$p})",
        'dsr_salary_payments' => "partner_id IN ({$p})", 'day_closings' => "partner_id IN ({$p})", 'ready_sales' => "partner_id IN ({$p})", 'due_requests' => "partner_id IN ({$p})",
    ];
    $hours = ['dispatched_at' => [13, 50], 'delivered_at' => [14, 240], 'submitted_at' => [19, 30], 'approved_at' => [20, 40], 'settled_at' => [20, 40],
        'closed_at' => [22, 20], 'expense_at' => [15, 120], 'decided_at' => [16, 60], 'returned_at' => [18, 30], 'effective_from' => [9, 0]];
    $tableHour = ['lots' => 8, 'lot_items' => 8, 'company_ledger' => 11, 'orders' => 10, 'order_items' => 10, 'trips' => 12, 'due_entries' => 17,
        'due_approvals' => 21, 'sr_oc_ledger' => 20, 'dsr_adjustments' => 20, 'dsr_advances' => 18, 'dsr_salary_payments' => 18, 'day_closings' => 22,
        'ready_sales' => 11, 'due_requests' => 15, 'delivery_damages' => 15, 'retailer_due_collections' => 16];
    foreach ($scope as $t => $where) {
        if (empty($cols[$t])) {
            continue;
        }
        $hasId = isset($cols['__id'][$t]);
        $set = [];
        $params = [];
        foreach ($cols[$t] as $c) {
            [$h, $span] = $hours[$c] ?? [$tableHour[$t] ?? $baseHour, 60];
            if ($c === 'updated_at') {
                [$h, $span] = [21, 30];
            }
            $jit = $hasId && $span > 0 ? "MOD(id * 37, {$span}) * 60" : '0';
            $set[] = "`{$c}` = IF(`{$c}` >= ?, TIMESTAMP(?, SEC_TO_TIME({$h} * 3600 + {$jit})), `{$c}`)";
            array_push($params, $since, $date);
        }
        $db->execute("UPDATE `{$t}` SET " . implode(', ', $set) . " WHERE {$where}", $params);
    }
}

/** Cash notes for an amount (largest notes first). */
function notesFor(int $amount): array
{
    $out = [];
    foreach (TripSettlement::NOTES as $n) {
        $q = intdiv($amount, $n);
        if ($q > 0) {
            $out[(string) $n] = $q;
            $amount -= $q * $n;
        }
    }

    return $out;
}

// ---------------------------------------------------------------------------------------------------------------
// Run
// ---------------------------------------------------------------------------------------------------------------
if (in_array('--remove', $args, true) || in_array('--reset', $args, true)) {
    removeDemo($PARTNERS, array_values($CATS), $public);
    if (in_array('--remove', $args, true)) {
        exit(0);
    }
}
if (demoPartnerIds($PARTNERS) !== []) {
    say('Demo data already exists. Use --reset to rebuild it or --remove to delete it.');
    exit(1);
}

$today = date('Y-m-d');
$maxDays = max(array_column($PARTNERS, 'days'));
$setupDay = date('Y-m-d', strtotime($today . ' -' . ($maxDays + 20) . ' days'));
$setupSince = sqlNow();

// ---- global: companies + categories ----
$companyId = [];
foreach ($COMPANIES as $k => $name) {
    $row = $db->fetch('SELECT id FROM companies WHERE name = ? AND deleted_at IS NULL', [$name]);
    $companyId[$k] = $row ? (int) $row['id'] : (int) Company::create(['name' => $name, 'status' => 'active'])['id'];
    $db->execute("UPDATE companies SET status = 'active' WHERE id = ?", [$companyId[$k]]);
}
$catId = [];
foreach ($CATS as $k => $name) {
    $row = $db->fetch('SELECT id FROM categories WHERE name = ? AND deleted_at IS NULL', [$name]);
    if ($row === null) {
        $db->execute("INSERT INTO categories (name, slug, status) VALUES (?, ?, 'active')", [$name, 'demo-' . $k]);
        $catId[$k] = (int) $db->lastInsertId();
    } else {
        $catId[$k] = (int) $row['id'];
    }
}

$W = []; // per partner working state
foreach ($PARTNERS as $pi => $cfg) {
    $area = $db->fetch('SELECT id FROM areas WHERE name = ?', [$cfg['area']]) ?? $db->fetch('SELECT id FROM areas ORDER BY id LIMIT 1');
    $partner = Partner::create(['area_id' => (int) $area['id'], 'name' => $cfg['name'], 'phone' => $cfg['phone'], 'password' => PASS,
        'tin' => $cfg['tin'], 'trade_license' => $cfg['license'], 'nid' => $cfg['nid'], 'address' => $cfg['address'], 'status' => 'active']);
    $pid = (int) $partner['id'];
    $uid = (int) $db->fetch('SELECT user_id FROM partners WHERE id = ?', [$pid])['user_id'];
    $logo = "uploads/logos/demo-{$cfg['key']}.png";
    DemoImages::logo($public . $logo, $cfg['color'], $cfg['letters']);
    $db->execute('UPDATE partners SET owner_name = ?, logo_path = ? WHERE id = ?', [$cfg['owner'], $logo, $pid]);
    DsrMonitor::saveOffice($pid, $cfg['office'][0], $cfg['office'][1], 150, '09:00');
    Due::saveSettings($pid, 5000, 15);

    // dealer + SRs (SRs connect the partner to its companies)
    $d = $cfg['dealer'];
    $dealer = Dealer::create(['partner_id' => $pid, 'name' => $d['name'], 'phone' => $d['phone'], 'password' => PASS, 'tin' => null,
        'trade_license' => 'TL-RAJ-DL-' . substr($d['phone'], -4), 'nid' => null, 'address' => $d['address'], 'status' => 'active']);
    $srs = [];
    foreach ($cfg['srs'] as $si => [$co, $name]) {
        $viaDealer = $co === $d['company'];
        $sr = Salesman::create(['partner_id' => $pid, 'company_id' => $companyId[$co], 'ownership' => $viaDealer ? 'dealer' : 'owned',
            'dealer_id' => $viaDealer ? (int) $dealer['id'] : null, 'dealer_profit_share' => $viaDealer ? $d['share'] : null,
            'name' => $name, 'phone' => sprintf('017991%d02%02d', $pi + 1, $si + 1), 'password' => PASS, 'status' => 'active', 'daily_target' => 15000]);
        $photo = "uploads/sr/demo-{$cfg['key']}-sr{$si}.png";
        DemoImages::person($public . $photo, pick(['#1F5FD6', '#0B7A40', '#7A3FD1', '#C2325E', '#E59A12']));
        $db->execute('UPDATE salesmen SET photo_path = ?, area = ?, monthly_target = 400000 WHERE id = ?',
            [$photo, $cfg['markets'][$si % count($cfg['markets'])][0], $sr['id']]);
        $srs[$si] = $db->fetch('SELECT * FROM salesmen WHERE id = ?', [$sr['id']]) + ['co' => $co];
    }
    $fees = [];
    foreach ($db->fetchAll('SELECT company_id FROM partner_companies WHERE partner_id = ?', [$pid]) as $r) {
        $fees[(int) $r['company_id']] = 500.0;
    }
    PlatformFee::save($pid, $fees);

    $dsrs = [];
    foreach ($cfg['dsrs'] as $di => [$name, $zone, $vehicle]) {
        $dm = DeliveryMan::create($pid, ['name' => $name, 'phone' => sprintf('017991%d03%02d', $pi + 1, $di + 1), 'password' => PASS,
            'salary' => 0, 'daily_wage' => 600, 'status' => 'active']);
        $photo = "uploads/dsr/demo-{$cfg['key']}-dm{$di}.png";
        DemoImages::person($public . $photo, pick(['#0B4EA2', '#2E7D32', '#8E24AA', '#C62828']), true);
        $db->execute('UPDATE delivery_men SET photo_path = ?, zone = ?, vehicle_no = ? WHERE id = ?', [$photo, $zone, $vehicle, $dm['id']]);
        $dsrs[$di] = $db->fetch('SELECT * FROM delivery_men WHERE id = ?', [$dm['id']]);
    }

    // products with pictures
    $products = [];
    foreach ($PRODUCTS as $i => [$co, $name, $l1, $l2, $kind, $color, $unit, $per, $buy, $sell, $mrp, $cat]) {
        if ($cfg['products'] !== 'all' && !in_array($name, $cfg['products'], true)) {
            continue;
        }
        if (!in_array($co, array_column($srs, 'co'), true)) {
            continue;
        }
        $img = "uploads/products/demo-{$cfg['key']}-p{$i}.webp";
        DemoImages::product($public . $img, $kind, $color, $l1, $l2);
        $p = Product::create($pid, ['company_id' => $companyId[$co], 'category_id' => $catId[$cat], 'sku' => strtoupper($cfg['key'] . '-' . $co . '-' . ($i + 1)),
            'name' => $name, 'image_path' => $img, 'unit_type' => $unit, 'qty_per_unit' => $per, 'dealer_margin' => round(($sell / $buy - 1) * 100, 2),
            'price_mode' => 'margin', 'sell_price_unit' => null, 'mrp' => $mrp, 'status' => 'active']);
        $products[(int) $p['id']] = ['id' => (int) $p['id'], 'co' => $co, 'name' => $name, 'per' => $per, 'buy' => $buy, 'sell' => $sell, 'l1' => $l1];
    }

    // shops: SRs register them in their markets
    $shops = [];
    $names = $SHOP_NAMES;
    shuffle($names);
    for ($s = 0; $s < $cfg['shops']; $s++) {
        [$mk, $lat, $lng] = $cfg['markets'][$s % count($cfg['markets'])];
        $sr = $srs[$s % count($srs)];
        $r = Retailer::create($pid, (int) $sr['id'], ['name' => $names[$s % count($names)] . ($s >= count($names) ? ' ২' : ''),
            'phone' => sprintf('0186%d%06d', $pi + 1, 1000 + $s * 37), 'address' => $mk,
            'lat' => round($lat + (mt_rand(-900, 900) / 100000), 7), 'lng' => round($lng + (mt_rand(-900, 900) / 100000), 7)]);
        $db->execute('UPDATE retailers SET owner_name = ? WHERE id = ?', [$OWNERS[($s + $pi * 7) % count($OWNERS)], $r['id']]);
        $shops[] = ['id' => (int) $r['id'], 'market' => $s % count($cfg['markets'])];
    }

    $W[$pi] = compact('pid', 'uid', 'srs', 'dsrs', 'products', 'shops', 'cfg') + ['lots' => []];
    say("Partner {$cfg['name']} (#{$pid}): " . count($srs) . ' SR, ' . count($dsrs) . ' DSR, ' . count($products) . ' products, ' . count($shops) . ' shops');
}
$P = array_map(static fn(array $w): int => $w['pid'], $W);
stampDay($setupDay, $setupSince, $P, 10);
$db->execute('UPDATE salesmen SET joining_date = ? WHERE partner_id IN (' . implode(',', $P) . ')', [$setupDay]);

// ---------------------------------------------------------------------------------------------------------------
// Day by day
// ---------------------------------------------------------------------------------------------------------------
function receiveLot(array &$w, string $date, string $co, int $cartons, string $source, bool $short = false, int $expireDays = 240): void
{
    global $public, $COMPANIES;
    $db = Database::getInstance();
    $items = [];
    $rows = [];
    foreach ($w['products'] as $p) {
        if ($p['co'] !== $co) {
            continue;
        }
        $pcs = $p['per'] * max(10, $cartons + mt_rand(0, 8));
        $invoice = $short && count($items) === 0 ? $pcs + $p['per'] : $pcs; // first line came short by one carton
        $exp = $expireDays < 60 && count($items) === 1 ? $expireDays : $expireDays + mt_rand(0, 120);
        $items[] = ['product_id' => $p['id'], 'pcs' => $pcs, 'invoice_pcs' => $invoice, 'batch_no' => null, 'price_pc' => (float) $p['buy'],
            'expire_date' => date('Y-m-d', strtotime("{$date} +{$exp} days"))];
        $rows[] = [$p['l1'] . ' ' . '', intdiv($invoice, $p['per']) . ' ctn'];
    }
    if ($items === []) {
        return;
    }
    $no = 'CH-' . date('md', strtotime($date)) . mt_rand(10, 99);
    $photo = 'uploads/challans/demo-' . $w['cfg']['key'] . '-' . $co . '-' . date('md', strtotime($date)) . '.webp';
    DemoImages::challan($public . $photo, $COMPANIES[$co], $no, date('d/m/Y', strtotime($date)), $rows);
    $lot = Lot::create($w['pid'], ['company_id' => $GLOBALS['companyId'][$co], 'received_date' => $date, 'source' => $source, 'challan_no' => $no,
        'vehicle' => pick(['ঢাকা মেট্রো ন-21-3310', 'রাজশাহী ন-14-8801', 'চট্ট মেট্রো ট-11-2045']), 'received_by' => 'সাঈদ (গুদাম)',
        'challan_photo' => $photo, 'notes' => $short ? 'চালানের চেয়ে ১ কার্টন কম এসেছে' : null, 'items' => $items]);
    // whole-taka selling prices (the lot refreshes the dealer price from the margin)
    $db->execute('UPDATE products SET base_price = ROUND(base_price) WHERE partner_id = ?', [$w['pid']]);
    $w['lots'][$co][] = ['id' => (int) $lot['id'], 'date' => $date, 'value' => (float) ($lot['total'] ?? 0)];
}

/** A lot arrives on the day when the van needs more than the godown holds. */
function ensureStock(array &$w, string $date, int $tripId): void
{
    $need = [];
    foreach (Database::getInstance()->fetchAll('SELECT v.product_id, v.dispatched_pcs, p.stock_pcs FROM trip_van_stocks v JOIN products p ON p.id = v.product_id WHERE v.trip_id = ?', [$tripId]) as $r) {
        if ((int) $r['dispatched_pcs'] > (int) $r['stock_pcs'] - 10) {
            $p = $w['products'][(int) $r['product_id']];
            $need[$p['co']] = max($need[$p['co']] ?? 0, (int) ceil(((int) $r['dispatched_pcs'] - (int) $r['stock_pcs']) / $p['per']) + 40);
        }
    }
    foreach ($need as $co => $cartons) {
        receiveLot($w, $date, $co, max(45, $cartons), $co === 'bos' ? 'dealer' : pick(['company', 'company', 'hub']));
    }
}

/** SR takes orders at shops of today's market. */
function takeOrders(array &$w, array $sr, int $srIdx, string $date, int $dayIdx, int $base): void
{
    $cat = array_values(array_filter($w['products'], static fn(array $p): bool => $p['co'] === $sr['co']));
    $mk = ($dayIdx + $srIdx) % count($w['cfg']['markets']);
    $pool = array_values(array_filter($w['shops'], static fn(array $s): bool => $s['market'] === $mk));
    shuffle($pool);
    $n = min(count($pool), mt_rand(4, 6));
    for ($i = 0; $i < $n; $i++) {
        $chosen = $cat;
        shuffle($chosen);
        $items = [];
        foreach (array_slice($chosen, 0, mt_rand(2, min(4, count($chosen)))) as $p) {
            $pcs = chance(70) ? $p['per'] * mt_rand(1, 3) : max(6, intdiv($p['per'], 2));
            $f = chance(85) ? 1.0 : (chance(65) ? 1 + mt_rand(1, 3) / 100 : 1 - mt_rand(1, 2) / 100);
            $items[] = ['product_id' => $p['id'], 'pcs' => $pcs, 'total' => (float) ($pcs * max(1, round($p['sell'] * $f)))];
        }
        Order::save($sr, $pool[$i]['id'], $items, null, $base + $i * 1500 + mt_rand(0, 900));
    }
}

/** Partner makes the trips of a day: assign SR groups to DSRs, tick every product. Returns trip ids by DSR index. */
function makeTrips(array &$w, string $date, array $groups): array
{
    $trips = [];
    foreach ($groups as $di => $srIdx) {
        $ids = [];
        foreach ($srIdx as $si) {
            $sr = $w['srs'][$si];
            if (Database::getInstance()->fetch("SELECT id FROM orders WHERE sr_id = ? AND order_date = ? AND status = 'pending' AND trip_id IS NULL LIMIT 1", [$sr['id'], $date])) {
                Order::completeDay($sr, $date);
                $ids[] = (int) $sr['id'];
            }
        }
        if ($ids === []) {
            continue;
        }
        $t = Trip::assign($w['pid'], $date, $date, (int) $w['dsrs'][$di]['id'], $ids);
        foreach ($t['items'] as $it) {
            Trip::updateItem($w['pid'], (int) $t['id'], (int) $it['product_id'], null, true);
        }
        $trips[$di] = (int) $t['id'];
    }

    return $trips;
}

/** DSR visits every shop of the trip. $upto = how many stops to finish (null = all). */
function deliver(array &$w, int $di, int $tripId, ?int $upto = null): void
{
    $db = Database::getInstance();
    $dsr = $w['dsrs'][$di];
    $stops = array_column($db->fetchAll('SELECT DISTINCT retailer_id FROM orders WHERE trip_id = ? AND is_ready_sale = 0 ORDER BY retailer_id', [$tripId]), 'retailer_id');
    $dues = [];
    foreach (Due::all($w['pid']) as $r) {
        if ($r['settled'] && $r['state'] === 'approved') {
            $dues[$r['retailer_id']] = ($dues[$r['retailer_id']] ?? 0) + $r['remaining'];
        }
    }
    foreach ($stops as $k => $rid) {
        if ($upto !== null && $k >= $upto) {
            break;
        }
        $rid = (int) $rid;
        $orders = $db->fetchAll('SELECT * FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0', [$tripId, $rid]);
        $cancel = chance(6);
        $payload = ['orders' => [], 'damages' => [], 'paid' => 0.0, 'cancel_reason' => $cancel ? pick(['দোকান বন্ধ', 'দোকানদার মাল নেয়নি', 'টাকা নেই, পরে নেবে']) : ''];
        $bill = 0.0;
        foreach ($orders as $o) {
            $items = [];
            $sr = 0.0;
            foreach ($db->fetchAll('SELECT * FROM order_items WHERE order_id = ?', [$o['id']]) as $it) {
                $pcs = (int) $it['ordered_pcs'];
                if (!$cancel && chance(10)) {
                    $pcs -= max(1, intdiv($pcs, 3));
                }
                $items[] = ['product_id' => (int) $it['product_id'], 'pcs' => $pcs];
                $sr += $pcs * (float) $it['sr_rate_pc'];
            }
            $payload['orders'][] = ['id' => (int) $o['id'], 'cancelled' => $cancel, 'items' => $items];
            if (!$cancel) {
                $bill += round($sr, 2);
                if (chance(9)) {
                    $p = $db->fetch('SELECT id, COALESCE(NULLIF(base_price, 0), company_price) AS rate FROM products WHERE partner_id = ? AND company_id = ? ORDER BY RAND() LIMIT 1',
                        [$w['pid'], $o['company_id']]);
                    $pcs = mt_rand(1, 3);
                    $payload['damages'][] = ['product_id' => (int) $p['id'], 'pcs' => $pcs, 'order_id' => (int) $o['id']];
                    $bill -= round($pcs * (float) $p['rate'], 2);
                }
            }
        }
        $bill = max(0.0, round($bill, 2));
        if (!$cancel) {
            $roll = mt_rand(1, 100);
            $pay = $roll <= 72 ? $bill : ($roll <= 94 ? max(0, $bill - min(round($bill * 0.5, -1), mt_rand(30, 250) * 10)) : ($bill < 3000 ? 0 : $bill));
            $old = (float) ($dues[$rid] ?? 0);
            if ($old > 0 && chance(45)) {
                $pay += floor(min($old * 0.9, mt_rand(20, 100) * 10));
            }
            $payload['paid'] = round($pay, 2);
        }
        try {
            DsrDelivery::saveStop($dsr, $rid, $payload);
        } catch (Throwable $e) {
            $payload['paid'] = $cancel ? 0.0 : floor(max(0.0, $bill - 1));
            DsrDelivery::saveStop($dsr, $rid, $payload);
        }
    }
}

function spend(array $w, int $di, int $tripId): void
{
    $db = Database::getInstance();
    $list = [['oil', mt_rand(15, 30) * 10, pick(['চারঘাট পাম্প', 'বাঘা পাম্প', 'সরদহ মোড় পাম্প'])], ['food', mt_rand(8, 18) * 10, pick(['বাজারের হোটেল', 'চায়ের দোকান'])]];
    if (chance(40)) {
        $list[] = ['toll', 50, 'ব্রিজ টোল'];
    }
    if (chance(20)) {
        $list[] = ['load', 100, 'মাল তোলা লেবার'];
    }
    foreach ($list as [$type, $amt, $place]) {
        [$cat, $title] = TripSettlement::PARTNER_EXPENSES[$type];
        $db->execute('INSERT INTO trip_expenses (trip_id, dsr_id, title, category, amount, note) VALUES (?, ?, ?, ?, ?, ?)',
            [$tripId, $w['dsrs'][$di]['id'], $title, $cat, $amt, $place]);
    }
}

/** Partner answers the dues the DSR asked from the road: mostly yes, now and then no (goods come back). */
function decideDueRequests(array &$w, int $di, int $tripId, bool $askAll = true): void
{
    // the DSR taps "ask for approval" on every shop that has due (today's running trip: some still not asked)
    $due = Database::getInstance()->fetchAll(
        "SELECT retailer_id FROM orders WHERE trip_id = ? AND is_ready_sale = 0 AND status <> 'cancelled' GROUP BY retailer_id HAVING SUM(due_amount) > 0.004",
        [$tripId]
    );
    foreach ($due as $k => $r) {
        if ($askAll || $k % 2 === 0) {
            DueRequest::ask($w['dsrs'][$di], (int) $r['retailer_id']);
        }
    }
    if (!$askAll) {
        return; // running trip: the partner has not answered yet
    }
    foreach (Database::getInstance()->fetchAll("SELECT id, retailer_id FROM due_requests WHERE trip_id = ? AND status = 'pending'", [$tripId]) as $q) {
        if (chance(12)) {
            DueRequest::reject($w['pid'], (int) $q['id'], $w['uid'], pick(['সীমা পার হয়ে যাবে', 'আগের বাকি শোধ হয়নি']));
            DueRequest::markReturned($w['dsrs'][$di], (int) $q['retailer_id']);
        } else {
            DueRequest::approve($w['pid'], (int) $q['id'], $w['uid']);
        }
    }
}

/** DSR hands in cash (sometimes a little short) and the partner approves. */
function settle(array &$w, int $di, int $tripId, bool $approve = true): void
{
    decideDueRequests($w, $di, $tripId);
    $net = (int) round(TripSettlement::compute($tripId)['summary']['net_pay']);
    $short = chance(22) ? pick([100, 200, 50]) : 0;
    $note = $short ? pick(['খুচরা কম ছিল, কাল দেব', 'একটা দোকানে ভাংতি ছিল না']) : null;
    TripSettlement::submit($w['dsrs'][$di], notesFor(max(0, $net - $short)), $note);
    if ($approve) {
        TripSettlement::approve($w['pid'], $tripId, $w['uid'], []);
    }
}

function approveDues(array $w, int $keep = 0): void
{
    $pending = array_values(array_filter(Due::all($w['pid']), static fn(array $r): bool => $r['state'] === 'pending' && $r['settled']));
    foreach (array_slice($pending, $keep) as $r) {
        Due::approve($w['pid'], $r['id'], $w['uid']);
    }
}

function collectDues(array $w, int $n): void
{
    $byShop = [];
    foreach (Due::all($w['pid']) as $r) {
        if ($r['state'] === 'approved' && $r['settled'] && $r['remaining'] > 0) {
            $byShop[$r['retailer_id']] = ($byShop[$r['retailer_id']] ?? 0) + $r['remaining'];
        }
    }
    $shops = array_keys($byShop);
    shuffle($shops);
    foreach (array_slice($shops, 0, $n) as $rid) {
        $amt = min($byShop[$rid], (float) (mt_rand(3, 15) * 100));
        Due::collectShop($w['pid'], (int) $rid, $amt, pick(['cash', 'cash', 'bkash', 'nagad']), $w['uid']);
    }
}

function payCompanies(array $w, string $date, int $dayIdx): void
{
    foreach ($w['lots'] as $co => $lots) {
        if (($dayIdx + strlen($co)) % 3 !== 0) {
            continue;
        }
        $lot = end($lots);
        $owed = (float) Database::getInstance()->fetch('SELECT COALESCE(SUM(li.qty_pcs * li.company_price_per_pc), 0) AS v FROM lot_items li WHERE li.lot_id = ?', [$lot['id']])['v'];
        $amt = round(min($owed * 0.45, (float) (mt_rand(4, 12) * 10000)), -3);
        if ($amt < 1000) {
            continue;
        }
        $m = pick(['bank', 'bank', 'bkash', 'cash']);
        $ref = $m === 'bank' ? 'DBBL TRX ' . mt_rand(80000, 99999) : ($m === 'bkash' ? 'TRX ' . strtoupper(bin2hex(random_bytes(4))) : 'CASH-' . date('dm', strtotime($date)));
        CompanyLedger::addEntry($w['pid'], ['company_id' => $GLOBALS['companyId'][$co], 'type' => 'payment', 'side' => 'credit', 'amount' => $amt,
            'note' => CompanyLedger::METHODS[$m] . ' · ' . $ref, 'date' => $date, 'lot_id' => $lot['id']]);
    }
}

function warehouseSale(array $w, string $date, bool $home): void
{
    $db = Database::getInstance();
    $cat = ReadySale::products($w['pid']);
    shuffle($cat);
    $items = [];
    $total = 0.0;
    foreach (array_slice($cat, 0, mt_rand(2, 3)) as $p) {
        $pcs = min($p['available'], $home ? mt_rand(2, 6) : $p['qty_per_unit']);
        if ($pcs < 1) {
            continue;
        }
        $items[$p['id']] = ['pcs' => $pcs, 'rate' => $p['rate']];
        $total += $pcs * $p['rate'];
    }
    if ($items === []) {
        return;
    }
    $shop = $home ? null : pick($w['shops'])['id'];
    $paid = $home || chance(60) ? $total : floor($total * 0.6 / 100) * 100;
    $sale = ReadySale::sell($w['pid'], $w['uid'], ['retailer_id' => $shop, 'customer_name' => $home ? 'বাসার জন্য' : '', 'items' => $items, 'paid' => min($paid, $total)]);
    if ($date !== date('Y-m-d')) {
        $today = date('ymd');
        $d = date('ymd', strtotime($date));
        $db->execute('UPDATE ready_sales SET sale_date = ?, sale_code = REPLACE(sale_code, ?, ?) WHERE id = ?', [$date, $today, $d, $sale['id']]);
        $db->execute('UPDATE orders SET order_date = ?, order_code = REPLACE(order_code, ?, ?) WHERE ready_sale_id = ?', [$date, $today, $d, $sale['id']]);
    }
}

function attendance(array $w, string $date, bool $friday): void
{
    $db = Database::getInstance();
    foreach ($w['dsrs'] as $dsr) {
        $status = $friday ? 'holiday' : (chance(92) ? 'present' : 'half');
        $late = $status === 'present' && chance(25) ? mt_rand(5, 25) : 0;
        $at = $friday ? null : $date . ' ' . sprintf('%02d:%02d:00', 8 + intdiv(45 + $late + mt_rand(0, 10), 60), (45 + $late + mt_rand(0, 10)) % 60);
        [$lat, $lng] = $w['cfg']['office'];
        $db->execute("INSERT INTO dsr_attendance (partner_id, dsr_id, work_date, status, source, checked_in_at, lat, lng, accuracy_m, distance_m, late_min)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)", [$w['pid'], $dsr['id'], $date, $status, $friday ? 'manual' : 'qr', $at,
            $friday ? null : $lat + 0.0002, $friday ? null : $lng + 0.0001, $friday ? null : mt_rand(8, 25), $friday ? null : mt_rand(10, 60), $late]);
    }
}

function closeDay(array $w, string $date): void
{
    $c = DayClosing::forDate($w['pid'], $date);
    if ($c['counts']['trips'] === 0 || $c['counts']['settled'] < $c['counts']['trips']) {
        return;
    }
    $gap = (float) $c['cash']['diff'];
    $gap = round($gap, 2);
    DayClosing::close($w['pid'], $date, $gap < -0.004 ? 'dm' : ($gap > 0.004 ? 'adv' : 'none'), $w['uid']);
}

foreach ($W as $pi => &$w) {
    $cfg = $w['cfg'];
    $days = $cfg['days'];
    say("— {$cfg['name']}: {$days} days");
    for ($k = $days - 1; $k >= 0; $k--) {
        $date = date('Y-m-d', strtotime("{$today} -{$k} days"));
        $isToday = $k === 0;
        $friday = date('N', strtotime($date)) === '5';
        $dayIdx = $days - 1 - $k;
        $since = sqlNow();

        // stock arrives: a big first lot, a refill a week later, and today one company's lot came a carton short
        if ($dayIdx === 0) {
            foreach (array_unique(array_column($w['products'], 'co')) as $co) {
                receiveLot($w, $date, $co, 60, $co === 'bos' ? 'dealer' : 'company', false, $co === 'pran' ? 25 : 240);
            }
        } elseif ($dayIdx === 6 && !$friday) {
            foreach (array_unique(array_column($w['products'], 'co')) as $co) {
                receiveLot($w, $date, $co, 45, $co === 'bos' ? 'dealer' : (chance(30) ? 'hub' : 'company'));
            }
        } elseif ($dayIdx === 7 && $friday) {
            foreach (array_unique(array_column($w['products'], 'co')) as $co) {
                receiveLot($w, date('Y-m-d', strtotime("{$date} +1 day")), $co, 45, 'company');
            }
        }
        if ($isToday && $pi === 0) {
            receiveLot($w, $date, 'pran', 30, 'company', true);
        }

        attendance($w, $date, $friday);
        if ($friday) {
            stampDay($date, $since, [$w['pid']]);
            continue;
        }

        // morning: SR orders (today: until a little before now)
        $base = $isToday ? time() - 3 * 3600 : strtotime($date . ' 09:00:00');
        foreach ($w['srs'] as $si => $sr) {
            takeOrders($w, $sr, $si, $date, $dayIdx, $base + $si * 300);
        }

        if (!$isToday) {
            $trips = makeTrips($w, $date, $cfg['groups']);
            foreach ($trips as $di => $tid) {
                ensureStock($w, $date, $tid);
                Trip::dispatch($w['pid'], $tid);
                deliver($w, $di, $tid);
                spend($w, $di, $tid);
                settle($w, $di, $tid);
            }
            approveDues($w, $k <= 2 ? 1 : 0);
            if ($dayIdx > 2) {
                collectDues($w, mt_rand(1, 3));
            }
            payCompanies($w, $date, $dayIdx);
            if ($dayIdx % 3 === 1) {
                warehouseSale($w, $date, chance(40));
            }
            if ($dayIdx === 3) {
                DsrMonitor::addEntry($w['pid'], (int) $w['dsrs'][1]['id'], 'advance', 1000, $date, 'নগদ · বাজার খরচ', $w['uid']);
            }
            if ($dayIdx === 9 && isset($w['dsrs'][2])) {
                DsrMonitor::addEntry($w['pid'], (int) $w['dsrs'][2]['id'], 'advance', 500, $date, 'বিকাশ', $w['uid']);
            }
            if ($dayIdx === 8) {
                DsrMonitor::addEntry($w['pid'], (int) $w['dsrs'][0]['id'], 'over', 300, $date, 'আগের বাকি আদায় বেশি · বোনাস', $w['uid']);
            }
            closeDay($w, $date);
            stampDay($date, $since, [$w['pid']]);
            continue;
        }

        // ---- today: the day is still running ----
        $groups = $cfg['groups'];
        $last = count($groups) - 1;
        $lastSrs = $groups[$last];
        if (count($lastSrs) > 1) {
            // the last SR of the last van has not finished taking orders yet → shows as waiting on the memo page
            $groups[$last] = array_slice($lastSrs, 0, -1);
        }
        $trips = makeTrips($w, $date, $groups);
        foreach ($trips as $di => $tid) {
            if ($di === $last && $pi === 0) {
                continue;                 // loaded, not gone yet (out-for-delivery page)
            }
            ensureStock($w, $date, $tid);
            Trip::dispatch($w['pid'], $tid);
            if ($di === 0) {
                deliver($w, $di, $tid, 3);    // on the road: 3 shops done
                decideDueRequests($w, $di, $tid, false); // a due or two asked, the rest still waiting for the DSR to ask (shows the button)
                $sql = 'INSERT INTO dsr_locations (partner_id, dsr_id, recorded_at, lat, lng, accuracy_m, battery) VALUES (?, ?, ?, ?, ?, ?, ?)';
                [$lat, $lng] = $cfg['office'];
                for ($i = 0; $i < 24; $i++) {
                    Database::getInstance()->execute($sql, [$w['pid'], $w['dsrs'][$di]['id'], date('Y-m-d H:i:s', time() - (24 - $i) * 300),
                        $lat + $i * 0.0006 + mt_rand(-5, 5) / 100000, $lng + $i * 0.0004 + mt_rand(-5, 5) / 100000, mt_rand(6, 20), 80 - $i]);
                }
            } else {
                deliver($w, $di, $tid);       // back at the godown, cash handed in, partner still has to check it
                spend($w, $di, $tid);
                settle($w, $di, $tid, false);
            }
        }
        foreach ($w['srs'] as $si => $sr) {
            [$lat, $lng] = $cfg['markets'][($dayIdx + $si) % count($cfg['markets'])] ? array_slice($cfg['markets'][($dayIdx + $si) % count($cfg['markets'])], 1) : $cfg['office'];
            for ($i = 0; $i < 10; $i++) {
                Database::getInstance()->execute('INSERT INTO sr_locations (partner_id, sr_id, recorded_at, lat, lng, accuracy_m, battery) VALUES (?, ?, ?, ?, ?, ?, ?)',
                    [$w['pid'], $sr['id'], date('Y-m-d H:i:s', time() - (10 - $i) * 900), $lat + mt_rand(-300, 300) / 100000, $lng + mt_rand(-300, 300) / 100000, mt_rand(6, 25), 90 - $i * 2]);
            }
        }
        if ($pi === 0) {
            warehouseSale($w, $date, false);
            warehouseSale($w, $date, true);
        }
    }
}
unset($w);

// ---------------------------------------------------------------------------------------------------------------
say('');
say('Demo ready. Password for every account: ' . PASS . ' (every app account also opens with PIN 1234)');
foreach ($PARTNERS as $pi => $cfg) {
    say("  {$cfg['name']}  partner login: {$cfg['phone']}  (/partner/login)");
    foreach ($cfg['srs'] as $si => [$co, $name]) {
        say(sprintf('     SR  %-16s %s', $name, sprintf('017991%d02%02d', $pi + 1, $si + 1)));
    }
    foreach ($cfg['dsrs'] as $di => [$name]) {
        say(sprintf('     DSR %-16s %s', $name, sprintf('017991%d03%02d', $pi + 1, $di + 1)));
    }
    say("     ডিলার {$cfg['dealer']['name']}  {$cfg['dealer']['phone']}");
}
