<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

$query = array_filter(['tab' => $tab, 'range' => $range, 'from' => $range === 'custom' ? $from : null, 'to' => $range === 'custom' ? $to : null, 'basis' => $filters['basis'] === 'delivery' ? 'delivery' : null] + array_diff_key($filters, ['basis' => 1]));
$link = static fn(array $change): string => url('/partner/analytics?' . http_build_query(array_filter(array_merge($query, $change))));
$money = static fn(float $v): string => Bn::money($v);
$delta = static function (float $now, float $before): string {
    if ($before <= 0) {
        return '<small class="an-delta">আগে হিসাব নেই</small>';
    }
    $pct = round(($now - $before) / $before * 100, 1);

    return '<small class="an-delta ' . ($pct >= 0 ? 'up' : 'down') . '">' . ($pct >= 0 ? '▲ ' : '▼ ') . Bn::digits((string) abs($pct)) . '%</small>';
};
$weekdays = [1 => 'রবি', 2 => 'সোম', 3 => 'মঙ্গল', 4 => 'বুধ', 5 => 'বৃহস্পতি', 6 => 'শুক্র', 7 => 'শনি'];
/** Horizontal bars: rows of [label, value, note, href]. */
$bars = static function (array $rows): void {
    $max = max(1.0, ...array_map(static fn(array $r): float => (float) $r[1], $rows ?: [['', 1]]));
    if ($rows === []) {
        echo '<p class="muted small">এই সময়ে কোনো বিক্রি নেই।</p>';
        return;
    }
    foreach ($rows as [$label, $value, $note, $href]) {
        echo ($href ? '<a class="an-row" href="' . e($href) . '">' : '<div class="an-row">')
            . '<span class="an-row-top"><b>' . e($label) . '</b><span>' . e($note) . '</span></span>'
            . '<i class="an-track"><i style="width:' . round(max(0, $value) / $max * 100, 1) . '%"></i></i>'
            . ($href ? '</a>' : '</div>');
    }
};
$maxPoint = max(1.0, ...array_column($series, 'sales'));
?>

<?php $this->section('topbar_actions'); ?>
<a class="btn" href="<?= e($link(['export' => 'csv'])) ?>" data-no-spa>পণ্যের CSV</a>
<button type="button" class="btn btn-primary" data-print-page>🖨 প্রিন্ট</button>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>
<form method="GET" action="<?= e(url('/partner/analytics')) ?>" class="sb-card an-filters" data-spa-get>
    <input type="hidden" name="tab" value="<?= e($tab) ?>">
    <label>সময়
        <select name="range" data-auto-submit>
            <?php foreach (['today' => 'আজ', '7d' => 'গত ৭ দিন', 'month' => 'এই মাস', 'last' => 'গত মাস', 'custom' => 'নিজে তারিখ দিন'] as $k => $label): ?>
                <option value="<?= $k ?>"<?= $range === $k ? ' selected' : '' ?>><?= $label ?></option>
            <?php endforeach; ?>
        </select>
    </label>
    <?php if ($range === 'custom'): ?>
        <label>থেকে<input type="date" name="from" value="<?= e($from) ?>"></label>
        <label>পর্যন্ত<input type="date" name="to" value="<?= e($to) ?>"></label>
    <?php endif; ?>
    <label>কোন দিন ধরে
        <select name="basis" data-auto-submit>
            <option value="">অর্ডারের দিন</option>
            <option value="delivery"<?= $filters['basis'] === 'delivery' ? ' selected' : '' ?>>ডেলিভারির দিন</option>
        </select>
    </label>
    <?php foreach (['company' => ['কোম্পানি', $companies], 'category' => ['ক্যাটাগরি', $categories], 'product' => ['পণ্য', $options['products']], 'sr' => ['SR', $options['srs']], 'dsr' => ['DSR', $options['dsrs']]] as $key => [$label, $list]): ?>
        <label><?= $label ?>
            <select name="<?= $key ?>" data-auto-submit>
                <option value="">সব</option>
                <?php foreach ($list as $o): ?>
                    <option value="<?= (int) $o['id'] ?>"<?= $filters[$key] === (int) $o['id'] ? ' selected' : '' ?>><?= e($o['name']) ?></option>
                <?php endforeach; ?>
            </select>
        </label>
    <?php endforeach; ?>
    <div class="an-filter-actions">
        <button type="submit" class="btn btn-primary">দেখুন</button>
        <?php if ($filtered): ?><a class="btn" href="<?= e($link(['company' => null, 'category' => null, 'product' => null, 'sr' => null, 'dsr' => null])) ?>">ফিল্টার মুছুন</a><?php endif; ?>
    </div>
