<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

$tk = static fn(float $v): string => Bn::money(abs($v), true);
$sg = static fn(float $v): string => ($v >= 0 ? '+' : '−') . Bn::money(abs($v), true);
$colors = ['#1F5FD6', '#7B3FE4', '#0E9F6E', '#E08A1E', '#C2325E', '#0B6E7A'];
$ini = static fn(string $n): string => mb_substr(trim($n), 0, 1);
$link = static fn(array $q): string => url('/partner/delivery-men?' . http_build_query($q));
$prevM = date('Y-m', strtotime($month . '-01 -1 month'));
$nextM = date('Y-m', strtotime($month . '-01 +1 month'));
$active = array_values(array_filter($rows, static fn(array $r): bool => $r['active']));
$sum = static fn(string $k): float => (float) array_sum(array_column($rows, $k));
$elapsed = $rows ? max(array_map(static fn(array $r): int => $r['totals']['elapsed'], $rows)) : 0;
$KIND = ['advance' => ['অ্যাডভান্স', 'warn'], 'short' => ['শর্ট', 'danger'], 'over' => ['বাড়তি', 'ok'], 'payment' => ['বেতন দিলাম', 'info'], 'wage' => ['মজুরি', 'neutral']];
$CAL = ['present' => ['উপস্থিত', 'is-p'], 'half' => ['হাফ ডে', 'is-h'], 'absent' => ['অনুপস্থিত', 'is-a'], 'holiday' => ['ছুটি', 'is-o'], 'pending' => ['আজ এখনো আসেনি', 'is-o'], 'future' => ['এখনো আসেনি', 'is-f'], 'none' => ['যোগ দেয়নি', 'is-f']];
?>

<?php $this->section('topbar_actions'); ?>
<?php if ($sel): ?>
<button type="button" class="btn btn-secondary btn-sm" data-dm-entry="advance">💵 অ্যাডভান্স দিন</button>
<button type="button" class="btn btn-secondary btn-sm" data-dm-entry="payment">✓ বেতন দিন</button>
<button type="button" class="btn btn-secondary btn-sm" data-dm-entry="short">± বাড়তি / শর্ট</button>
<?php endif; ?>
<?php $this->endSection(); ?>

<?php $this->section('content'); ?>
<div id="dmApp" data-sel="<?= e(json_encode($sel ? ['id' => $sel['id'], 'name' => $sel['name'], 'net' => $sel['net']] : null, JSON_UNESCAPED_UNICODE)) ?>"
     data-person="<?= e(json_encode($person, JSON_UNESCAPED_UNICODE)) ?>">
<div class="dm-top">
    <p class="page-sub"><?= e(Bn::monthYear($month . '-01')) ?> · কার্ডে চাপ দিলে পুরো হিসাব নিচে দেখাবে</p>
    <span class="dm-month">
        <a href="<?= e($link(['month' => $prevM, 'dsr' => $sel['id'] ?? null])) ?>" aria-label="আগের মাস">‹</a>
        <b><?= e(Bn::monthYear($month . '-01')) ?></b>
        <?php if ($month < date('Y-m')): ?><a href="<?= e($link(['month' => $nextM, 'dsr' => $sel['id'] ?? null])) ?>" aria-label="পরের মাস">›</a><?php else: ?><span>›</span><?php endif; ?>
    </span>
</div>

<section class="dm-kpis2">
    <article class="dm-k is-brand"><span>ডেলিভারি ম্যান</span><b><?= Bn::digits(count($active)) ?> জন</b><small>আজ উপস্থিত <?= Bn::digits(count(array_filter($active, static fn(array $r): bool => $r['in_today']))) ?> জন</small></article>
    <article class="dm-k"><span>এই মাসে মোট মজুরি</span><b><?= $tk($sum('wage')) ?></b><small><?= Bn::digits($elapsed) ?> দিন পর্যন্ত · হাজিরা অনুযায়ী</small></article>
    <article class="dm-k tone-box-warn"><span>মোট অ্যাডভান্স দেওয়া</span><b><?= $tk($sum('advance')) ?></b><small>বেতন থেকে কাটা হবে</small></article>
    <article class="dm-k tone-box-danger"><span>মোট শর্ট</span><b><?= $tk($sum('short')) ?></b><small><?= Bn::digits(count(array_filter($rows, static fn(array $r): bool => $r['short'] > 0))) ?> জনের কাছে</small></article>
</section>

