<?php $this->extend('partner.layouts.main'); ?>

<?php
use App\Support\Bn;

$tk = static fn(float $v): string => Bn::digits(number_format(abs($v), 2));
// Ledger stores payable (debit − credit); the statement shows it the partner's way: + অগ্রিম, − দিতে হবে.
$bal = static fn(float $payable): string => $tk($payable) . ($payable < -0.004 ? ' অগ্রিম' : ($payable > 0.004 ? ' দিতে হবে' : ' শোধ'));
$link = static fn(array $q): string => url('/partner/company-ledger?' . http_build_query($q));
$shift = static fn(string $d, int $days): string => date('Y-m-d', strtotime("$d $days day"));
$today = date('Y-m-d');
$presets = [
    'এই মাস' => [date('Y-m-01'), $today],
    'গত মাস' => [date('Y-m-01', strtotime('first day of last month')), date('Y-m-t', strtotime('last day of last month'))],
    'শেষ ৩ মাস' => [date('Y-m-d', strtotime('-3 months +1 day')), $today],
    'এই বছর' => [date('Y-01-01'), $today],
];
$coName = '';
foreach ($summary as $c) {
    if ($c['id'] === $companyId) {
        $coName = $c['name'];
    }
}
?>

<?php $this->section('content'); ?>
<?php if ($summary === []): ?>
    <div class="empty-state"><p>আপনার অ্যাকাউন্টের সাথে এখনো কোনো কোম্পানি যুক্ত নেই।</p></div>
