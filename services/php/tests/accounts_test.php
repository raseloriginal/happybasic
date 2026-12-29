<?php

/**
 * Delivery / stock / due / settlement money rules, run through the real models.
 *
 *   php services/php/tests/accounts_test.php
 *
 * Works on a throw-away copy of the configured database (hb_test_<random>), with every pending migration applied.
 * The copy is dropped at the end; the real database is only read. Local use only.
 */

declare(strict_types=1);

$root = str_replace('\\', '/', dirname(__DIR__, 3));
require $root . '/services/php/core/App.php';
Core\App::boot(servicePath: $root . '/services/php', rootPath: $root);

use App\Models\{Analytics, AnalyticsTabs, DayClosing, DeliveryMan, DsrDelivery, Due, DueRequest, Lot, Order, PartnerDashboard, Product, Retailer, Stock, Trip, TripSettlement};
use Core\Database;

$cfg = config('database');
$name = 'hb_test_' . bin2hex(random_bytes(4));
$bin = is_dir('C:/xampp/mysql/bin') ? 'C:/xampp/mysql/bin/' : '';
putenv('MYSQL_PWD=' . $cfg['password']);
$conn = sprintf('-h%s -P%d -u%s', $cfg['host'], $cfg['port'], $cfg['username']);
$run = static function (string $cmd): void {
    exec($cmd . ' 2>&1', $out, $code);
    if ($code !== 0) {
        fwrite(STDERR, implode("\n", $out) . "\n");
        exit(1);
    }
};