<div class="dm-cards">
    <?php foreach ($rows as $i => $r): $c = $colors[$i % count($colors)]; $t = $r['totals']; $pct = $t['workdays'] > 0 ? min(100, (int) round($t['worked'] / $t['workdays'] * 100)) : 0; ?>
        <a href="<?= e($link(['month' => $month, 'dsr' => $r['id']])) ?>" class="dm-card<?= $sel && $sel['id'] === $r['id'] ? ' is-on' : '' ?><?= $r['active'] ? '' : ' is-off' ?>">
            <span class="dm-card-h">
                <span class="dm-av" style="background: <?= $c ?>; --c: <?= $c ?>">
                    <?php if ($r['photo']): ?><img src="<?= e($r['photo']) ?>" alt=""><?php else: ?><?= e($ini($r['name'])) ?><?php endif; ?>
                    <i class="<?= $r['in_today'] ? 'is-in' : '' ?>"></i>
                </span>
                <span class="dm-card-n"><b><?= e($r['name']) ?></b><small><?= e(trim(($r['vehicle'] ?? '') . ($r['zone'] ? ' · ' . $r['zone'] : ''), ' ·') ?: ($r['active'] ? 'ডেলিভারি ম্যান' : 'বন্ধ')) ?></small></span>
            </span>
            <span class="dm-att"><span><small>হাজিরা</small><b><?= Bn::digits(rtrim(rtrim(number_format($t['worked'], 1), '0'), '.')) ?>/<?= Bn::digits($t['workdays']) ?> দিন</b></span>
                <span class="dm-att-bar"><i style="width: <?= $pct ?>%" class="<?= $t['absent'] ? 'tone-bg-warn' : 'tone-bg-ok' ?>"></i></span></span>
            <span class="dm-pill <?= $r['net'] >= 0 ? 'tone-box-ok' : 'tone-box-danger' ?>"><?= $r['net'] >= 0 ? 'পাবে' : 'দেবে' ?> <?= $sg((float) $r['net']) ?></span>
        </a>
    <?php endforeach; ?>
    <button type="button" class="dm-card dm-add" data-dm-add><span>+</span>নতুন ডেলিভারি ম্যান</button>
</div>

