<?php
use App\Support\Bn;

$active = array_values(array_filter($shops, static fn(array $s): bool => (int) $s['orders'] > 0));
$lapsed = array_values(array_filter($shops, static fn(array $s): bool => (int) $s['idle_days'] > 30));
usort($lapsed, static fn(array $a, array $b): int => $b['lifetime'] <=> $a['lifetime']);
$points = [];
foreach ($active as $s) {
    if ($s['lat'] !== null && $s['lng'] !== null) {
        $points[] = ['n' => $s['name'], 'lat' => (float) $s['lat'], 'lng' => (float) $s['lng'], 'v' => (float) $s['sales'], 't' => Bn::money((float) $s['sales'])];
    }
}
$max = max(1.0, ...array_column($areas ?: [['delivered' => 1]], 'delivered'));
?>
<div class="an-kpis">
    <div class="sb-card"><span>এই সময়ে কিনেছে</span><b><?= Bn::digits(count($active)) ?></b><small class="an-delta">দোকান</small></div>
    <div class="sb-card"><span>৩০ দিন অর্ডার নেই</span><b><?= Bn::digits(count($lapsed)) ?></b><small class="an-delta">দোকান</small></div>
</div>
<div class="an-two">
    <section class="sb-card">
        <div class="sb-card-head"><h2>ম্যাপে বিক্রি</h2><span class="sb-meta">বড় গোল = বেশি বিক্রি</span></div>
        <?php if ($points === []): ?>
            <p class="muted small">এই সময়ে লোকেশনসহ কোনো দোকানের বিক্রি নেই।</p>
        <?php else: ?>
            <div id="anMap" class="an-map" data-points="<?= e(json_encode($points, JSON_UNESCAPED_UNICODE)) ?>"
                 data-leaflet-css="<?= e(asset('vendor/leaflet/leaflet.css')) ?>" data-leaflet-js="<?= e(asset('vendor/leaflet/leaflet.js')) ?>" data-tiles-js="<?= e(asset('shared/js/map-tiles.js')) ?>"></div>
        <?php endif; ?>
    </section>
    <section class="sb-card">
        <div class="sb-card-head"><h2>এলাকা অনুযায়ী</h2><span class="sb-meta">SR-এর এলাকা ধরে</span></div>
        <?php foreach ($areas as $a): ?>
            <div class="an-row"><span class="an-row-top"><b><?= e($a['area']) ?></b><span><?= e(Bn::money($a['delivered'])) ?></span></span><i class="an-track"><i style="width:<?= round($a['delivered'] / $max * 100, 1) ?>%"></i></i></div>
        <?php endforeach; ?>
    </section>
</div>
<?php
$name = static fn(array $s): array => [$s['name'], e($s['name']) . ($s['phone'] ? '<br><small class="muted">' . e($s['phone']) . '</small>' : '')];
$tk = static fn($v): array => [$v, e(Bn::money((float) $v))];
$this->include('partner.analytics.table', [
    'heading' => 'সেরা দোকান',
    'head' => ['দোকান', 'অর্ডার', 'কিনেছে', 'নতুন বাকি', 'শেষ অর্ডার'],
    'rows' => array_map(static fn(array $s): array => [
        $name($s), [$s['orders'], Bn::digits((int) $s['orders'])], $tk($s['sales']), $tk($s['due']), [$s['last_order'], e(Bn::date($s['last_order']))],
    ], $active),
]);
$this->include('partner.analytics.table', [
    'heading' => 'অর্ডার বন্ধ করা দোকান',
    'head' => ['দোকান', 'কত দিন অর্ডার নেই', 'মোট কিনেছিল', 'শেষ অর্ডার'],
    'rows' => array_map(static fn(array $s): array => [
        $name($s), [$s['idle_days'], Bn::digits((int) $s['idle_days']) . ' দিন'], $tk($s['lifetime']), [$s['last_order'], e(Bn::date($s['last_order']))],
    ], $lapsed),
]);