</form>

<p class="page-sub"><?= e(Bn::date($from)) ?> – <?= e(Bn::date($to)) ?> · ▲▼ = আগের সমান সময়ের তুলনায় (<?= e(Bn::date($prevFrom)) ?> – <?= e(Bn::date($prevTo)) ?>)</p>

<?php if ($filters['basis'] === 'delivery'): ?><p class="an-note">ডেলিভারির দিন ধরে হিসাব — ডে-ক্লোজিং আর পুরোনো Happy CRM-এর সাথে মেলাতে এটা ব্যবহার করুন।</p><?php endif; ?>
<nav class="sb-tabs">
    <?php foreach (['overview' => 'ওভারভিউ', 'sales' => 'বিক্রি ও লাভ', 'stock' => 'পণ্য ও স্টক', 'team' => 'টিম', 'shops' => 'দোকান ও এলাকা', 'money' => 'টাকা'] as $key => $label): ?>
        <a href="<?= e($link(['tab' => $key])) ?>" class="sb-tab<?= $tab === $key ? ' is-on' : '' ?>"><?= $label ?></a>
    <?php endforeach; ?>
</nav>

<?php if (!in_array($tab, ['overview', 'sales'], true)): ?>
    <?php $this->include('partner.analytics.' . $tab); ?>
<?php else: ?>
<div class="an-kpis">
    <div class="sb-card"><span>বিক্রি (ডেলিভারি)</span><b><?= e($money($now['sales'])) ?></b><?= $delta($now['sales'], $prev['sales']) ?></div>
    <div class="sb-card"><span>মোট লাভ (গ্রস)</span><b><?= e($money($now['profit'])) ?></b><?= $delta($now['profit'], $prev['profit']) ?></div>
    <div class="sb-card"><span>মার্জিন</span><b><?= Bn::digits((string) $now['margin']) ?>%</b><small class="an-delta"><?= $prev['sales'] > 0 ? 'আগে ' . Bn::digits((string) $prev['margin']) . '%' : 'আগে হিসাব নেই' ?></small></div>
    <div class="sb-card"><span>অর্ডার</span><b><?= Bn::digits($now['orders']) ?></b><?= $delta($now['orders'], $prev['orders']) ?></div>
    <div class="sb-card"><span>দোকান</span><b><?= Bn::digits($now['shops']) ?></b><?= $delta($now['shops'], $prev['shops']) ?></div>
    <div class="sb-card"><span>ডেলিভারি হার</span><b><?= Bn::digits((string) $now['delivered_pct']) ?>%</b><small class="an-delta"><?= $prev['sales'] > 0 ? 'আগে ' . Bn::digits((string) $prev['delivered_pct']) . '%' : 'আগে হিসাব নেই' ?></small></div>
    <?php if ($tab === 'overview'): ?>
        <?php if ($due !== null): ?><a class="sb-card" href="<?= e(url('/partner/dues')) ?>"><span>নতুন বাকি</span><b><?= e($money($due)) ?></b><small class="an-delta">বিস্তারিত →</small></a><?php endif; ?>
        <a class="sb-card" href="<?= e(url('/partner/stock')) ?>"><span>এখনকার স্টকের দাম</span><b><?= e($money($stock['value'])) ?></b><small class="an-delta">কেনা দামে</small></a>
    <?php endif; ?>
</div>

<?php if ($now['sales'] - $now['costed'] > 0.5): ?>
    <p class="an-note"><?= e($money($now['sales'] - $now['costed'])) ?> বিক্রির ভ্যানের হিসাব এখনো অনুমোদন হয়নি, তাই লাভ ও মার্জিনে ধরা হয়নি।</p>
<?php endif; ?>

