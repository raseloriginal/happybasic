<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Models\DayClosing;
use App\Support\Bn;

$c = $closing;
$p = $c['partner'];
$cnt = $c['counts'];
$cash = $c['cash'];
$pnl = $c['pnl'];
$trips = $c['trips'];
$srRows = $c['sr_oc'];
$variances = $c['variances'];

$money = static fn(float $v): string => Bn::money($v, true);
$signed = static fn(float $v): string => Bn::signedMoney($v, true);
$moneyCompact = static fn(float $v): string => '৳' . Bn::smartNum($v);
$signedCompact = static fn(float $v): string => ($v >= 0 ? '+৳' : '−৳') . Bn::smartNum(abs($v));

$prevDate = date('Y-m-d', strtotime($date . ' -1 day'));
$nextDate = date('Y-m-d', strtotime($date . ' +1 day'));
$today = date('Y-m-d');

$hasTrips = $cnt['trips'] > 0;
$allSettled = $hasTrips && $cnt['in_review'] === 0 && $cnt['dispatched'] === 0;
$noneSubmitted = $hasTrips && $cnt['settled'] === 0 && $cnt['in_review'] === 0;
$diff = (float) $cash['diff'];
$isShort = !$noneSubmitted && $diff < -0.004;
$isExcess = !$noneSubmitted && $diff > 0.004;
$isMatched = !$noneSubmitted && !$isShort && !$isExcess;

$diffLabel = $noneSubmitted ? 'জমা বাকি' : ($isShort ? 'কম' : ($isExcess ? 'বেশি' : 'মিলেছে'));
$diffClass = $noneSubmitted ? 'is-warn' : ($isShort ? 'is-danger' : ($isExcess ? 'is-warn' : 'is-ok'));
$diffBadge = $noneSubmitted ? 'badge-warning' : ($isShort ? 'badge-danger' : ($isExcess ? 'badge-warning' : 'badge-success'));

$expNote = $cash['expense_categories'] !== []
    ? implode(', ', $cash['expense_categories'])
    : 'কোনো খরচ নেই';

$receivedNote = $allSettled
    ? 'আপনি গুনে কনফার্ম করেছেন'
    : ($cnt['settled'] > 0
        ? Bn::num((int) $cnt['settled']) . 'টি সেটেল্ড' . ($cnt['in_review'] > 0 ? ' · ' . Bn::num((int) $cnt['in_review']) . 'টি কনফার্ম বাকি' : '') . ($cnt['dispatched'] > 0 ? ' · ' . Bn::num((int) $cnt['dispatched']) . 'টি রাস্তায়' : '')
        : ($cnt['in_review'] > 0 ? 'DM জমা দিয়েছে (কনফার্ম বাকি)' : 'এখনো জমা হয়নি'));

$partnerSubParts = array_values(array_filter([
    $p['address'] !== '' ? $p['address'] : null,
    $p['area'] !== '' && mb_stripos($p['address'], $p['area']) === false ? $p['area'] : null,
]));
$partnerSubtitle = ($partnerSubParts !== [] ? implode(', ', $partnerSubParts) . ' · ' : '') . config('app.name', 'HappyBasic') . ' Smart Partner';