<?php else: ?>
<div class="ls-wrap">
    <div class="ls-bar noprint">
        <div class="ls-row">
            <b>কোম্পানি</b>
            <?php foreach ($summary as $c): ?>
                <a class="pd-chip<?= $c['id'] === $companyId ? ' is-on' : '' ?>" href="<?= e($link(['company' => $c['id'], 'from' => $from, 'to' => $to])) ?>"><?= e($c['name']) ?></a>
            <?php endforeach; ?>
        </div>
        <div class="ls-row">
            <?php foreach ($presets as $label => [$pf, $pt]): ?>
                <a class="pd-chip<?= $pf === $from && $pt === $to ? ' is-on' : '' ?>" href="<?= e($link(['company' => $companyId, 'from' => $pf, 'to' => $pt])) ?>"><?= e($label) ?></a>
            <?php endforeach; ?>
            <span class="ls-grow"></span>
            <span class="ls-date">থেকে
                <span class="ls-stepper">
                    <a href="<?= e($link(['company' => $companyId, 'from' => $shift($from, -1), 'to' => $to])) ?>" aria-label="শুরুর তারিখ আগে">‹</a>
                    <form method="GET" action="<?= e(url('/partner/company-ledger')) ?>" data-spa-get>
                        <input type="hidden" name="company" value="<?= (int) $companyId ?>"><input type="hidden" name="to" value="<?= e($to) ?>">
                        <b><?= e(Bn::date($from)) ?></b><input type="date" name="from" value="<?= e($from) ?>" max="<?= e($to) ?>" aria-label="শুরুর তারিখ" data-auto-submit>
                    </form>
                    <a href="<?= e($link(['company' => $companyId, 'from' => min($shift($from, 1), $to), 'to' => $to])) ?>" aria-label="শুরুর তারিখ পরে">›</a>
                </span>
            </span>
            <span class="ls-date">পর্যন্ত
                <span class="ls-stepper">
                    <a href="<?= e($link(['company' => $companyId, 'from' => $from, 'to' => max($shift($to, -1), $from)])) ?>" aria-label="শেষ তারিখ আগে">‹</a>
                    <form method="GET" action="<?= e(url('/partner/company-ledger')) ?>" data-spa-get>
                        <input type="hidden" name="company" value="<?= (int) $companyId ?>"><input type="hidden" name="from" value="<?= e($from) ?>">
                        <b><?= e(Bn::date($to)) ?></b><input type="date" name="to" value="<?= e($to) ?>" min="<?= e($from) ?>" aria-label="শেষ তারিখ" data-auto-submit>
                    </form>
                    <a href="<?= e($link(['company' => $companyId, 'from' => $from, 'to' => $shift($to, 1)])) ?>" aria-label="শেষ তারিখ পরে">›</a>
                </span>
            </span>
            <button type="button" class="ls-print" data-print-page>🖨 প্রিন্ট / PDF</button>
        </div>
    </div>

    <?php if ($statement !== null):
        $rows = array_reverse($statement['entries']);
        $sum = ['lot' => 0.0, 'pay' => 0.0, 'other' => 0.0];
        foreach ($rows as $r) {
            if ($r['debit'] > 0) {
                $sum['lot'] += $r['debit'];
            } elseif ($r['type_key'] === 'payment') {
                $sum['pay'] += $r['credit'];
            } else {
                $sum['other'] += $r['credit'];
            }
        }
    ?>
    <article class="ls-paper">
        <header class="ls-top">
            <div class="ls-brand">
                <?php if (!empty($currentPartner['logo_path'])): ?><img class="print-logo" src="<?= e(url((string) $currentPartner['logo_path'])) ?>" alt=""><?php endif; ?>
                <div>
                <div class="ls-biz"><?= e($currentPartner['name'] ?? '') ?></div>
                <div class="ls-sub"><?= e(Bn::digits(trim(($currentPartner['address'] ?? '') . (!empty($currentPartner['phone']) ? ' · মোবা: ' . $currentPartner['phone'] : ''), ' ·'))) ?><br>Happy Bangladesh Smart Partner</div>
                </div>
            </div>
            <div class="ls-right">
                <div class="ls-title">STATEMENT</div>
                <div class="ls-sub">লেজার স্টেটমেন্ট</div>
                <div class="ls-num">নং: <?= e(Bn::digits('ST-' . $companyId . '-' . date('ymd', strtotime($to)))) ?></div>
                <div class="ls-num">প্রিন্ট: <?= e(Bn::date($today)) ?></div>
            </div>
        </header>

        <div class="ls-boxes">
            <div><small>কোম্পানি / সরবরাহকারী</small><b><?= e($coName) ?></b>কোম্পানি সরাসরি</div>
            <div><small>সময়কাল</small><b class="num"><?= e(Bn::date($from)) ?> — <?= e(Bn::date($to)) ?></b>লেনদেন: <?= Bn::digits(count($rows)) ?>টি<br>মুদ্রা: টাকা (৳)</div>
        </div>

        <table class="ls-table">
            <thead><tr><th class="w-i">ক্র.</th><th class="w-d">তারিখ</th><th>বিবরণ</th><th class="w-r">রেফারেন্স</th><th class="r w-m">মাল নিলাম (−)</th><th class="r w-m">জমা দিলাম (+)</th><th class="r w-b">ব্যালেন্স (৳)</th></tr></thead>
            <tbody>
                <tr><td></td><td class="num"><?= e(Bn::date($from)) ?></td><td><b>প্রারম্ভিক জের (Opening Balance)</b></td><td></td><td></td><td></td><td class="r num"><b><?= e($bal((float) $statement['opening'])) ?></b></td></tr>
                <?php foreach ($rows as $i => $r):
                    $note = (string) ($r['note'] ?? '');
                    if ($r['type_key'] === 'lot_purchase') {
                        [$text, $ref] = ['লট এলো · কোম্পানি মাল পাঠাল', (string) $r['ref']];
                    } elseif ($r['type_key'] === 'payment') {
                        $method = \App\Models\CompanyLedger::methodOf($note) ?? 'bank';
                        $label = \App\Models\CompanyLedger::METHODS[$method];
                        $text = 'জমা · ' . ($method === 'cash' ? 'নগদ হাতে' : $label);
                        $ref = trim(preg_replace('/^' . preg_quote($label, '/') . '\s*·?\s*/u', '', $note));
                    } else {
                        [$text, $ref] = [Bn::status($r['type_key']), str_replace('Damage returns', 'ড্যামেজ ফেরত', $note)];
                    }
                ?>
                    <tr>
                        <td class="num"><?= Bn::digits($i + 1) ?></td>
                        <td class="num"><?= e(Bn::date($r['date'])) ?></td>
                        <td><?= e($text) ?></td>
                        <td class="ls-ref"><?= e(Bn::digits($ref)) ?></td>
                        <td class="r num"><?= $r['debit'] > 0 ? e($tk($r['debit'])) : '' ?></td>
                        <td class="r num"><?= $r['credit'] > 0 ? e($tk($r['credit'])) : '' ?></td>
                        <td class="r num"><b><?= e($bal((float) $r['balance'])) ?></b></td>
                    </tr>
                <?php endforeach; ?>
                <tr class="ls-total"><td colspan="4" class="r"><b>মোট</b></td><td class="r num"><b><?= e($tk((float) $statement['debit'])) ?></b></td><td class="r num"><b><?= e($tk((float) $statement['credit'])) ?></b></td><td class="r num ls-close"><b><?= e($bal((float) $statement['closing'])) ?></b></td></tr>
            </tbody>
        </table>

        <div class="ls-sumwrap">
            <table class="ls-table ls-sum">
                <tr><td>প্রারম্ভিক জের</td><td class="r num"><?= e($bal((float) $statement['opening'])) ?></td></tr>
                <tr><td>(−) লট / মাল এসেছে</td><td class="r num"><?= e($tk($sum['lot'])) ?></td></tr>
                <tr><td>(+) ব্যাংক / বিকাশ / নগদ জমা</td><td class="r num"><?= e($tk($sum['pay'])) ?></td></tr>
                <tr><td>(+) ড্যামেজ / ফেরত</td><td class="r num"><?= e($tk($sum['other'])) ?></td></tr>
                <tr><th>সমাপনী জের (Closing)</th><th class="r num ls-big"><?= e($bal((float) $statement['closing'])) ?></th></tr>
            </table>
        </div>

        <div class="ls-words"><b>কথায়:</b> <?= e(Bn::words((float) $statement['closing'])) ?><?= abs((float) $statement['closing']) > 0.004 ? ((float) $statement['closing'] < 0 ? ' (অগ্রিম)' : ' (দিতে হবে)') : '' ?></div>
        <p class="ls-foot">মাল নিলাম = কোম্পানিকে দেনা বাড়ে · জমা দিলাম = দেনা কমে। ব্যালেন্সে “অগ্রিম” = আপনি বেশি দিয়েছেন, “দিতে হবে” = কোম্পানি পাবে। এই স্টেটমেন্ট Happy সিস্টেম থেকে তৈরি; গরমিল থাকলে ৭ দিনের মধ্যে জানান।</p>

        <div class="ls-sign"><span>প্রস্তুতকারী</span><span>পার্টনার স্বাক্ষর</span><span>কোম্পানি প্রতিনিধি</span></div>
    </article>
    <?php endif; ?>
</div>
<?php endif; ?>
<?php $this->endSection(); ?>
