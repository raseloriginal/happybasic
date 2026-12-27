<?php
use App\Support\Bn;

$value = array_sum(array_column($products, 'value'));
$dead = array_values(array_filter($products, static fn(array $p): bool => $p['sold'] === 0 && $p['stock'] > 0));
$deadValue = array_sum(array_column($dead, 'value'));
$damage = array_sum(array_column($products, 'damage_amount'));
$qty = static fn(int $pcs, array $p): string => e(Bn::unitPcs($pcs, $p['qpu'], $p['unit']));

$rows = array_map(static fn(array $p): array => [
    [$p['name'], '<a href="' . e(url('/partner/stock?product=' . $p['id'])) . '">' . e($p['name']) . '</a>'],
    [$p['stock'], $qty($p['stock'], $p)],
    [$p['value'], e(Bn::money($p['value']))],
    [$p['sold'], $qty($p['sold'], $p)],
    [$p['cover'] ?? 999999, $p['cover'] === null ? '—' : Bn::digits($p['cover']) . ' দিন'],
    [$p['reorder'], $p['reorder'] ? $qty($p['reorder'], $p) : '—'],
    [$p['expire'] ?? '9999', $p['expire'] ? e(Bn::date($p['expire'])) : '—'],
    [$p['damaged'], $p['damaged'] ? $qty($p['damaged'], $p) : '—'],
], $products);
?>
<div class="an-kpis">
    <div class="sb-card"><span>স্টকের দাম (এখন)</span><b><?= e(Bn::money($value)) ?></b></div>
    <div class="sb-card"><span>আটকে থাকা টাকা</span><b><?= e(Bn::money($deadValue)) ?></b><small class="an-delta"><?= Bn::digits(count($dead)) ?>টি পণ্য এই সময়ে বিক্রি হয়নি</small></div>
    <div class="sb-card"><span>ড্যামেজ (এই সময়ে)</span><b><?= e(Bn::money($damage)) ?></b></div>
</div>
<?php $this->include('partner.analytics.table', [
    'heading' => 'পণ্য ও স্টক',
    'head' => ['পণ্য', 'স্টক', 'স্টকের দাম', 'বিক্রি', 'আর চলবে', 'আনতে হবে (৩০ দিন)', 'সবচেয়ে কাছের মেয়াদ', 'ড্যামেজ'],
    'rows' => $rows,
]); ?>
<p class="muted small">"আর চলবে" ও "আনতে হবে" বেছে নেওয়া সময়ের গড় বিক্রি ধরে হিসাব। SR ও DSR ফিল্টার এখানে খাটে না।</p>