// Cash breakdown rows shared between screen ledger and print sheet
$cashRows = [
    [
        'label' => 'গুদাম থেকে মাল বের',
        'note' => 'বিক্রির রেটে · ' . Bn::num((int) $cnt['trips']) . 'টি ট্রিপ',
        'amount' => (float) $cash['goods_out'],
        'sign' => 'base',
    ],
    [
        'label' => 'ভালো মাল ফেরত',
        'note' => $cash['return_pcs'] > 0
            ? ($allSettled ? 'গুদাম স্টকে ফিরেছে · ' : 'ফেরত আনুমানিক · ') . Bn::num((int) $cash['return_pcs']) . ' পিস'
            : 'কোনো ফেরত নেই',
        'amount' => -(float) $cash['goods_return'],
        'sign' => 'minus',
    ],
];
if ((float) $cash['missing'] >= 0.01) {
    $cashRows[] = [
        'label' => 'হারানো মাল',
        'note' => Bn::num((int) $cash['missing_pcs']) . ' পিস ভ্যান থেকে ফেরত আসেনি',
        'amount' => -(float) $cash['missing'],
        'sign' => 'minus',
    ];
}
if (abs((float) $cash['stock_rate_adj']) >= 0.01) {
    $cashRows[] = [
        'label' => 'রেট / ফেরত সমন্বয়',
        'note' => 'মেমোর দাম আর লোডের দামের পার্থক্য',
        'amount' => (float) $cash['stock_rate_adj'],
        'sign' => (float) $cash['stock_rate_adj'] >= 0 ? 'plus' : 'minus',
    ];
}
$cashRows[] = [
    'label' => 'ড্যামেজ',
    'note' => $cash['damage'] > 0 ? 'ডেলিভারিতে বাদ · কোম্পানি খাতায় ক্লেইম' : 'কোনো ড্যামেজ নেই',
    'amount' => -(float) $cash['damage'],
    'sign' => 'minus',
];
if ((float) $cash['credit_used'] >= 0.01) {
    $cashRows[] = ['label' => 'দোকানের আগের জমা কাটা', 'note' => 'আগের বাড়তি ড্যামেজ / অগ্রিম এই বিলে বাদ', 'amount' => -(float) $cash['credit_used'], 'sign' => 'minus'];
}
if ((float) $cash['shop_advance'] >= 0.01) {
    $cashRows[] = ['label' => 'দোকানের অগ্রিম', 'note' => 'বিলের চেয়ে বেশি নেওয়া · পরের বিলে কাটবে', 'amount' => (float) $cash['shop_advance'], 'sign' => 'plus'];
}
$cashRows[] = [
    'label' => 'নতুন বাকি দেওয়া',
    'note' => $cnt['due_shops'] > 0
        ? Bn::num((int) $cnt['due_shops']) . 'টি দোকান' . ($allSettled ? ' · পার্টনার অনুমোদিত' : '')
        : 'কোনো নতুন বাকি নেই',
    'amount' => -(float) $cash['new_due'],
    'sign' => 'minus',
];
$cashRows[] = [
    'label' => 'SR কমিশন',
    'note' => 'রেটের কমে বিক্রি',
    'amount' => -(float) $cash['sr_commission'],
    'sign' => 'minus',
];
$cashRows[] = [
    'label' => 'SR ওভার',
    'note' => 'রেটের বেশিতে বিক্রি',
    'amount' => (float) $cash['sr_over'],
    'sign' => 'plus',
];
$cashRows[] = [
    'label' => 'আগের বাকি আদায়',
    'note' => $cnt['prior_due_shops'] > 0 ? Bn::num((int) $cnt['prior_due_shops']) . 'টি দোকান থেকে' : 'কোনো আদায় নেই',
    'amount' => (float) $cash['prior_due'],
    'sign' => 'plus',
];
$cashRows[] = [
    'label' => 'DM খরচ',
    'note' => $expNote,
    'amount' => -(float) $cash['expenses'],
    'sign' => 'minus',
];

// Variance summary text (for both screen callout and print footer box)
$varianceItems = [];
foreach ($variances as $v) {
    $vAmt = $moneyCompact(abs((float) $v['diff']));
    $vDir = (float) $v['diff'] < 0 ? 'কম এসেছে' : 'বেশি এসেছে';
    $vText = "{$vAmt} {$vDir} (ট্রিপ " . Bn::num((int) $v['seq']) . " · {$v['dsr']})";
    if (!empty($v['note'])) {
        $vText .= ' · নোট: ' . $v['note'];
    }
    $varianceItems[] = $vText;
}
if ($cnt['dispatched'] > 0) {
    $varianceItems[] = Bn::num((int) $cnt['dispatched']) . 'টি ট্রিপ এখনো রাস্তায় (' . $moneyCompact((float) $cash['unsubmitted']) . ' জমা বাকি)';
}
if ($cnt['in_review'] > 0) {
    $varianceItems[] = Bn::num((int) $cnt['in_review']) . 'টি ট্রিপ পার্টনার কনফার্ম বাকি';
}
?>

<?php $this->section('topbar_actions'); ?>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>

<?php
$gap = $noneSubmitted ? 0.0 : $diff;
$short = $noneSubmitted ? 0.0 : (float) $cash['short'];
$over = $noneSubmitted ? 0.0 : (float) $cash['over'];
$hasGap = abs($gap) >= 0.01 || $short < -0.004 || $over > 0.004;
$closed = $lock !== null;
$fixGroups = [];
if ($short < -0.004) {
    $fixGroups['short'] = [$short, 'কম এসেছে', ['dm' => ['DM-এর নামে লিখুন', 'যার ট্রিপে কম, তার বেতনের খাতায় শর্ট হিসেবে যাবে'], 'loss' => ['খরচ হিসেবে লিখুন', 'দিনের লাভ থেকে বাদ যাবে']]];
}
if ($over > 0.004) {
    $fixGroups['over'] = [$over, 'বেশি এসেছে', ['baki' => ['আগের বাকি থেকে এসেছে', 'কোনো দোকান বাকি দিয়েছে কিন্তু অ্যাপে তোলা হয়নি'], 'adv' => ['দোকানের অগ্রিম', 'পরের অর্ডারে কাটবে']]];
}
$shortTrips = array_values(array_filter($trips, static fn(array $t): bool => $t['cash_diff'] !== null && abs((float) $t['cash_diff']) >= 0.01));
$canClose = $allSettled && !$closed;
$lossGap = $closed && $lock['gap_fix'] === 'loss' ? (float) ($lock['short_amount'] ?? $lock['gap_amount']) : 0.0;
$profit = (float) $pnl['net_profit'] + $lossGap;
$expected = (float) $cash['expected'];
$received = (float) $cash['received'] + ($noneSubmitted ? 0 : 0);

