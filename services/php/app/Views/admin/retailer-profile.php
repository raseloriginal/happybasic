<?php
$this->extend('admin.layouts.main');
$taka = static fn($v): string => '৳' . number_format((float) $v);
$day = static fn(?string $d): string => $d ? date('d M Y', strtotime($d)) : '—';
$status = ['pending' => ['অপেক্ষায়', 'neutral'], 'assigned' => ['ট্রিপে', 'info'], 'delivered' => ['ডেলিভারড', 'success'], 'due' => ['বাকি', 'warning'], 'partial' => ['আংশিক', 'warning'], 'cancelled' => ['বাতিল', 'danger']];
$due = (float) $shop['due'];
$peak = max(1.0, ...array_values($months));

// Plain-language advice, most urgent first
$alerts = [];
if ($shop['segment'] === 'new') {
    $alerts[] = ['neutral', 'এখনো কোনো ডেলিভারি হয়নি।'];
} elseif ($shop['segment'] !== 'active') {
    $alerts[] = ['danger', "{$shop['since']} দিন অর্ডার নেই" . ($shop['cycle'] ? " (সাধারণত {$shop['cycle']} দিন পরপর নেয়)" : '') . '। যোগাযোগ করুন।'];
}
if ($oldest !== null && $oldest > 30) {
    $alerts[] = ['warning', "সবচেয়ে পুরনো বাকি {$oldest} দিনের।"];
}
foreach ($dues as $d) {
    if ($d['limit'] !== null && $d['due'] > (float) $d['limit']) {
        $alerts[] = ['danger', "{$d['partner']}-এ বাকি লিমিট পার হয়েছে।"];
    }
}
if ($shop['next'] && $shop['segment'] === 'active') {
    $left = (int) round((strtotime($shop['next']) - strtotime(date('Y-m-d'))) / 86400);
    $alerts[] = ['success', $left > 0 ? "আনুমানিক {$left} দিনের মধ্যে ({$day($shop['next'])}) অর্ডার আসতে পারে।" : 'অর্ডারের সময় হয়ে গেছে, আজই যাওয়া ভালো।'];
}
if ($twins) {
    $alerts[] = ['warning', 'একই ফোন বা লোকেশনে আরো ' . count($twins) . ' টি দোকান আছে (ডুপ্লিকেট হতে পারে)।'];
}

$bars = static function (array $data) use ($taka): void {
    if (!$data) {
        echo '<p class="muted small">ডাটা নেই</p>';
        return;
    }
    $max = max(1.0, ...array_values($data));
    foreach (array_slice($data, 0, 6, true) as $label => $value) {
        echo '<div class="rp-bar"><div><span>' . e($label) . '</span><strong>' . e($taka($value)) . '</strong></div><i style="width:' . round($value / $max * 100) . '%"></i></div>';
    }
};
?>