<section class="sb-card an-block">
    <div class="sb-card-head"><h2>বিক্রি ও লাভের গতি</h2><span class="sb-meta"><i class="an-key"></i> বিক্রি <i class="an-key profit"></i> লাভ</span></div>
    <div class="an-chart">
        <?php foreach ($series as $pt):
            $label = strlen($pt['key']) === 7 ? Bn::monthYear($pt['key'] . '-01') : Bn::date($pt['key']); ?>
            <div class="an-col" title="<?= e($label . ' · বিক্রি ' . $money($pt['sales']) . ' · লাভ ' . $money($pt['profit'])) ?>">
                <i style="height:<?= round($pt['sales'] / $maxPoint * 100, 1) ?>%"></i>
                <i class="profit" style="height:<?= round(max(0, $pt['profit']) / $maxPoint * 100, 1) ?>%"></i>
            </div>
        <?php endforeach; ?>
    </div>
    <div class="an-axis"><span><?= e(Bn::date($from)) ?></span><span>সর্বোচ্চ <?= e($money($maxPoint > 1 ? $maxPoint : 0)) ?></span><span><?= e(Bn::date($to)) ?></span></div>
</section>

<?php if ($tab === 'overview'): ?>
<div class="an-two">
    <section class="sb-card">
        <div class="sb-card-head"><h2>স্টক কমে আসছে</h2><span class="sb-meta">৭ দিনের কম চলবে</span></div>
        <?php if ($stock['low'] === []): ?><p class="muted small">এমন কোনো পণ্য নেই।</p><?php endif; ?>
        <?php foreach ($stock['low'] as $r): ?>
            <a class="an-line" href="<?= e(url('/partner/stock?product=' . (int) $r['id'])) ?>"><span><?= e($r['name']) ?></span><b><?= Bn::digits((string) max(0, (int) floor((float) $r['days']))) ?> দিন</b></a>
        <?php endforeach; ?>
    </section>
    <section class="sb-card">
        <div class="sb-card-head"><h2>মেয়াদ শেষের পথে</h2><span class="sb-meta">৩০ দিনের মধ্যে</span></div>
        <?php if ($stock['expiring'] === []): ?><p class="muted small">এমন কোনো পণ্য নেই।</p><?php endif; ?>
        <?php foreach ($stock['expiring'] as $r): ?>
            <a class="an-line" href="<?= e(url('/partner/stock?product=' . (int) $r['id'])) ?>"><span><?= e($r['name']) ?> · <?= Bn::digits((int) $r['pcs']) ?> পিস</span><b><?= e(Bn::date($r['expire_date'])) ?></b></a>
        <?php endforeach; ?>
        <?php if ($damagePending > 0): ?><a class="an-line" href="<?= e(url('/partner/damage')) ?>"><span>ড্যামেজ অপেক্ষায়</span><b><?= Bn::digits($damagePending) ?>টি</b></a><?php endif; ?>
    </section>
</div>
<?php else: ?>

<?php if ($deductions !== null):
    $net = $now['profit'] - array_sum($deductions); ?>
<section class="sb-card an-block">
    <div class="sb-card-head"><h2>লাভ-ক্ষতি</h2><span class="sb-meta">হিসাব অনুমোদিত বিক্রি</span></div>
    <div class="an-line"><span>বিক্রি</span><b><?= e($money($now['costed'])) ?></b></div>
    <div class="an-line"><span>− কেনা দাম (FIFO)</span><b><?= e($money($now['costed'] - $now['profit'])) ?></b></div>
    <div class="an-line"><span>= মোট লাভ</span><b><?= e($money($now['profit'])) ?></b></div>
    <div class="an-line"><span>− ট্রিপ খরচ</span><b><?= e($money($deductions['expense'])) ?></b></div>
    <div class="an-line"><span>− বেতন (এই সময়ে দেওয়া)</span><b><?= e($money($deductions['salary'])) ?></b></div>
    <div class="an-line"><span>− ড্যামেজ ক্ষতি</span><b><?= e($money($deductions['damage'])) ?></b></div>
    <?php if (abs($deductions['missing']) > 0.004): ?><div class="an-line"><span><?= $deductions['missing'] > 0 ? '− হারানো মাল (কেনা দামে)' : '+ হারানো মাল (DM-এর নামে লেখা, কেনা দাম বাদে)' ?></span><b><?= e($money(abs($deductions['missing']))) ?></b></div><?php endif; ?>
    <?php if ($deductions['gap'] > 0.004): ?><div class="an-line"><span>− ক্যাশ গরমিল (লোকসান ধরা)</span><b><?= e($money($deductions['gap'])) ?></b></div><?php endif; ?>
    <div class="an-line"><span>− প্ল্যাটফর্ম ফি</span><b><?= e($money($deductions['fee'])) ?></b></div>
    <div class="an-line an-total"><span>= নিট লাভ</span><b><?= e($money($net)) ?></b></div>
    <p class="muted small">দোকান ভাড়ার মতো ট্রিপের বাইরের খরচ এতে ধরা নেই।</p>