// Money bridge: goods out → … → expected cash
$steps = [];
foreach ($cashRows as $i => $r) {
    $steps[] = ['l' => $r['label'], 's' => $r['note'], 'v' => (float) $r['amount'], 'k' => $i === 0 ? 'start' : ''];
}
if (($c['warehouse']['paid'] ?? 0) > 0) {
    $steps[] = ['l' => 'গুদাম থেকে রেডি সেল', 's' => Bn::digits((string) $c['warehouse']['count']) . 'টি বিক্রি · নগদ পাওয়া', 'v' => (float) $c['warehouse']['paid'], 'k' => ''];
}
$shown = array_sum(array_column($steps, 'v'));
if (abs($expected - $shown) >= 0.5) {
    $steps[] = ['l' => 'রেডি সেল ও অন্যান্য', 's' => 'ভ্যান থেকে সরাসরি বিক্রি ইত্যাদি', 'v' => round($expected - $shown, 2), 'k' => ''];
}
$steps[] = ['l' => 'হাতে আসার কথা', 's' => 'সিস্টেমের হিসাব', 'v' => $expected, 'k' => 'total'];
$steps[] = ['l' => 'আসলে হাতে এলো', 's' => $noneSubmitted ? 'DM-রা এখনো জমা দেয়নি' : ($allSettled ? 'আপনি গুনে কনফার্ম করেছেন' : 'এ পর্যন্ত কনফার্ম হওয়া'), 'v' => $noneSubmitted ? 0.0 : (float) $cash['received'], 'k' => 'total'];
$bmax = 1.0;
$run = 0.0;
foreach ($steps as $i => $st) {
    if ($st['k'] !== '') {
        $a0 = 0.0;
        $b0 = $st['v'];
        $run = $st['v'];
    } else {
        $a0 = $run;
        $b0 = $run + $st['v'];
        $run = $b0;
    }
    $steps[$i]['lo'] = min($a0, $b0);
    $steps[$i]['w'] = abs($b0 - $a0);
    $bmax = max($bmax, $a0, $b0);
}
$statusT = $closed ? '✓ দিন বন্ধ · ' . Bn::digits(date('h:i A', strtotime((string) $lock['closed_at']))) : (!$hasTrips ? 'আজ কোনো ট্রিপ নেই' : (!$allSettled ? 'ভ্যানের হিসাব বাকি' : ($hasGap ? 'মিলছে না · ' . $money(max(abs($gap), abs($short), $over)) : 'বন্ধ করার জন্য তৈরি')));
$statusTone = $closed ? 'ok' : (!$allSettled || $hasGap ? 'danger' : 'info');
?>
<div class="dc-screen dcx" data-date="<?= e($date) ?>" data-fixes="<?= e(implode(',', array_keys($fixGroups))) ?>">
    <div class="dcx-top">
        <p class="page-sub"><?= e(Bn::fullDate($date)) ?> · গুদাম থেকে যা বের হলো, তার প্রতিটা টাকা কোথায় গেল</p>
        <span class="dcx-nav">
            <a href="<?= e(url('/partner/day-closing?date=' . $prevDate)) ?>" aria-label="আগের দিন">‹</a>
            <form method="GET" action="<?= e(url('/partner/day-closing')) ?>" data-spa-get><b><?= e(Bn::date($date)) ?></b><input type="date" name="date" value="<?= e($date) ?>" max="<?= e($today) ?>" data-auto-submit aria-label="তারিখ"></form>
            <?php if ($date < $today): ?><a href="<?= e(url('/partner/day-closing?date=' . $nextDate)) ?>" aria-label="পরের দিন">›</a><?php else: ?><span>›</span><?php endif; ?>
        </span>
        <?php if ($hasTrips): ?><button type="button" class="dcx-inv" data-print-page>🖨 দিনের ইনভয়েস</button><?php endif; ?>
        <span class="dcx-status tone-box-<?= $statusTone ?>"><?= e($statusT) ?></span>
    </div>

    <?php if (!$hasTrips): ?>
        <div class="stl-note">এই দিনে কোনো ট্রিপ নেই।</div>
    <?php else: ?>

    <?php if (!$allSettled): ?>
    <section class="dcx-warn tone-box-warn"><b>⏳ সব ভ্যানের হিসাব এখনো শেষ হয়নি</b>
        <span><?= Bn::num((int) $cnt['dispatched']) ?>টি রাস্তায় · <?= Bn::num((int) $cnt['in_review']) ?>টি কনফার্ম বাকি · সব কনফার্ম হলে দিন বন্ধ করা যাবে</span>
        <a href="<?= e(url('/partner/settlements?date=' . $date)) ?>" class="mm-go">ভ্যানের হিসাব ›</a></section>
    <?php elseif ($hasGap && !$closed): ?>
    <section class="dcx-gap">
        <div class="dcx-gap-h"><h2>হিসাব মিলছে না</h2></div>
        <span><?php foreach ($shortTrips as $t): ?><?= e(Bn::digits($t['code'])) ?> (<?= e($t['dsr']) ?>) জমার কথা <?= $money((float) $t['expected_cash']) ?>, দিয়েছে <?= $money((float) $t['received_cash']) ?><?= $t['dsr_note'] ? '। DM-এর নোট: “' . e($t['dsr_note']) . '”' : '' ?>। <?php endforeach; ?></span>
        <span class="dcx-gap-q">দিন বন্ধ করার আগে <?= count($fixGroups) > 1 ? 'দুটোর জন্যই একটা করে' : 'একটা' ?> বাছুন:</span>
        <?php foreach ($fixGroups as $g => [$amt, $title, $opts]): ?>
        <div class="dcx-gap-h"><span><?= $title ?></span><b><?= $money(abs($amt)) ?></b></div>
        <div class="dcx-fixes"><?php foreach ($opts as $k => [$t, $d]): ?><button type="button" class="dcx-fix" data-fix="<?= $k ?>" data-group="<?= $g ?>" aria-pressed="false"><b><?= $t ?></b><small><?= $d ?></small></button><?php endforeach; ?></div>
        <?php endforeach; ?>
    </section>
    <?php endif; ?>

    <section class="dcx-card">
        <div class="dcx-h"><h2>1 · টাকা মিলান</h2><small>উপর থেকে নিচে পড়ুন · লাল = বাদ, সবুজ = যোগ</small></div>
        <div class="dcx-bridge">
            <?php foreach ($steps as $b): $k = $b['k']; $tone = $k !== '' ? 'brand' : ($b['v'] >= 0 ? 'ok' : 'danger'); ?>
            <div class="dcx-bs is-<?= $tone ?><?= $k === 'start' ? ' is-start' : '' ?><?= $k === 'total' ? ' is-total' : '' ?>">
                <span class="dcx-bi"><?= $k === 'start' ? '▶' : ($k === 'total' ? '=' : ($b['v'] >= 0 ? '+' : '−')) ?></span>
                <span class="dcx-bt"><b><?= e($b['l']) ?></b><small><?= e($b['s']) ?></small></span>
                <span class="dcx-bar"><i style="left: <?= number_format($b['lo'] / $bmax * 100, 2, '.', '') ?>%; width: <?= number_format(max($b['w'] / $bmax * 100, .6), 2, '.', '') ?>%"></i></span>
                <b class="dcx-bv"><?= $k !== '' ? $money($b['v']) : $signed($b['v']) ?></b>
            </div>
            <?php endforeach; ?>
        </div>
        <div class="dcx-eq">
            <div><small>= হাতে আসার কথা</small><b><?= $money($expected) ?></b></div>
            <div><small>আসলে হাতে এলো</small><b><?= $noneSubmitted ? '—' : $money((float) $cash['received']) ?></b></div>
            <div class="tone-box-<?= $noneSubmitted ? 'warn' : ($hasGap ? ($closed ? 'warn' : 'danger') : 'ok') ?>"><small><?= $noneSubmitted ? 'জমা বাকি' : ($short < -0.004 && $over > 0.004 ? 'কম ' . $money(abs($short)) . ' · বেশি ' . $money($over) : ($hasGap ? ($gap < 0 ? 'কম এসেছে' : 'বেশি এসেছে') : 'মিলেছে ✓')) ?></small><b><?= $money(abs($gap)) ?></b></div>
        </div>
    </section>
    <section class="dcx-card">
        <div class="dcx-h"><h2>2 · কোন DM কত জমা দিল</h2></div>
        <div class="dcx-dms">
            <?php foreach ($trips as $t):
                $df = $t['received_cash'] !== null ? (float) $t['cash_diff'] : null;
                $bad = $df !== null && abs($df) >= 0.01;
                $tone = $df === null ? 'warn' : ($bad ? 'danger' : 'ok');
                $cut = (float) $t['return_base'] + (float) $t['damage'] + (float) $t['new_due'] + (float) $t['expense'];
                $pct = $t['received_cash'] !== null && (float) $t['expected_cash'] > 0 ? min(100, (float) $t['received_cash'] / (float) $t['expected_cash'] * 100) : 0;
            ?>
            <article class="dcx-dm">
                <div class="dcx-dm-h">
                    <span class="dcx-dm-av"><?= e(mb_substr($t['dsr'], 0, 1)) ?></span>
                    <span class="dcx-dm-n"><b><?= e($t['dsr']) ?></b><small>ট্রিপ <?= e(Bn::digits((string) $t['seq'])) ?></small></span>
                    <span class="dcx-dm-pill is-<?= $tone ?>"><?= $df === null ? 'জমা বাকি' : ($bad ? $signed($df) : '✓ মিলেছে') ?></span>
                </div>
                <div class="dcx-dm-got">
                    <small>জমা দিল</small>
                    <div><b class="<?= $bad ? 'is-bad' : '' ?>"><?= $t['received_cash'] !== null ? $money((float) $t['received_cash']) : '—' ?></b><span>/ <?= $money((float) $t['expected_cash']) ?></span></div>
                    <span class="dcx-pbar"><i class="is-<?= $tone ?>" style="width: <?= number_format($pct, 1, '.', '') ?>%"></i></span>
                </div>
                <div class="dcx-dm-3">
                    <span><small>মাল বের</small><b><?= $money((float) $t['load_base']) ?></b></span>
                    <span><small>বাদ</small><b class="tone-danger">−<?= $money($cut) ?></b></span>
                    <span><small>বাকি আদায়</small><b class="tone-ok">+<?= $money((float) $t['prior_due']) ?></b></span>
                </div>
            </article>
            <?php endforeach; ?>
        </div>
    </section>

    <?php $coRows = $c['companies'] ?? []; ?>
    <section class="dcx-card">
        <div class="dcx-h"><h2>কোম্পানি অনুযায়ী অর্ডার ও ডেলিভারি</h2><small>কোম্পানিতে ক্লিক করলে প্রোডাক্ট তালিকা দেখাবে</small></div>
        <?php if ($coRows === []): ?>
            <p class="text-muted">এই দিনে কোনো অর্ডার নেই।</p>
        <?php else: ?>
            <div class="dcx-sr dcx-sr-h"><span>কোম্পানি</span><span>অর্ডার</span><span>ডেলিভারি</span><span>বাকি</span></div>
            <?php foreach ($coRows as $i => $co): $left = $co['ordered'] - $co['delivered']; ?>
                <button type="button" class="dcx-sr dcx-co" data-co-open="<?= $i ?>" style="width:100%;text-align:left;background:none;border:0;cursor:pointer">
                    <span><b><?= e($co['name']) ?></b><small><?= Bn::num(count($co['items'])) ?>টি প্রোডাক্ট</small></span>
                    <span><?= $money((float) $co['ordered']) ?></span>
                    <span class="tone-ok"><?= $money((float) $co['delivered']) ?></span>
                    <span class="<?= $left > 0.004 ? 'tone-danger' : '' ?>"><?= $left > 0.004 ? $money($left) : '—' ?></span>
                </button>
            <?php endforeach; ?>
        <?php endif; ?>
    </section>
    <?php foreach ($coRows as $i => $co): ?>
    <div class="modal-overlay" id="coModal<?= $i ?>" aria-hidden="true">
        <div class="modal-panel" role="dialog" aria-modal="true">
            <div class="modal-head">
                <h2 class="section-title"><?= e($co['name']) ?> · <?= e(Bn::digits(date('d M Y', strtotime($date)))) ?></h2>
                <button type="button" class="icon-btn" data-modal-close aria-label="বন্ধ করুন">✕</button>
            </div>
            <div class="modal-body" style="overflow-x:auto">
                <table class="table">
                    <thead><tr><th>প্রোডাক্ট</th><th class="text-right">লোড পিস</th><th class="text-right">অর্ডার টাকা</th><th class="text-right">ডেলিভারি পিস</th><th class="text-right">ডেলিভারি টাকা</th></tr></thead>
                    <tbody>
                    <?php foreach ($co['items'] as $it): ?>
                        <tr><td><?= e($it['product']) ?></td>
                            <td class="text-right tabular"><?= Bn::num($it['loaded_pcs']) ?></td>
                            <td class="text-right tabular"><?= $money((float) $it['ordered_amt']) ?></td>
                            <td class="text-right tabular"><?= Bn::num($it['delivered_pcs']) ?></td>
                            <td class="text-right tabular"><?= $money((float) $it['delivered_amt']) ?></td></tr>
                    <?php endforeach; ?>
                    </tbody>
                    <tfoot><tr><th>মোট</th><th></th><th class="text-right tabular"><?= $money((float) $co['ordered']) ?></th><th></th><th class="text-right tabular"><?= $money((float) $co['delivered']) ?></th></tr></tfoot>
                </table>
            </div>
        </div>
    </div>
    <?php endforeach; ?>

    <div class="dcx-two">
        <section class="dcx-card">
            <div class="dcx-h"><h2>SR ওভার / কমিশন · আজ</h2></div>
            <div class="dcx-sr dcx-sr-h"><span>SR</span><span>ওভার</span><span>কমিশন</span><span>নিট</span></div>
            <?php foreach ($srRows as $x): ?>
                <div class="dcx-sr"><span><b><?= e($x['sr_name']) ?></b><small>বিক্রি <?= $money((float) $x['sales_sr']) ?></small></span>
                    <span class="tone-ok"><?= $x['over'] > 0 ? '+' . $money((float) $x['over']) : '—' ?></span>
                    <span class="tone-danger"><?= $x['commission'] > 0 ? '−' . $money((float) $x['commission']) : '—' ?></span>
                    <b class="<?= $x['net_oc'] >= 0 ? 'tone-ok' : 'tone-danger' ?>"><?= $signed((float) $x['net_oc']) ?></b></div>
            <?php endforeach; ?>
            <?php if ($srRows === []): ?><p class="muted small">আজ কোনো SR বিক্রি নেই।</p><?php endif; ?>
            <small class="muted">নিট মাস শেষে SR-এর বেতনের সাথে সমন্বয় হবে</small>
        </section>
        <section class="dcx-card">
            <div class="dcx-h"><h2>3 · আজকের লাভ</h2><small>যা ডেলিভারি হয়েছে তার উপর · কেনা দাম লট থেকে</small></div>
            <?php foreach (array_filter([
                ['ডেলিভারি হওয়া মালের বিক্রি (রেটে)', $money((float) $pnl['delivered_base']), ''],
                ['কেনা দাম বাদে মার্জিন (গড় ' . Bn::digits((string) $pnl['margin_pct']) . '%)', $money((float) $pnl['gross_margin']), 'tone-ok'],
                ['DM খরচ', '−' . $money((float) $pnl['expenses']), 'tone-danger'],
                (float) $pnl['damage_net'] > 0.004 ? ['ড্যামেজ (ক্লেইম বাদে)', '−' . $money((float) $pnl['damage_net']), 'tone-danger'] : null,
                abs((float) $pnl['missing_net']) > 0.004 ? ['হারানো মাল' . ((float) $pnl['missing_net'] < 0 ? ' (DM-এর নামে লেখা, কেনা দাম বাদে)' : ' (কেনা দামে)'), $signed(-(float) $pnl['missing_net']), (float) $pnl['missing_net'] > 0 ? 'tone-danger' : 'tone-ok'] : null,
                ['Happy ফি (প্রতি লাখে ' . $money((float) ($pnl['avg_fee_rate'] ?? 0)) . ')', '−' . $money((float) $pnl['platform_fee']), 'tone-danger'],
            ]) as [$l, $v, $cls]): ?>
                <div class="dcx-pl"><span><?= $l ?></span><b class="<?= $cls ?>"><?= $v ?></b></div>
            <?php endforeach; ?>
            <?php if ($lossGap): ?><div class="dcx-pl"><span>ক্যাশ গরমিল (খরচ হিসেবে)</span><b class="tone-danger"><?= $signed($lossGap) ?></b></div><?php endif; ?>
            <div class="dcx-pl is-total"><span>আজকের নিট লাভ</span><b><?= $signed($profit) ?></b></div>
        </section>
    </div>

    <section class="dcx-close <?= $closed ? 'is-closed' : ($canClose && !$hasGap ? 'is-ready' : '') ?>" data-close-box>
        <div><b><?= $closed ? 'আজকের দিন বন্ধ হয়েছে' : 'দিন বন্ধ করুন' ?></b>
            <small data-close-sub><?= $closed ? 'হিসাব লক · বদলাতে হলে “আবার খুলুন” চাপুন' : (!$allSettled ? 'আগে সব ভ্যানের হিসাব কনফার্ম করুন' : ($hasGap ? 'আগে উপরের গরমিলের একটা সমাধান বাছুন' : 'সব ট্রিপ সেটেল্ড · হিসাব মিলেছে')) ?></small></div>
        <span class="dcx-close-act">
            <?php if ($closed): ?>
                <a class="bk-sec" target="_blank" rel="noopener" href="https://wa.me/?text=<?= rawurlencode('ডে-ক্লোজিং ' . Bn::fullDate($date) . ' · ' . ($p['name'] ?? '') . "\nগুদাম থেকে বের " . $money((float) $cash['goods_out']) . "\nহাতে এলো " . $money((float) $cash['received']) . "\nআজকের নিট লাভ " . $signed($profit)) ?>">📲 রিপোর্ট WhatsApp-এ</a>
                <button type="button" class="bk-sec" data-dc-reopen>আবার খুলুন</button>
            <?php else: ?><button type="button" class="stl-confirm" data-dc-close data-ready="<?= $canClose ? 1 : 0 ?>" <?= $canClose && !$hasGap ? '' : 'disabled' ?>>দিন বন্ধ করুন</button><?php endif; ?>
        </span>
    </section>
    <?php endif; ?>
