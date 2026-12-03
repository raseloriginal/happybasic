<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

$p = $book['product'] ?? null;
$qpu = $p ? max(1, (int) $p['qty_per_unit']) : 1;
$unit = $p ? Bn::unitType((string) $p['unit_type']) : '';
/** Two lines like the design: "11 বস্তা" / "3 পিস"; one line when a unit is a single piece. */
$q = static function (int $pcs) use ($qpu, $unit): string {
    if ($pcs === 0) {
        return '';
    }
    if ($qpu === 1) {
        return Bn::digits($pcs) . ' পিস';
    }
    $u = intdiv(abs($pcs), $qpu);
    $r = abs($pcs) % $qpu;
    $lines = array_filter([$u ? Bn::digits($u) . ' ' . $unit : '', $r || !$u ? Bn::digits($r) . ' পিস' : '']);

    return ($pcs < 0 ? '−' : '') . implode('<br>', array_map('e', $lines));
};
$link = static fn(array $qs): string => url('/partner/stock?' . http_build_query($qs));
?>

<?php if ($p): ?>
<?php $this->section('topbar_actions'); ?>
<button type="button" class="btn btn-primary" data-print-page>🖨 প্রিন্ট</button>
<?php $this->endSection(); ?>
<?php endif; ?>

<?php $this->section('content'); ?>
<p class="page-sub">কোম্পানি বাছুন, তারপর পণ্য · কবে কত এলো, কত গেল, কত ফেরত এলো · দিন শেষে কত রইলো</p>

<?php if ($companies === []): ?>
    <div class="empty-state"><p>আপনার সাথে এখনো কোনো কোম্পানি যুক্ত নেই।</p></div>
<?php else: ?>

<div class="sb-step">
    <span class="sb-step-l"><span class="stl-num">1</span>কোম্পানি</span>
    <div class="pd-chips">
        <?php foreach ($companies as $c): ?>
            <a href="<?= e($link(['company' => $c['id']])) ?>" class="pd-chip sb-co<?= $c['id'] === $companyId ? ' is-on' : '' ?>"><?= e($c['name']) ?></a>
        <?php endforeach; ?>
    </div>
</div>

<div class="sb-step">
    <span class="sb-step-l"><span class="stl-num">2</span>পণ্য</span>
    <?php if ($products === []): ?>
        <p class="muted">এই কোম্পানির কোনো পণ্য নেই। <a href="<?= e(url('/partner/products')) ?>">পণ্য যোগ করুন ›</a></p>
    <?php else: ?>
    <nav class="sb-tabs" aria-label="পণ্য বাছুন">
        <?php foreach ($products as $t): ?>
            <a href="<?= e($link(['company' => $companyId, 'product' => $t['id']])) ?>" class="sb-tab<?= $p && $t['id'] === (int) $p['id'] ? ' is-on' : '' ?><?= $t['status_key'] === 'inactive' ? ' is-off' : '' ?>">
                <b><?= e($t['name']) ?></b><small><?= e(Bn::unitPcs((int) $t['stock_pcs'], (int) $t['qty_per_unit'], (string) $t['unit_type'])) ?></small>
            </a>
        <?php endforeach; ?>
    </nav>
    <?php endif; ?>
</div>

<?php if ($p): $now = (int) $p['stock_pcs']; ?>
<section class="sb-card">
    <div class="sb-card-head">
        <h2>স্টক খাতা · <?= e($p['name']) ?></h2>
        <span class="sb-meta"><?= e((string) ($p['company'] ?? '')) ?> · 1 <?= e($unit) ?> = <?= Bn::digits($qpu) ?> পিস · <?= e(Bn::money((float) $p['base_price'])) ?>/পিস · এখন <b><?= e(Bn::unitPcs($now, $qpu, (string) $p['unit_type'])) ?></b></span>
    </div>
    <div class="table-wrap">
        <table class="sb-table">
            <thead>
                <tr><th>তারিখ</th><th>বিবরণ</th><th class="r">এলো</th><th class="r">গেল</th><th class="r">রেডি সেল</th><th class="r">ফেরত</th><th class="r">ড্যামেজ</th><th class="r">রইলো</th></tr>
            </thead>
            <tbody>
                <?php if ($book['opening'] !== 0 || $book['rows'] === []): ?>
                    <tr class="sb-open"><td>শুরু</td><td><?= $book['rows'] === [] ? 'এখনো কোনো মাল আসা-যাওয়া নেই' : 'আগের স্টক' ?></td><td></td><td></td><td></td><td></td><td></td><td class="r"><b><?= $q($book['opening']) ?: '0' ?></b></td></tr>
                <?php endif; ?>
                <?php foreach ($book['rows'] as $r): ?>
                    <tr>
                        <td class="nowrap"><?= e(Bn::date($r['date'])) ?></td>
                        <td><?= e(Bn::digits($r['text'])) ?></td>
                        <td class="r sb-in"><?= $q($r['in']) ?></td>
                        <td class="r"><?= $q($r['out']) ?></td>
                        <td class="r sb-rs"><?= $q($r['rs']) ?></td>
                        <td class="r sb-ret"><?= $q($r['ret']) ?></td>
                        <td class="r sb-dmg"><?= $q($r['dmg']) ?></td>
                        <td class="r"><b><?= $q($r['bal']) ?: '0' ?></b></td>
                    </tr>
                <?php endforeach; ?>
            </tbody>
            <?php if ($book['rows'] !== []): ?>
            <tfoot>
                <tr><th colspan="2">মোট</th><th class="r"><?= $q($book['totals']['in']) ?></th><th class="r"><?= $q($book['totals']['out']) ?></th><th class="r"><?= $q($book['totals']['rs']) ?></th><th class="r"><?= $q($book['totals']['ret']) ?></th><th class="r"><?= $q($book['totals']['dmg']) ?></th><th class="r"><?= $q($now) ?: '0' ?></th></tr>
            </tfoot>
            <?php endif; ?>
        </table>
    </div>
    <p class="muted small sb-note">হিসাব সবসময় আগে কার্টন/বস্তা, নিচে খোলা পিস · রইলো = আগের দিনে যা রইলো + এলো − গেল − রেডি সেল + ফেরত − ড্যামেজ · রেডি সেল = ভ্যানে না উঠে গুদাম থেকেই বিক্রি (দোকানদার এসে নেয় বা বাসার জন্য নেওয়া)</p>
    <p class="sb-note">রইলো = এলো − গেল + ফেরত · ড্যামেজ শুধু জানার জন্য, ভালো স্টকে যোগ হয় না</p>
</section>
<?php endif; ?>
<?php endif; ?>
<?php $this->endSection(); ?>