<?php $this->section('content'); ?>
<div class="rp" id="rpProfile">
    <div class="rp-actions">
        <a class="text-link" href="<?= e(url('/admin/retailers')) ?>">← সব দোকান</a>
        <button type="button" class="btn btn-secondary btn-sm" data-rp-print>প্রিন্ট / PDF</button>
    </div>

    <section class="bento-card rp-head">
        <?php if ($shop['photo_path']): ?>
            <img class="rp-photo rp-photo-lg" src="<?= e(url($shop['photo_path'])) ?>" alt="">
        <?php else: ?>
            <span class="rp-photo rp-photo-lg"><?= e(mb_substr((string) $shop['name'], 0, 1)) ?></span>
        <?php endif; ?>
        <div class="rp-head-main">
            <h2><?= e($shop['name']) ?> <span class="muted small">#<?= (int) $shop['id'] ?></span></h2>
            <p class="muted"><?= e($shop['owner_name'] ?: 'মালিকের নাম নেই') ?> · <?= e($shop['address']) ?></p>
            <p class="muted small">যোগ হয়েছে <?= e($day($shop['created_at'])) ?><?= $sr ? ' · যোগ করেছে ' . e($sr) : '' ?><?= $shop['status'] === 'active' ? '' : ' · নিষ্ক্রিয়' ?></p>
            <div class="rp-btns">
                <?php if ($shop['phone']): ?><a class="btn btn-primary btn-sm" href="tel:<?= e($shop['phone']) ?>" data-no-spa>কল <?= e($shop['phone']) ?></a><?php endif; ?>
                <a class="btn btn-secondary btn-sm" href="https://www.google.com/maps/search/?api=1&query=<?= e($shop['lat'] . ',' . $shop['lng']) ?>" target="_blank" rel="noopener">ম্যাপে খুলুন</a>
                <?php $this->include('admin.retailer-actions', ['shop' => $shop]); ?>
            </div>
        </div>
        <div class="rp-score">
            <div class="rp-ring g-<?= e($shop['grade']) ?>" style="--p:<?= (int) $shop['score'] ?>"><strong><?= $shop['score'] === null ? '—' : (int) $shop['score'] ?></strong><span><?= e($shop['grade']) ?> গ্রেড</span></div>
        </div>
    </section>

    <div class="rp-kpis">
        <?php foreach ([
            ['মোট কেনা', $taka($shop['total'])],
            ['কেনার দিন', number_format($shop['visits'])],
            ['গড় বিল', $taka($shop['avg'])],
            ['বাকি', $taka($due)],
            ['পরের অর্ডার (আনুমানিক)', $shop['next'] ? $day($shop['next']) : 'যথেষ্ট ডাটা নেই'],
        ] as [$label, $value]): ?>
            <div class="rp-kpi"><span><?= e($label) ?></span><strong><?= e($value) ?></strong></div>
        <?php endforeach; ?>
    </div>

    <?php foreach ($alerts as [$tone, $text]): ?>
        <div class="rp-alert rp-alert-<?= $tone ?>"><?= e($text) ?></div>
    <?php endforeach; ?>

    <div class="tabs-bar" role="tablist">
        <?php foreach (['summary' => 'সারাংশ', 'buy' => 'কেনাকাটা', 'due' => 'বাকি', 'damage' => 'ড্যামেজ', 'time' => 'টাইমলাইন'] as $k => $v): ?>
            <button type="button" class="tab-btn <?= $k === 'summary' ? 'is-active' : '' ?>" data-rp-tab="<?= $k ?>"><?= $v ?></button>
        <?php endforeach; ?>
    </div>

    <div data-rp-panel="summary" class="rp-grid">
        <section class="bento-card rp-wide">
            <h3 class="card-title">গত ১২ মাসের কেনা</h3>
            <div class="rp-chart">
                <?php foreach ($months as $month => $amount): ?>
                    <div title="<?= e(date('M Y', strtotime($month . '-01')) . ': ' . $taka($amount)) ?>"><i style="height:<?= round($amount / $peak * 100) ?>%"></i><span><?= e(date('M', strtotime($month . '-01'))) ?></span></div>
                <?php endforeach; ?>
            </div>
        </section>

        <section class="bento-card">
            <h3 class="card-title">স্কোরের হিসাব</h3>
            <?php if (!$shop['parts']): ?><p class="muted small">অর্ডার হলে স্কোর আসবে।</p><?php endif; ?>
            <?php foreach ($shop['parts'] as $label => [$got, $max]): ?>
                <div class="rp-bar"><div><span><?= e($label) ?></span><strong><?= $got ?> / <?= $max ?></strong></div><i style="width:<?= round($got / $max * 100) ?>%"></i></div>
            <?php endforeach; ?>
        </section>

        <section class="bento-card">
            <h3 class="card-title">প্রেডিকশন</h3>
            <?php if ($shop['visits'] < 3): ?>
                <p class="muted small">যথেষ্ট ডাটা নেই। অন্তত ৩ দিন কেনা লাগবে।</p>
            <?php else: ?>
                <dl class="rp-dl">
                    <dt>কতদিন পরপর কেনে</dt><dd><?= (int) $shop['cycle'] ?> দিন</dd>
                    <dt>মাসিক সম্ভাব্য বিক্রি</dt><dd><?= e($taka($shop['forecast'])) ?></dd>
                    <dt>পরামর্শকৃত বাকি লিমিট</dt><dd><?= $limit ? e($taka($limit)) : 'বাকি না দেওয়া ভালো' ?></dd>
                    <dt>ভরসা</dt><dd><?= $shop['visits'] >= 8 ? 'ভালো' : ($shop['visits'] >= 5 ? 'মাঝারি' : 'কম') ?></dd>
                </dl>
            <?php endif; ?>
        </section>

        <section class="bento-card">
            <h3 class="card-title">পরের অর্ডারে যা নিতে পারে</h3>
            <?php if (!$basket): ?><p class="muted small">যথেষ্ট ডাটা নেই</p><?php endif; ?>
            <dl class="rp-dl">
                <?php foreach ($basket as $b): ?><dt><?= e($b['name']) ?></dt><dd><?= number_format($b['pcs']) ?> পিস · <?= $b['chance'] ?>%</dd><?php endforeach; ?>
            </dl>
        </section>

        <section class="bento-card">
            <h3 class="card-title">নতুন পণ্য সাজেশন</h3>
            <p class="card-subtitle">আশেপাশের (~১ কিমি) দোকান নেয়, এ নেয় না</p>
            <?php if (!$suggest): ?><p class="muted small">কোনো সাজেশন নেই</p><?php endif; ?>
            <dl class="rp-dl">
                <?php foreach ($suggest as $s): ?><dt><?= e($s['name']) ?></dt><dd><?= (int) $s['shops'] ?> দোকান</dd><?php endforeach; ?>
            </dl>
        </section>

        <section class="bento-card rp-wide">
            <h3 class="card-title">লোকেশন</h3>
            <div class="rp-map" id="rpMap" data-lat="<?= e($shop['lat']) ?>" data-lng="<?= e($shop['lng']) ?>"
                 data-leaflet-css="<?= e(asset('vendor/leaflet/leaflet.css')) ?>" data-leaflet-js="<?= e(asset('vendor/leaflet/leaflet.js')) ?>" data-tiles-js="<?= e(asset('shared/js/map-tiles.js')) ?>"></div>
            <?php if ($twins): ?>
                <h3 class="card-title">সম্ভাব্য ডুপ্লিকেট</h3>
                <?php foreach ($twins as $t): ?>
                    <p><a class="text-link" href="<?= e(url('/admin/retailers/' . $t['id'])) ?>">#<?= (int) $t['id'] ?> <?= e($t['name']) ?></a> <span class="muted small"><?= e($t['phone']) ?></span></p>
                <?php endforeach; ?>
            <?php endif; ?>
        </section>
    </div>

    <div data-rp-panel="buy" class="rp-grid" hidden>
        <section class="bento-card"><h3 class="card-title">পার্টনার অনুযায়ী</h3><?php $bars($split['partner']); ?></section>
        <section class="bento-card"><h3 class="card-title">কোম্পানি অনুযায়ী</h3><?php $bars($split['company']); ?></section>
        <section class="bento-card"><h3 class="card-title">SR অনুযায়ী</h3><?php $bars($split['sr']); ?></section>
        <section class="bento-card">
            <h3 class="card-title">আপনার আয়</h3>
            <p class="kpi-value"><?= e($taka($fee)) ?></p>
            <p class="muted small">এই দোকানের বিক্রি থেকে platform fee</p>
        </section>

        <section class="panel rp-wide">
            <div class="panel-head"><h3 class="card-title">সেরা পণ্য</h3></div>
            <div class="table-wrap"><table class="data-table">
                <thead><tr><th>পণ্য</th><th class="text-right">পিস</th><th class="text-right">টাকা</th></tr></thead>
                <tbody>
                <?php foreach (array_slice($products, 0, 15) as $p): ?>
                    <tr><td><?= e($p['name']) ?></td><td class="text-right tabular"><?= number_format($p['pcs']) ?></td><td class="text-right tabular"><?= e($taka($p['amt'])) ?></td></tr>
                <?php endforeach; ?>
                </tbody>
            </table></div>
        </section>

        <section class="panel rp-wide">
            <div class="panel-head"><h3 class="card-title">অর্ডার (<?= count($orders) ?>)</h3></div>
            <div class="table-wrap"><table class="data-table">
                <thead><tr><th>অর্ডার</th><th>কোম্পানি / পার্টনার</th><th>SR</th><th>অবস্থা</th><th class="text-right">অর্ডার</th><th class="text-right">ডেলিভারি</th></tr></thead>
                <tbody>
                <?php foreach (array_slice($orders, 0, 100) as $o): [$label, $tone] = $status[$o['status']]; ?>
                    <tr>
                        <td><span class="cell-primary mono"><?= e($o['order_code']) ?></span><span class="cell-sub"><?= e($day($o['order_date'])) ?></span></td>
                        <td><?= e($o['company']) ?><span class="cell-sub"><?= e($o['partner']) ?></span></td>
                        <td><?= e($o['sr'] ?? 'রেডি সেল') ?></td>
                        <td><span class="badge badge-<?= $tone ?>"><?= e($label) ?></span></td>
                        <td class="text-right tabular"><?= e($taka($o['order_sr_total'])) ?></td>
                        <td class="text-right tabular"><?= e($taka($o['delivered_sr_total'])) ?></td>
                    </tr>
                <?php endforeach; ?>
                </tbody>
            </table></div>
            <?php if (!$orders): ?><div class="empty-state"><p>কোনো অর্ডার নেই</p></div><?php endif; ?>
        </section>
    </div>

    <div data-rp-panel="due" class="rp-grid" hidden>
        <section class="panel rp-wide">
            <div class="panel-head"><h3 class="card-title">পার্টনার অনুযায়ী বাকি</h3><?php if ($oldest !== null): ?><span class="muted small">সবচেয়ে পুরনো: <?= $oldest ?> দিন</span><?php endif; ?></div>
            <div class="table-wrap"><table class="data-table">
                <thead><tr><th>পার্টনার</th><th class="text-right">বাকি</th><th class="text-right">লিমিট</th></tr></thead>
                <tbody>
                <?php foreach ($dues as $d): ?>
                    <tr><td><?= e($d['partner']) ?></td><td class="text-right tabular"><?= e($taka($d['due'])) ?></td><td class="text-right tabular"><?= $d['limit'] === null ? '—' : e($taka($d['limit'])) ?></td></tr>
                <?php endforeach; ?>
                </tbody>
            </table></div>
            <?php if (!$dues): ?><div class="empty-state"><p>কোনো বাকি নেই</p></div><?php endif; ?>
        </section>
        <section class="panel rp-wide">
            <div class="panel-head"><h3 class="card-title">বাকি আদায়ের ইতিহাস</h3></div>
            <div class="table-wrap"><table class="data-table">
                <thead><tr><th>তারিখ</th><th>কীভাবে</th><th>পার্টনার</th><th class="text-right">টাকা</th></tr></thead>
                <tbody>
                <?php foreach ($collections as $c): ?>
                    <tr><td><?= e($day($c['at'])) ?></td><td><?= e($c['how']) ?></td><td><?= e($c['partner']) ?></td><td class="text-right tabular"><?= e($taka($c['amount'])) ?></td></tr>
                <?php endforeach; ?>
                </tbody>
            </table></div>
            <?php if (!$collections): ?><div class="empty-state"><p>কোনো আদায় নেই</p></div><?php endif; ?>
        </section>
    </div>

    <div data-rp-panel="damage" class="rp-grid" hidden>
        <section class="bento-card"><h3 class="card-title">বাতিল অর্ডার</h3><p class="kpi-value"><?= (int) $shop['cancelled'] ?></p><p class="muted small">মোট <?= (int) $shop['orders'] ?> অর্ডারের মধ্যে</p></section>
        <section class="bento-card"><h3 class="card-title">কম নেওয়া মাল</h3><p class="kpi-value"><?= number_format($short) ?> পিস</p><p class="muted small">অর্ডার করেছিল, ডেলিভারিতে নেয়নি</p></section>
        <section class="panel rp-wide">
            <div class="panel-head"><h3 class="card-title">ড্যামেজ</h3></div>
            <div class="table-wrap"><table class="data-table">
                <thead><tr><th>তারিখ</th><th>পণ্য</th><th class="text-right">পিস</th><th class="text-right">টাকা</th></tr></thead>
                <tbody>
                <?php foreach ($damages as $d): ?>
                    <tr><td><?= e($day($d['created_at'])) ?></td><td><?= e($d['product']) ?><span class="cell-sub"><?= e($d['company']) ?><?= $d['note'] ? ' · ' . e($d['note']) : '' ?></span></td><td class="text-right tabular"><?= (int) $d['qty_pcs'] ?></td><td class="text-right tabular"><?= e($taka($d['amount'])) ?></td></tr>
                <?php endforeach; ?>
                </tbody>
            </table></div>
            <?php if (!$damages): ?><div class="empty-state"><p>কোনো ড্যামেজ নেই</p></div><?php endif; ?>
        </section>
        <?php $reasons = array_filter($orders, static fn(array $o): bool => $o['status'] === 'cancelled'); ?>
        <?php if ($reasons): ?>
            <section class="bento-card rp-wide">
                <h3 class="card-title">বাতিলের কারণ</h3>
                <dl class="rp-dl">
                    <?php foreach ($reasons as $o): ?><dt><?= e($day($o['order_date'])) ?> · <?= e($o['order_code']) ?></dt><dd><?= e($o['cancel_reason'] ?: 'কারণ লেখা নেই') ?></dd><?php endforeach; ?>
                </dl>
            </section>
        <?php endif; ?>
    </div>

    <div data-rp-panel="time" hidden>
        <section class="bento-card">
            <ul class="rp-timeline">
                <?php foreach ($events as $ev): ?>
                    <li><time><?= e($day((string) $ev['at'])) ?></time><span class="badge badge-neutral"><?= e($ev['kind']) ?></span><span><?= e($ev['text']) ?></span></li>
                <?php endforeach; ?>
            </ul>
        </section>
    </div>
    <?php $this->include('admin.retailer-drawer'); ?>
</div>
<?php $this->endSection(); ?>