</div>

<!-- =======================================================================
     PRINT-ONLY A4 DAY CLOSING SHEET (Matches formal Day Closing voucher)
     ======================================================================= -->
<section class="dc-print" aria-label="ডে ক্লোজিং প্রিন্ট শিট">
    <header class="dcp-header">
        <div class="dcp-brand">
            <?php if (!empty($currentPartner['logo_path'])): ?><img class="print-logo" src="<?= e(url((string) $currentPartner['logo_path'])) ?>" alt=""><?php endif; ?>
            <h1><?= e($p['name']) ?></h1>
            <p><?= e($partnerSubtitle) ?></p>
        </div>
        <div class="dcp-meta">
            <div class="dcp-doc-title">DAY CLOSING</div>
            <div class="dcp-doc-sub">দিনের হিসাব</div>
            <div class="dcp-doc-line">নং: <?= e(Bn::digits($c['code'])) ?></div>
            <div class="dcp-doc-line">তারিখ: <?= e(Bn::fullDate($date)) ?></div>
        </div>
    </header>

    <div class="dcp-kpis">
        <div class="dcp-kpi">
            <span>গুদাম থেকে বের</span>
            <strong class="tabular"><?= $moneyCompact((float) $cash['goods_out']) ?></strong>
        </div>
        <div class="dcp-kpi">
            <span>হাতে আসার কথা</span>
            <strong class="tabular"><?= $moneyCompact((float) $cash['expected']) ?></strong>
        </div>
        <div class="dcp-kpi">
            <span>হাতে এলো</span>
            <strong class="tabular"><?= $moneyCompact((float) $cash['received']) ?></strong>
        </div>
        <div class="dcp-kpi">
            <span><?= e($diffLabel) ?></span>
            <strong class="tabular"><?= $isMatched ? '✓ ৳0' : $moneyCompact(abs($diff)) ?></strong>
        </div>
    </div>

    <!-- 1. Cash Account -->
    <div class="dcp-section">
        <h2>1. টাকার হিসাব</h2>
        <table class="dcp-table">
            <thead>
                <tr>
                    <th style="width: 34px;">ক্র.</th>
                    <th style="width: 32%;">বিবরণ</th>
                    <th>নোট</th>
                    <th class="text-right" style="width: 115px;">টাকা (৳)</th>
                </tr>
            </thead>
            <tbody>
                <?php $sl = 0; foreach ($cashRows as $row): $sl++; ?>
                    <?php
                    $amt = (float) $row['amount'];
                    if ($row['sign'] === 'base') {
                        $txt = $moneyCompact(abs($amt));
                    } elseif (abs($amt) < 0.01) {
                        $txt = '৳0';
                    } else {
                        $txt = ($amt > 0 ? '+' : '−') . $moneyCompact(abs($amt));
                    }
                    ?>
                    <tr>
                        <td class="tabular"><?= Bn::num($sl) ?></td>
                        <td><?= e($row['label']) ?></td>
                        <td class="dcp-note"><?= e($row['note']) ?></td>
                        <td class="text-right tabular"><?= $txt ?></td>
                    </tr>
                <?php endforeach; ?>
                <tr class="dcp-row-total">
                    <td class="tabular"><?= Bn::num(++$sl) ?></td>
                    <td><strong>হাতে আসার কথা</strong></td>
                    <td class="dcp-note">সিস্টেমের হিসাব</td>
                    <td class="text-right tabular"><strong><?= $moneyCompact((float) $cash['expected']) ?></strong></td>
                </tr>
                <tr class="dcp-row-total">
                    <td class="tabular"><?= Bn::num(++$sl) ?></td>
                    <td><strong>আসলে হাতে এলো</strong></td>
                    <td class="dcp-note"><?= e($receivedNote) ?></td>
                    <td class="text-right tabular"><strong><?= $moneyCompact((float) $cash['received']) ?></strong></td>
                </tr>
            </tbody>
        </table>
    </div>

    <!-- 2. DM / Trip Summary -->
    <div class="dcp-section">
        <h2>2. DM / ট্রিপ অনুযায়ী</h2>
        <table class="dcp-table">
            <thead>
                <tr>
                    <th>DM · ট্রিপ</th>
                    <th class="text-right">মাল বের</th>
                    <th class="text-right">ফেরত</th>
                    <th class="text-right">বাকি</th>
                    <th class="text-right">খরচ</th>
                    <th class="text-right">জমার কথা</th>
                    <th class="text-right">জমা দিল</th>
                    <th class="text-right">পার্থক্য</th>
                </tr>
            </thead>
            <tbody>
                <?php if ($trips === []): ?>
                    <tr><td colspan="8" class="dcp-note">এই তারিখে কোনো ট্রিপ নেই।</td></tr>
                <?php else: ?>
                    <?php foreach ($trips as $t): ?>
                        <?php $tDiff = $t['cash_diff']; ?>
                        <tr>
                            <td><?= e($t['dsr']) ?> · ট্রিপ <?= Bn::num((int) $t['seq']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['load_base']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['return_base']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['new_due']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['expense']) ?></td>
                            <td class="text-right tabular"><?= $moneyCompact((float) $t['expected_cash']) ?></td>
                            <td class="text-right tabular"><strong><?= $t['received_cash'] !== null ? $moneyCompact((float) $t['received_cash']) : '—' ?></strong></td>
                            <td class="text-right tabular">
                                <?php if ($tDiff === null): ?>
                                    বাকি
                                <?php elseif (abs((float) $tDiff) < 0.01): ?>
                                    ✓
                                <?php else: ?>
                                    <?= $signedCompact((float) $tDiff) ?>
                                <?php endif; ?>
                            </td>
                        </tr>
                    <?php endforeach; ?>
                <?php endif; ?>
            </tbody>
        </table>
    </div>

    <!-- 3. SR Over/Commission + 4. Today's Profit & Loss -->
    <div class="dcp-two-col">
        <div class="dcp-section">
            <h2>3. SR ওভার / কমিশন</h2>
            <table class="dcp-table">
                <thead>
                    <tr>
                        <th>SR</th>
                        <th class="text-right">বিক্রি</th>
                        <th class="text-right">নিট</th>
                    </tr>
                </thead>
                <tbody>
                    <?php if ($srRows === []): ?>
                        <tr><td colspan="3" class="dcp-note">কোনো SR বিক্রি নেই।</td></tr>
                    <?php else: ?>
                        <?php foreach ($srRows as $sr): ?>
                            <tr>
                                <td><?= e($sr['sr_name']) ?></td>
                                <td class="text-right tabular"><?= $moneyCompact((float) $sr['sales_sr']) ?></td>
                                <td class="text-right tabular">
                                    <?= abs((float) $sr['net_oc']) < 0.01 ? '৳0' : $signedCompact((float) $sr['net_oc']) ?>
                                </td>
                            </tr>
                        <?php endforeach; ?>
                    <?php endif; ?>
                </tbody>
            </table>
        </div>

        <div class="dcp-section">
            <h2>4. আজকের লাভ-ক্ষতি</h2>
            <table class="dcp-table">
                <tbody>
                    <tr>
                        <td>ডেলিভারি হওয়া মালের বিক্রি (রেটে)</td>
                        <td class="text-right tabular"><?= $moneyCompact((float) $pnl['delivered_base']) ?></td>
                    </tr>
                    <tr>
                        <td>কেনা দাম বাদে মার্জিন (গড় <?= Bn::digits($pnl['margin_pct']) ?>%)</td>
                        <td class="text-right tabular"><?= $moneyCompact((float) $pnl['gross_margin']) ?></td>
                    </tr>
                    <tr>
                        <td>DM খরচ</td>
                        <td class="text-right tabular"><?= $pnl['expenses'] > 0 ? '−' . $moneyCompact((float) $pnl['expenses']) : '৳0' ?></td>
                    </tr>
                    <tr>
                        <td>ড্যামেজ<?= $pnl['damage_claim'] > 0 ? ' (ক্লেইম বাদে নিট)' : '' ?></td>
                        <td class="text-right tabular"><?= $pnl['damage_net'] > 0 ? '−' . $moneyCompact((float) $pnl['damage_net']) : '৳0' ?></td>
                    </tr>
                    <?php if (abs((float) $pnl['missing_net']) > 0.004): ?>
                    <tr>
                        <td>হারানো মাল</td>
                        <td class="text-right tabular"><?= $signedCompact(-(float) $pnl['missing_net']) ?></td>
                    </tr>
                    <?php endif; ?>
                    <tr>
                        <td>Happy ফি<?= $pnl['avg_fee_rate'] > 0 ? ' (প্রতি লাখ ' . $moneyCompact((float) $pnl['avg_fee_rate']) . ')' : '' ?></td>
                        <td class="text-right tabular"><?= $pnl['platform_fee'] > 0 ? '−' . $moneyCompact((float) $pnl['platform_fee']) : '৳0' ?></td>
                    </tr>
                    <tr class="dcp-row-total">
                        <td><strong>আজকের নিট লাভ</strong></td>
                        <td class="text-right tabular"><strong><?= $moneyCompact((float) $pnl['net_profit']) ?></strong></td>
                    </tr>
                </tbody>
            </table>
        </div>
    </div>

    <!-- Bottom Variance / Match Box -->
    <div class="dcp-variance-box">
        <?php if ($varianceItems !== []): ?>
            <strong>গরমিল:</strong> <?= e(implode(' · ', $varianceItems)) ?>
        <?php else: ?>
            <strong>হিসাব ঠিক আছে:</strong> সব ট্রিপের ক্যাশ ও মাল সঠিকভাবে মিলেছে।
        <?php endif; ?>
    </div>

    <!-- Signatures -->
    <footer class="dcp-signatures">
        <div><span>হিসাবরক্ষক / ম্যানেজার</span></div>
        <div><span>পার্টনার স্বাক্ষর</span></div>
        <div><span>Happy অডিট</span></div>
    </footer>
</section>

<?php $this->endSection(); ?>