$db = Database::getInstance();
$applied = array_flip(array_column($db->fetchAll('SELECT filename FROM schema_migrations'), 'filename'));
$dump = sys_get_temp_dir() . "/{$name}.sql";
$admin = new PDO("mysql:host={$cfg['host']};port={$cfg['port']}", $cfg['username'], $cfg['password'], [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
$admin->exec("CREATE DATABASE `{$name}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci");
register_shutdown_function(static function () use ($admin, $name, $dump): void {
    $admin->exec("DROP DATABASE IF EXISTS `{$name}`");
    @unlink($dump);
});
$run("\"{$bin}mysqldump\" {$conn} --single-transaction --skip-lock-tables --result-file=\"{$dump}\" {$cfg['database']}");
$run("\"{$bin}mysql\" {$conn} --default-character-set=utf8mb4 {$name} < \"{$dump}\"");
foreach (glob($root . '/database/migrations/*.sql') as $file) {
    if (!isset($applied[basename($file)])) {
        $run("\"{$bin}mysql\" {$conn} --default-character-set=utf8mb4 {$name} < \"{$file}\"");
        echo 'migrated copy: ' . basename($file) . "\n";
    }
}
$pdo = new PDO("mysql:host={$cfg['host']};port={$cfg['port']};dbname={$name};charset=utf8mb4", $cfg['username'], $cfg['password'],
    [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC, PDO::ATTR_EMULATE_PREPARES => false]);
$pdo->exec("SET time_zone = '" . date('P') . "'");
(new ReflectionProperty(Database::class, 'pdo'))->setValue($db, $pdo);
if ($db->fetch('SELECT DATABASE() AS d')['d'] !== $name) {
    exit("Not on the test copy, stopping.\n");
}
// The checks below own "today": move the copy's own trips of today out of the way
$pdo->exec("DELETE FROM day_closings WHERE close_date = CURDATE()");
$pdo->exec("UPDATE trips SET trip_date = '2001-01-01' WHERE trip_date = CURDATE()");
$pdo->exec("UPDATE orders SET order_date = '2001-01-01' WHERE order_date >= CURDATE() - INTERVAL 1 DAY");
$pdo->exec("UPDATE ready_sales SET sale_date = '2001-01-01' WHERE sale_date = CURDATE()");

function one(string $sql, array $args = []): mixed
{
    $r = Database::getInstance()->fetch($sql, $args);

    return $r === null ? null : array_values($r)[0];
}

function phone(): string
{
    return '017' . random_int(10000000, 99999999);
}

/** One partner's van day: product (cost 80, dealer 100), shops, orders at 105, delivery, settlement. */
final class Van
{
    public int $uid;
    public array $sr;
    public array $dsr;
    public int $p;
    public int $trip = 0;

    public function __construct(public int $pid)
    {
        $this->uid = (int) one('SELECT user_id FROM partners WHERE id = ?', [$pid]);
        $this->sr = Database::getInstance()->fetch(
            'SELECT s.* FROM salesmen s JOIN partner_companies pc ON pc.partner_id = s.partner_id AND pc.company_id = s.company_id AND pc.is_active = 1
             WHERE s.partner_id = ? AND s.deleted_at IS NULL LIMIT 1',
            [$pid]
        );
        $x = Product::create($pid, ['company_id' => (int) $this->sr['company_id'], 'category_id' => (int) one("SELECT id FROM categories WHERE status = 'active' AND deleted_at IS NULL LIMIT 1"),
            'name' => 'ZZ ' . bin2hex(random_bytes(4)), 'image_path' => null, 'unit_type' => 'Carton', 'qty_per_unit' => 10, 'dealer_margin' => 25,
            'price_mode' => 'margin', 'sell_price_unit' => null, 'mrp' => 120, 'status' => 'active']);
        $this->p = (int) $x['id'];
        $this->lot(80, 1000);
        $this->newDsr();
    }

    public function newDsr(): void
    {
        $x = DeliveryMan::create($this->pid, ['name' => 'ZZ DM', 'phone' => phone(), 'password' => 'x1234567', 'salary' => 0, 'daily_wage' => 0, 'status' => 'active']);
        $this->dsr = Database::getInstance()->fetch('SELECT * FROM delivery_men WHERE id = ?', [$x['id']]);
    }

    public function lot(float $cost, int $qty, array $extra = []): array
    {
        return Lot::create($this->pid, ['company_id' => (int) $this->sr['company_id'], 'received_date' => date('Y-m-d'), 'notes' => null,
            'items' => [['product_id' => $this->p, 'pcs' => $qty, 'price_pc' => $cost, 'expire_date' => date('Y-m-d', strtotime('+1 year'))] + $extra]]);
    }

    public function shop(): int
    {
        return (int) Retailer::create($this->pid, (int) $this->sr['id'], ['name' => 'ZZ shop', 'phone' => phone(), 'address' => 'x',
            'lat' => 24.1 + random_int(1, 900000) / 1e6, 'lng' => 88.1 + random_int(1, 900000) / 1e6])['id'];
    }

    public function order(int $shop, int $pcs, float $rate = 105, ?int $at = null): void
    {
        Order::save($this->sr, $shop, [['product_id' => $this->p, 'pcs' => $pcs, 'total' => $pcs * $rate]], null, $at ?? time(), true);
    }

    public function go(?int $load = null, ?string $orderDate = null, ?callable $beforeDispatch = null): self
    {
        $orderDate ??= date('Y-m-d');
        Database::getInstance()->execute('INSERT IGNORE INTO sr_order_days (sr_id, order_date) VALUES (?, ?)', [$this->sr['id'], $orderDate]);
        $t = Trip::assign($this->pid, $orderDate, date('Y-m-d'), (int) $this->dsr['id'], [(int) $this->sr['id']]);
        $this->trip = (int) $t['id'];
        foreach ($t['items'] as $it) {
            Trip::updateItem($this->pid, $this->trip, (int) $it['product_id'], (int) $it['product_id'] === $this->p ? $load : null, true);
        }
        if ($beforeDispatch) {
            $beforeDispatch();
        }
        Trip::dispatch($this->pid, $this->trip);

        return $this;
    }

    public function save(int $shop, int $pcs, float $paid, int $damage = 0, bool $cancel = false, bool $credit = true): void
    {
        $orders = Database::getInstance()->fetchAll('SELECT id FROM orders WHERE trip_id = ? AND retailer_id = ? AND is_ready_sale = 0', [$this->trip, $shop]);
        DsrDelivery::saveStop($this->dsr, $shop, [
            'orders' => array_map(fn(array $x): array => ['id' => (int) $x['id'], 'cancelled' => $cancel, 'items' => [['product_id' => $this->p, 'pcs' => $cancel ? 0 : $pcs]]], $orders),
            'damages' => $damage ? [['order_id' => 0, 'product_id' => $this->p, 'pcs' => $damage]] : [],
            'paid' => $paid, 'cancel_reason' => $cancel ? 'Shop Closed' : '', 'use_credit' => $credit,
        ]);
    }

    public function damage(int $shop, int $pcs): void
    {
        DsrDelivery::saveDamages($this->dsr, $shop, $pcs ? [['product_id' => $this->p, 'pcs' => $pcs]] : []);
    }

    public function readySale(int $shop, int $pcs): float
    {
        return DsrDelivery::readySale($this->dsr, ['retailer_id' => $shop, 'new_retailer' => null, 'items' => [['product_id' => $this->p, 'pcs' => $pcs]]])['total'];
    }

    public function due(int $shop, bool $ok = true): void
    {
        $q = DueRequest::ask($this->dsr, $shop);
        $ok ? DueRequest::approve($this->pid, (int) $q['id'], $this->uid) : DueRequest::reject($this->pid, (int) $q['id'], $this->uid, '');
    }

    public function net(): float
    {
        return TripSettlement::compute($this->trip)['summary']['net_pay'];
    }

    /** Hands in the money and settles. */
    public function settle(float $cash, array $in = []): array
    {
        $this->submit($cash);

        return TripSettlement::approve($this->pid, $this->trip, $this->uid, $in);
    }

    public function submit(float $cash): array
    {
        $notes = [];
        $left = (int) $cash;
        foreach (TripSettlement::NOTES as $v) {
            $notes[(string) $v] = intdiv($left, $v);
            $left %= $v;
        }

        return TripSettlement::submit($this->dsr, $notes);
    }

    public function stop(int $shop): array
    {
        foreach (DsrDelivery::stops(DsrDelivery::activeTrip((int) $this->dsr['id'])) as $s) {
            if ($s['id'] === (string) $shop) {
                return $s;
            }
        }
        throw new RuntimeException('no stop');
    }

    public function stock(): array
    {
        return [(int) one('SELECT stock_pcs FROM products WHERE id = ?', [$this->p]), (int) one('SELECT SUM(remaining_pcs) FROM lot_items WHERE product_id = ?', [$this->p])];
    }

    /** @return array{0:int, 1:float, 2:float} pieces, sales, profit */
    public function sales(string $basis = 'order', ?string $date = null): array
    {
        $date ??= date('Y-m-d');
        $r = Analytics::breakdown($this->pid, $date, $date, ['company' => null, 'category' => null, 'product' => $this->p, 'sr' => null, 'dsr' => null, 'basis' => $basis], 'product')[0] ?? null;

        return $r ? [$r['pcs'], $r['sales'], $r['profit']] : [0, 0.0, 0.0];
    }

    public function charged(): float
    {
        return (float) one("SELECT COALESCE(SUM(amount), 0) FROM dsr_adjustments WHERE dsr_id = ? AND kind = 'short'", [$this->dsr['id']]);
    }
}

$pass = 0;
$fail = 0;
function check(string $what, mixed $got, mixed $want): void
{
    global $pass, $fail;
    $ok = json_encode($got) === json_encode($want) || (is_numeric($got) && is_numeric($want) && abs($got - $want) < 0.005);
    $ok ? $pass++ : $fail++;
    if (!$ok) {
        echo "  FAIL {$what}: got " . json_encode($got, JSON_UNESCAPED_UNICODE) . ', want ' . json_encode($want, JSON_UNESCAPED_UNICODE) . "\n";
    }
}

/** Runs $f and returns the refusal text ('' = it went through). */
function refused(callable $f): string
{
    try {
        $f();
    } catch (App\Support\HttpError $e) {
        return $e->getMessage();
    }

    return '';
}

$only = $argv[1] ?? '';
function test(string $name, callable $f): void
{
    global $fail, $only;
    if ($only !== '' && !str_contains($name, $only)) {
        return;
    }
    $before = $fail;
    try {
        $f();
    } catch (Throwable $e) {
        $fail++;
        echo '  ERROR ' . get_class($e) . ': ' . $e->getMessage() . ' @ ' . basename($e->getFile()) . ':' . $e->getLine() . "\n";
    }
    echo ($fail === $before ? 'ok   ' : 'FAIL ') . $name . "\n";
}

// Two partners that can sell (an SR of an active company)
[$A, $B] = array_map('intval', array_column($db->fetchAll(
    "SELECT DISTINCT p.id FROM partners p JOIN salesmen s ON s.partner_id = p.id AND s.deleted_at IS NULL
     JOIN partner_companies pc ON pc.partner_id = p.id AND pc.company_id = s.company_id AND pc.is_active = 1 ORDER BY p.id DESC LIMIT 2"
), 'id'));

test('full cycle', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go();
    $v->save($s, 10, 1050);
    DsrDelivery::addExpense($v->dsr, ['title' => 'x', 'category' => 'Fuel', 'amount' => 50.0, 'note' => null]);
    check('net', $v->net(), 1000);
    $v->settle(1000);
    check('stock', $v->stock(), [990, 990]);
    check('sales', $v->sales(), [10, 1000.0, 200.0]);
    check('no charge', $v->charged(), 0);
    check('approve twice', refused(fn() => TripSettlement::approve($v->pid, $v->trip, $v->uid)) !== '', true);
});

test('dispatch can be undone', function () use ($A, $B): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->lot(90, 50);
    $v->order($s, 1010); // more than the first lot holds
    $lots = fn(): array => array_map('intval', array_column(Database::getInstance()->fetchAll('SELECT remaining_pcs FROM lot_items WHERE product_id = ? ORDER BY id', [$v->p]), 'remaining_pcs'));
    $v->go();
    check('taken', [$v->stock(), $lots()], [[40, 40], [0, 40]]);
    check('other partner', refused(fn() => Trip::undoDispatch($B, $v->trip)) !== '', true);

    $t = Trip::undoDispatch($A, $v->trip);
    check('back in the lots', [$v->stock(), $lots()], [[1050, 1050], [1000, 50]]);
    check('pending, unticked', [$t['status_key'], $t['items'][0]['checked'], one('SELECT dispatched_at FROM trips WHERE id = ?', [$v->trip])], ['pending', false, null]);
    check('twice', refused(fn() => Trip::undoDispatch($A, $v->trip)) !== '', true);
    check('dm has no trip', DsrDelivery::activeTrip((int) $v->dsr['id']), null);
    check('stock not returned twice', $v->stock(), [1050, 1050]);

    $again = function (int $load) use ($A, $v): void {
        Trip::updateItem($A, $v->trip, $v->p, $load, true);
        Trip::dispatch($A, $v->trip);
    };
    $again(1020);
    check('sent again', $v->stock(), [30, 30]);
    $no = fn(): bool => refused(fn() => Trip::undoDispatch($A, $v->trip)) !== '';

    $v->save($s, 1010, 1010 * 105);
    check('after delivery', $no(), true);
    DsrDelivery::resetStop($v->dsr, $s);
    $v->save($s, 0, 0, 0, true);
    check('after a cancelled stop', $no(), true);
    DsrDelivery::resetStop($v->dsr, $s);
    DsrDelivery::addExpense($v->dsr, ['title' => 'x', 'category' => 'Fuel', 'amount' => 50.0, 'note' => null]);
    check('after an expense', $no(), true);
    Database::getInstance()->execute('DELETE FROM trip_expenses WHERE trip_id = ?', [$v->trip]);
    check('clean again', refused(fn() => Trip::undoDispatch($A, $v->trip)), '');
    $again(1020);
    $v->readySale($v->shop(), 2);
    check('after a ready sale', $no(), true);
    $v->save($s, 1010, 1010 * 105);
    $v->submit($v->net());
    check('in review', $no(), true);
    TripSettlement::approve($A, $v->trip, $v->uid, []);
    check('settled', [$no(), $v->stock()], [true, [38, 38]]);
});