<?php if ($sel): $t = $sel['totals']; ?>
<section class="dm-panel">
    <div class="dm-ph">
        <span class="dm-av dm-av-lg" style="background: <?= $colors[array_search($sel['id'], array_column($rows, 'id'), true) % count($colors)] ?>">
            <?php if ($sel['photo']): ?><img src="<?= e($sel['photo']) ?>" alt=""><?php else: ?><?= e($ini($sel['name'])) ?><?php endif; ?>
        </span>
        <span class="dm-ph-t"><b><?= e($sel['name']) ?></b><small><?= e(Bn::digits((string) ($person['number'] ?? $sel['phone']))) ?> · যোগ দিয়েছে <?= e(Bn::monthYear($sel['joined'])) ?> · দৈনিক <?= $tk((float) $sel['daily_wage']) ?></small></span>
        <span class="dm-today <?= $sel['in_today'] ? 'tone-box-ok' : 'tone-box-danger' ?>">● আজ <?= $sel['in_today'] ? 'উপস্থিত' : 'অনুপস্থিত' ?></span>
        <button type="button" class="bk-sec dm-edit" data-dm-edit>✏️ তথ্য বদলান</button>
    </div>

    <div class="dm-grid">
        <div class="dm-box">
            <div class="dm-box-h"><b>হাজিরা · <?= e(Bn::monthYear($month . '-01')) ?></b><small>উপস্থিত <?= Bn::digits($t['present']) ?> · হাফ <?= Bn::digits($t['half']) ?> · অনুপস্থিত <?= Bn::digits($t['absent']) ?></small></div>
            <div class="dm-cal">
                <?php foreach (['রবি', 'সোম', 'মঙ্গল', 'বুধ', 'বৃহঃ', 'শুক্র', 'শনি'] as $w): ?><span class="dm-wd"><?= $w ?></span><?php endforeach; ?>
                <?php for ($k = 0; $k < $sel['days'][0]['weekday']; $k++): ?><span></span><?php endfor; ?>
                <?php foreach ($sel['days'] as $d): $cs = $CAL[$d['status']] ?? ['', 'is-f']; $edit = !in_array($d['status'], ['future', 'none'], true); ?>
                    <button type="button" class="dm-day <?= $cs[1] ?><?= $d['date'] === date('Y-m-d') ? ' is-today' : '' ?>" title="<?= e(Bn::date($d['date']) . ' · ' . $cs[0] . ($edit ? ' · চাপ দিয়ে বদলান' : '')) ?>"
                        <?= $edit ? 'data-day="' . e($d['date']) . '" data-st="' . e($d['status']) . '"' : 'disabled' ?>><?= Bn::digits($d['day']) ?></button>
                <?php endforeach; ?>
            </div>
            <div class="dm-legend"><span><i class="is-p"></i>উপস্থিত</span><span><i class="is-h"></i>হাফ ডে</span><span><i class="is-a"></i>অনুপস্থিত</span><span><i class="is-o"></i>ছুটি / বাকি দিন</span></div>
            <div class="dm-tiles">
                <span class="tone-box-ok"><small>✓ উপস্থিত</small><b><?= Bn::digits($t['present']) ?></b></span>
                <span class="tone-box-warn"><small>½ হাফ ডে</small><b><?= Bn::digits($t['half']) ?></b></span>
                <span class="tone-box-danger"><small>✕ অনুপস্থিত</small><b><?= Bn::digits($t['absent']) ?></b></span>
                <span class="tone-box-neutral"><small>📅 মোট কাজের দিন</small><b><?= Bn::digits(rtrim(rtrim(number_format($t['worked'], 1), '0'), '.')) ?></b></span>
            </div>
            <div class="dm-earn"><span>💼 হাজিরা অনুযায়ী মজুরি</span><b><?= $tk((float) $sel['wage']) ?></b><small><?= Bn::digits(rtrim(rtrim(number_format($t['worked'], 1), '0'), '.')) ?> দিন × <?= $tk((float) $sel['daily_wage']) ?> দৈনিক</small></div>
        </div>

        <div class="dm-box">
            <div class="dm-box-h"><b>📒 লেজার · <?= e($sel['name']) ?></b><small><?= e(Bn::monthYear($month . '-01')) ?></small></div>
            <div class="dm-led">
                <div class="dm-lr dm-lh"><span>তারিখ</span><span>বিবরণ</span><span>নিয়েছে / কাটবে (−)</span><span>পাবে (+)</span><span>ব্যালেন্স</span></div>
                <div class="dm-lr"><span><?= e(Bn::date($month . '-01')) ?></span><span>শুরুর ব্যালেন্স</span><b></b><b></b><span class="dm-lb"><b><?= $tk(0) ?></b></span></div>
                <?php foreach ($ledger as $l): $k = $KIND[$l['type']] ?? ['', 'neutral']; $isWage = $l['type'] === 'wage'; ?>
                    <div class="dm-lr">
                        <span><?= $isWage ? e(Bn::digits((int) date('j', strtotime($l['from'])) . '–' . date('j', strtotime($l['to'])))) : e(Bn::date($l['date'])) ?></span>
                        <span><span class="dm-tag tone-box-<?= $k[1] ?>"><?= $k[0] ?></span> <?= $isWage ? 'হাজিরার মজুরি (' . Bn::digits(rtrim(rtrim(number_format((float) $l['worked'], 1), '0'), '.')) . ' দিন)' : e($l['note'] ?? '') ?>
                            <?php if (!$isWage): ?><button type="button" class="dm-del" data-del-kind="<?= e($l['kind']) ?>" data-del-id="<?= (int) $l['id'] ?>" aria-label="মুছুন" title="মুছুন">✕</button><?php endif; ?></span>
                        <b class="tone-danger"><?= $l['amount'] < 0 ? $tk((float) $l['amount']) : '' ?></b>
                        <b class="tone-ok"><?= $l['amount'] >= 0 ? $tk((float) $l['amount']) : '' ?></b>
                        <span class="dm-lb"><b class="<?= $l['balance'] >= 0 ? 'tone-ok' : 'tone-danger' ?>"><?= $sg((float) $l['balance']) ?></b><small><?= $l['balance'] >= 0 ? 'পাবে' : 'দেবে' ?></small></span>
                    </div>
                <?php endforeach; ?>
                <div class="dm-lr dm-lf"><span></span><span>মোট · মাস ক্লোজ</span>
                    <b><?= $tk($sel['advance'] + $sel['short'] + $sel['paid']) ?></b><b><?= $tk($sel['wage'] + $sel['over']) ?></b>
                    <span class="dm-lb"><b class="<?= $sel['net'] >= 0 ? 'tone-ok' : 'tone-danger' ?>"><?= $sg((float) $sel['net']) ?></b><small><?= $sel['net'] >= 0 ? 'মাস শেষে পাবে' : 'উল্টো দেবে' ?></small></span></div>
            </div>
        </div>
    </div>
</section>
<?php else: ?>
    <div class="empty-state"><p>এখনো কোনো ডেলিভারি ম্যান নেই। “+ নতুন ডেলিভারি ম্যান” চাপুন।</p></div>
<?php endif; ?>
<div id="dmModal"></div>
</div>
<?php $this->endSection(); ?>