</section>
<?php else: ?>
    <p class="an-note">লাভ-ক্ষতি (নিট লাভ) পুরো ব্যবসার হিসাব, দেখতে ফিল্টার মুছুন।</p>
<?php endif; ?>

<div class="an-two">
    <section class="sb-card">
        <div class="sb-card-head"><h2>কোম্পানি অনুযায়ী</h2></div>
        <?php $bars(array_map(static fn(array $r): array => [$r['name'], $r['sales'], Bn::money($r['sales']) . ' · মার্জিন ' . Bn::digits((string) $r['margin']) . '%', $link(['company' => $r['id']])], $by['company'])); ?>
    </section>
    <section class="sb-card">
        <div class="sb-card-head"><h2>SR অনুযায়ী</h2></div>
        <?php $bars(array_map(static fn(array $r): array => [$r['name'] !== '' ? $r['name'] : 'রেডি সেল (SR ছাড়া)', $r['sales'], Bn::money($r['sales']), $r['id'] ? $link(['sr' => $r['id']]) : null], $by['sr'])); ?>
    </section>
    <section class="sb-card">
        <div class="sb-card-head"><h2>সপ্তাহের কোন দিনে বিক্রি বেশি</h2></div>
        <?php
        $days = $by['weekday'];
        usort($days, static fn(array $a, array $b): int => ($a['id'] % 7) <=> ($b['id'] % 7)); // Saturday first
        $bars(array_map(static fn(array $r): array => [$weekdays[$r['id']], $r['sales'], Bn::money($r['sales']), null], $days));
        ?>
    </section>
    <section class="sb-card">
        <div class="sb-card-head"><h2>অর্ডার থেকে লাভ</h2></div>
        <?php $bars([
            ['অর্ডার হয়েছে', $now['ordered'], Bn::money($now['ordered']), null],
            ['ডেলিভারি হয়েছে', $now['sales'], Bn::money($now['sales']), null],
            ['মোট লাভ', $now['profit'], Bn::money($now['profit']), null],
        ]); ?>
    </section>
</div>

<section class="sb-card an-block">
    <div class="sb-card-head"><h2>পণ্য অনুযায়ী</h2><span class="sb-meta">পণ্যে ক্লিক করলে শুধু সেটার হিসাব</span></div>
    <div class="table-wrap">
        <table class="sb-table">
            <thead><tr><th>#</th><th>পণ্য</th><th class="r">পিস</th><th class="r">বিক্রি</th><th class="r">লাভ</th><th class="r">মার্জিন</th></tr></thead>
            <tbody>
                <?php if ($by['product'] === []): ?><tr><td></td><td>এই সময়ে কোনো বিক্রি নেই</td><td></td><td></td><td></td><td></td></tr><?php endif; ?>
                <?php foreach ($by['product'] as $i => $r): ?>
                    <tr>
                        <td><?= Bn::digits($i + 1) ?></td>
                        <td><a href="<?= e($link(['product' => $r['id']])) ?>"><?= e($r['name']) ?></a></td>
                        <td class="r"><?= Bn::digits($r['pcs']) ?></td>
                        <td class="r"><?= e($money($r['sales'])) ?></td>
                        <td class="r"><?= e($money($r['profit'])) ?></td>
                        <td class="r"><?= Bn::digits((string) $r['margin']) ?>%</td>
                    </tr>
                <?php endforeach; ?>
            </tbody>
        </table>
    </div>
</section>
<?php endif; ?>
<?php endif; ?>
<?php $this->endSection(); ?>