test('deleted records are kept', function () use ($A): void {
    $v = new Van($A);
    $v->order($v->shop(), 10);
    $o = (int) one('SELECT MAX(id) FROM orders WHERE sr_id = ?', [$v->sr['id']]);
    Order::partnerDelete($A, $o);
    check('gone from orders', one('SELECT COUNT(*) FROM orders WHERE id = ?', [$o]), 0);
    check('memo and items kept', [one("SELECT COUNT(*) FROM deleted_records WHERE table_name = 'orders' AND row_id = ?", [$o]),
        one("SELECT COUNT(*) FROM deleted_records WHERE table_name = 'order_items' AND JSON_EXTRACT(data, '$.order_id') = ?", [$o])], [1, 1]);
});

test('part delivery, due, goods back', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go();
    $v->save($s, 6, 200);
    check('needs approval', refused(fn() => $v->submit(200)) !== '', true);
    $v->due($s);
    $v->settle(200);
    check('stock', $v->stock(), [994, 994]);
    check('due', Due::shopBalances($A, 0, $s)[$s], 430);
});

test('damage above the bill becomes credit for the next bill', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 1);
    $v->go();
    $v->save($s, 1, 0, 3); // bill 105, damage 300
    check('net never below zero', $v->net(), 0);
    check('credit not usable before settling', $v->stop($s)['credit'], 0);
    $v->settle(0);
    $v->newDsr();
    $v->order($s, 5);
    $v->go();
    check('credit shown', $v->stop($s)['credit'], 195);
    $v->save($s, 5, 330); // 525 − 195
    check('net', $v->net(), 330);
    check('no due', $v->stop($s)['due_amount'], 0);
    $v->settle(330);
    $v->newDsr();
    $v->order($s, 1);
    $v->go();
    check('credit used up', $v->stop($s)['credit'], 0);
    $v->save($s, 1, 105, 0, false, false);
});

test('an app that does not know credit keeps the full bill', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 1);
    $v->go();
    $v->save($s, 1, 0, 3);
    $v->settle(0);
    $v->newDsr();
    $v->order($s, 5);
    $v->go();
    $v->save($s, 5, 525, 0, false, false);
    check('net', $v->net(), 525);
    check('credit kept', $v->stop($s)['credit'], 195);
});

test('damage on a cancelled order does not cut the cash', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 5);
    $v->go();
    $v->save($s, 0, 0, 3, true);
    check('net', $v->net(), 0);
    $v->settle(0);
    check('claim to company', (float) one("SELECT SUM(credit) FROM company_ledger WHERE ref_type = 'damage_claim' AND ref_id = ?", [$v->trip]), 240);
});

test('damage changed after delivery', function () use ($A): void {
    $v = new Van($A);
    [$a, $b, $c] = [$v->shop(), $v->shop(), $v->shop()];
    foreach ([$a, $b, $c] as $s) {
        $v->order($s, 10);
    }
    $v->go();
    $v->save($a, 10, 0); // all due, then damage 200
    $v->damage($a, 2);
    check('due falls', $v->stop($a)['due_amount'], 850);
    check('net 0', $v->net(), 0);
    $v->save($b, 10, 1050); // all paid, then damage 200: the money is still with the DM
    $v->damage($b, 2);
    check('cash stays', $v->net(), 1050);
    check('200 is the shop\'s', $v->stop($b)['advance'], 200);
    $v->save($b, 10, 1050, 2);
    check('saving again keeps it', [$v->net(), $v->stop($b)['advance']], [1050.0, 200.0]);
    $v->save($c, 10, 850, 2); // damage removed: shop owes 200 more
    $v->damage($c, 0);
    check('net only what was paid', $v->net(), 1900);
    check('new due', $v->stop($c)['due_amount'], 200);
    check('due must be approved', refused(fn() => $v->submit(1900)) !== '', true);
    DsrDelivery::resetStop($v->dsr, $b);
    check('reset clears credit', $v->stop($b)['advance'], 0);
});

test('missing goods need a decision', function () use ($A): void {
    $mk = function () use ($A): Van {
        $v = new Van($A);
        $s = $v->shop();
        $v->order($s, 20);
        $v->go();
        $v->save($s, 10, 1050);
        $v->submit(1050);

        return $v;
    };
    $v = $mk();
    $ap = fn(array $in) => TripSettlement::approve($v->pid, $v->trip, $v->uid, $in + ['returns' => [$v->p => 5]]);
    check('asks', refused(fn() => $ap([])) !== '', true);
    $ded = Analytics::deductions($A, date('Y-m-d'), date('Y-m-d'))['missing'];
    $r = $ap(['missing_fix' => 'dm']);
    check('charged at dealer price', [$r['missing_pcs'], $v->charged()], [5, 500.0]);
    check('stock', $v->stock(), [985, 985]);
    check('report: 5 × (80 − 100)', Analytics::deductions($A, date('Y-m-d'), date('Y-m-d'))['missing'] - $ded, -100);
    $v = $mk();
    $before = DayClosing::forDate($A, date('Y-m-d'));
    $ap = fn(array $in) => TripSettlement::approve($v->pid, $v->trip, $v->uid, $in + ['returns' => [$v->p => 5]]);
    $ap(['missing_fix' => 'loss']);
    $after = DayClosing::forDate($A, date('Y-m-d'));
    check('no charge', $v->charged(), 0);
    check('profit falls by cost', $after['pnl']['net_profit'] - $before['pnl']['net_profit'], -400);
    check('shown as missing', $after['cash']['missing'] - $before['cash']['missing'], 500);
    check('rate adjustment untouched', $after['cash']['stock_rate_adj'], $before['cash']['stock_rate_adj']);
});

test('sold goods cannot come back to stock', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go();
    $v->save($s, 10, 1050);
    check('refused', refused(fn() => $v->settle(1050, ['returns' => [$v->p => 1]])) !== '', true);
    check('stock', $v->stock(), [990, 990]);
});

test('partner lowers the damage', function () use ($A): void {
    foreach ([['dm', 100.0], [null, 100.0], ['loss', 0.0]] as [$fix, $want]) {
        $v = new Van($A);
        $s = $v->shop();
        $v->order($s, 10);
        $v->go();
        $v->save($s, 10, 850, 2);
        $p0 = DayClosing::forDate($A, date('Y-m-d'))['pnl']['net_profit'];
        $v->settle(850, ['damage_amount' => 100, 'damage_fix' => $fix]);
        check("charge {$fix}", $v->charged(), $want);
        // shop got 200; company pays half the claim (80); the DM pays 100 or nobody does. Before: est. claim 160, loss 40
        check("profit {$fix}", DayClosing::forDate($A, date('Y-m-d'))['pnl']['net_profit'] - $p0, $want > 0 ? 20 : -80);
    }
});

test('old due belongs to one partner', function () use ($A, $B): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go();
    $v->save($s, 10, 0);
    $v->due($s);
    $v->settle(0);
    $u = new Van($B);
    $u->order($s, 5);
    $u->go();
    check('other partner sees none', $u->stop($s)['existing_due'], 0);
    check('other partner cannot collect', refused(fn() => $u->save($s, 5, 1575)) !== '', true);
    $u->save($s, 5, 525);
    $u->settle(525);
    $v->newDsr();
    $v->order($s, 2);
    $v->go();
    check('DSR does not see the old due', $v->stop($s)['existing_due'], 0);
    check('DSR cannot collect it', refused(fn() => $v->save($s, 2, 210 + 400)) !== '', true);
    $v->save($s, 2, 210);
    check('net', $v->net(), 210);
    $oid = (int) one('SELECT id FROM orders WHERE partner_id = ? AND retailer_id = ? AND due_amount > 0', [$A, $s]);
    Due::collect($A, $oid, 1050, $v->uid);
    $v->settle(210);
    check('all paid', Due::shopBalances($A, 0, $s)[$s], 0);
    check('global balance agrees', (float) one('SELECT due_balance FROM retailers WHERE id = ?', [$s]), 0);
});

test('godown page counts van goods once', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go(30);
    $v->save($s, 10, 1050);
    $v->readySale($s, 8);
    $row = array_values(array_filter(Stock::products($A), fn(array $x): bool => $x['id'] === $v->p))[0];
    check('van', $row['van'], 12);
    check('days left', $row['days_left'], 970 / (18 / 7));
    check('net', $v->net(), 1850);
});

test('short load is announced', function () use ($A): void {
    $v = new Van($A);
    [$a, $b] = [$v->shop(), $v->shop()];
    $v->order($a, 10);
    $v->order($b, 10);
    $v->go(15);
    check('both warned', [$v->stop($a)['van_short'], $v->stop($b)['van_short'], $v->stop($a)['companies'][0]['items'][0]['van_need']], [true, true, 20]);
    $v->save($a, 10, 1050);
    check('after first', [$v->stop($a)['van_short'], $v->stop($b)['companies'][0]['items'][0]['qty']], [false, 5]);
});

test('ready sale uses the price at dispatch', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go(20, null, fn() => $v->lot(100, 100)); // new cost 100 → dealer 125
    check('memo rate stays', $v->stop($s)['companies'][0]['items'][0]['base_rate'], 100);
    check('ready sale', $v->readySale($s, 1), 125);
});

test('goods taken back lower the sale', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go();
    $v->save($s, 10, 0);
    $v->due($s);
    $v->settle(0);
    $day = DayClosing::forDate($A, date('Y-m-d'))['pnl'];
    $dash = PartnerDashboard::stats($A, date('Y-m-d'), date('Y-m-d'))['delivered'];
    $oid = (int) one('SELECT id FROM orders WHERE trip_id = ?', [$v->trip]);
    Due::takeBack($A, $oid, [$v->p => 4], $v->uid);
    check('sales', $v->sales(), [6, 600.0, 120.0]);
    check('stock', $v->stock(), [994, 994]);
    check('dashboard', PartnerDashboard::stats($A, date('Y-m-d'), date('Y-m-d'))['delivered'] - $dash, -420);
    check('closed day unchanged', DayClosing::forDate($A, date('Y-m-d'))['pnl'], $day);
    Due::undo($A, $oid);
    check('undo', [$v->sales(), $v->stock()], [[10, 1000.0, 200.0], [990, 990]]);
});

test('migration backfills goods taken back before', function () use ($A, $pdo, $root): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go();
    $v->save($s, 10, 0);
    $v->due($s);
    $v->settle(0);
    $oid = (int) one('SELECT id FROM orders WHERE trip_id = ?', [$v->trip]);
    Due::takeBack($A, $oid, [$v->p => 4], $v->uid);
    $pdo->exec("UPDATE order_items SET back_pcs = 0, back_cost = 0 WHERE order_id = {$oid}");
    $sql = file_get_contents($root . '/database/migrations/026_accounts_fixes.sql');
    $pdo->exec(substr($sql, strpos($sql, 'UPDATE `order_items` oi')));
    check('sales', $v->sales(), [6, 600.0, 120.0]);
});

test('sale by order day or by delivery day', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $y = date('Y-m-d', strtotime('-1 day'));
    $v->order($s, 10, 105, strtotime('-1 day'));
    $v->go(null, $y);
    $v->save($s, 10, 1050);
    $v->settle(1050);
    check('order day', [$v->sales('order', $y)[0], $v->sales('order')[0]], [10, 0]);
    check('delivery day', [$v->sales('delivery', $y)[0], $v->sales('delivery')[0]], [0, 10]);
    $f = ['company' => null, 'category' => null, 'product' => null, 'sr' => null, 'dsr' => null, 'basis' => 'delivery'];
    $t = date('Y-m-d');
    // day closing is never rewritten, so goods taken back later are the only difference
    $back = (float) one('SELECT COALESCE(SUM(oi.back_pcs * oi.base_rate_pc), 0) FROM order_items oi JOIN orders o ON o.id = oi.order_id JOIN trips t ON t.id = o.trip_id WHERE t.partner_id = ? AND t.trip_date = ?', [$A, $t]);
    check('report = day closing', Analytics::totals($A, $t, $t, $f)['sales'] + $back, DayClosing::forDate($A, $t)['pnl']['delivered_base']);
    foreach (['products', 'srs', 'dsrs', 'shops'] as $tab) {
        check("tab {$tab}", count(AnalyticsTabs::$tab($A, $y, $t, $f)) > 0, true);
    }
    check('chart', count(Analytics::series($A, $y, $t, $f)), 2);
    check('weekday', count(Analytics::breakdown($A, $t, $t, $f, 'weekday')), 1);
});

test('paisa is not a gap', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 3, 104.5);
    $v->go();
    $v->save($s, 3, 313.5);
    check('submit', $v->submit(313)['diff'], 0);
    $r = TripSettlement::approve($A, $v->trip, $v->uid, ['cash_received' => 314]);
    check('approve', $r['cash_diff'], 0);
});

test('refused due: refund is recorded', function () use ($A): void {
    $v = new Van($A);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go();
    $v->save($s, 10, 500);
    $v->due($s, false);
    $r = TripSettlement::compute($v->trip)['refunds'];
    check('waiting', [$r[0]['amount'], $r[0]['done']], [500.0, false]);
    check('blocked', refused(fn() => $v->submit(0)) !== '', true);
    DueRequest::markReturned($v->dsr, $s);
    check('done', TripSettlement::compute($v->trip)['refunds'][0]['done'], true);
    $v->settle(0);
    check('stock', $v->stock(), [1000, 1000]);
});

test('lot edit and delete', function () use ($A): void {
    $v = new Van($A);
    $l = $v->lot(80, 100, ['invoice_pcs' => 110, 'batch_no' => 'B1']);
    $row = ['product_id' => $v->p, 'pcs' => 90, 'price_pc' => 80.0, 'expire_date' => date('Y-m-d', strtotime('+1 year'))];
    $q = "SELECT CONCAT(invoice_pcs, '/', batch_no) FROM lot_items WHERE lot_id = ?";
    Lot::update($A, $l['id'], ['received_date' => date('Y-m-d'), 'items' => [$row]]);
    check('kept', one($q, [$l['id']]), '110/B1');
    Lot::update($A, $l['id'], ['received_date' => date('Y-m-d'), 'items' => [$row + ['invoice_pcs' => 95, 'batch_no' => 'B2']]]);
    check('changed', one($q, [$l['id']]), '95/B2');
    Lot::delete($A, $l['id']);
    $s = $v->shop();
    $v->order($s, 10);
    $v->go();
    $v->save($s, 0, 0, 0, true);
    $v->settle(0);
    $first = (int) one('SELECT lot_id FROM lot_items WHERE product_id = ?', [$v->p]);
    check('used lot is not deletable', Lot::find($A, $first)['deletable'], false);
    check('clear refusal', refused(fn() => Lot::delete($A, $first)) !== '', true);
});

test('day closing keeps short and excess apart', function () use ($A, $pdo): void {
    $today = date('Y-m-d');
    $mk = function (float $cash) use ($A): Van {
        $v = new Van($A);
        $s = $v->shop();
        $v->order($s, 10);
        $v->go();
        $v->save($s, 10, 1050);
        $v->settle($cash);

        return $v;
    };
    $clear = fn() => $pdo->exec("UPDATE trips SET trip_date = '2001-01-02' WHERE trip_date = CURDATE()");
    $clear();
    $a = $mk(950);
    $b = $mk(1150);
    $c = DayClosing::forDate($A, $today)['cash'];
    check('both shown', [$c['short'], $c['over'], $c['diff']], [-100.0, 100.0, 0.0]);
    check('none refused', refused(fn() => DayClosing::close($A, $today, 'none', $a->uid)) !== '', true);
    check('one answer refused', refused(fn() => DayClosing::close($A, $today, 'dm', $a->uid)) !== '', true);
    DayClosing::close($A, $today, 'dm', $a->uid, 'adv');
    check('charged', [$a->charged(), $b->charged()], [100.0, 0.0]);
    DayClosing::reopen($A, $today);
    check('reopen', $a->charged(), 0);
    DayClosing::close($A, $today, 'loss', $a->uid, 'baki');
    check('loss in report', Analytics::deductions($A, $today, $today)['gap'], 100);
    DayClosing::reopen($A, $today);
    // one-sided days still take the single answer older apps send
    $clear();
    $mk(1150);
    check('excess: dm refused', refused(fn() => DayClosing::close($A, $today, 'dm', $a->uid)) !== '', true);
    DayClosing::close($A, $today, 'adv', $a->uid);
    DayClosing::reopen($A, $today);
    $clear();
    $d = $mk(950);
    DayClosing::close($A, $today, 'dm', $a->uid);
    check('short only', $d->charged(), 100);
    DayClosing::reopen($A, $today);
    $clear();
    $mk(1050);
    DayClosing::close($A, $today, 'none', $a->uid);
    DayClosing::reopen($A, $today);
});

test('deadlock is retried', function () use ($db): void {
    $n = 0;
    $r = $db->transaction(function () use (&$n): string {
        if (++$n < 3) {
            $e = new PDOException('Deadlock found');
            $e->errorInfo = ['40001', 1213, 'Deadlock found'];
            throw $e;
        }

        return 'done';
    });
    check('third try', [$r, $n], ['done', 3]);
});

test('settled trips of the real data still add up', function () use ($db): void {
    $bad = 0;
    foreach ($db->fetchAll("SELECT t.id, s.net_payable FROM trips t JOIN trip_settlements s ON s.trip_id = t.id WHERE t.status = 'settled' AND s.missing_cost IS NULL") as $r) {
        $bad += abs(TripSettlement::compute((int) $r['id'])['summary']['net_pay'] - (float) $r['net_payable']) > 0.01 ? 1 : 0;
    }
    check('net payable', $bad, 0);
});

echo "\n{$pass} checks passed, {$fail} failed\n";
exit($fail > 0 ? 1 : 0);
