<?php
use App\Support\Bn;

$due = array_sum($money['aging']);
$owed = array_sum(array_column($money['companies'], 'balance'));
$bars = static function (array $rows): void {
    if ($rows === []) {
        echo '<p class="muted small">কোনো তথ্য নেই।</p>';
        return;
    }
    $max = max(1.0, ...array_column($rows, 1));
    foreach ($rows as [$label, $v]) {
        echo '<div class="an-row"><span class="an-row-top"><b>' . e($label) . '</b><span>' . e(Bn::money($v)) . '</span></span><i class="an-track"><i style="width:' . round(max(0, $v) / $max * 100, 1) . '%"></i></i></div>';
    }
};
?>
<div class="an-kpis">
    <div class="sb-card"><span>ভ্যান থেকে ক্যাশ</span><b><?= e(Bn::money($money['trip_cash'])) ?></b></div>
    <div class="sb-card"><span>গুদাম বিক্রির ক্যাশ</span><b><?= e(Bn::money($money['warehouse_cash'])) ?></b></div>
    <div class="sb-card"><span>ক্যাশ শর্ট</span><b><?= e(Bn::money($money['short'])) ?></b><small class="an-delta">বেশি এসেছে <?= e(Bn::money($money['over'])) ?></small></div>
    <div class="sb-card"><span>কোম্পানিকে দেওয়া</span><b><?= e(Bn::money($money['paid_companies'])) ?></b></div>
    <a class="sb-card" href="<?= e(url('/partner/dues')) ?>"><span>দোকানে বাকি (এখন)</span><b><?= e(Bn::money($due)) ?></b><small class="an-delta">বিস্তারিত →</small></a>
    <a class="sb-card" href="<?= e(url('/partner/bank')) ?>"><span>কোম্পানির পাওনা (এখন)</span><b><?= e(Bn::money($owed)) ?></b><small class="an-delta">বিস্তারিত →</small></a>
</div>
<div class="an-two">
    <section class="sb-card">
        <div class="sb-card-head"><h2>বাকি কত দিনের পুরনো</h2></div>
        <?php $bars(array_map(null, array_keys($money['aging']), array_values($money['aging']))); ?>
    </section>
    <section class="sb-card">
        <div class="sb-card-head"><h2>ট্রিপ খরচ কোথায় গেল</h2></div>
        <?php $bars(array_map(static fn(array $x): array => [Bn::expenseCategory((string) $x['category']), (float) $x['amount']], $money['expenses'])); ?>
    </section>
</div>
<?php $this->include('partner.analytics.table', [
    'heading' => 'কোম্পানি লেজার',
    'head' => ['কোম্পানি', 'মোট মাল এসেছে', 'মোট টাকা দেওয়া', 'ব্যালেন্স (পাওনা)', 'শেষ লেনদেন'],
    'rows' => array_map(static fn(array $c): array => [
        [$c['name'], '<a href="' . e(url('/partner/bank?company=' . $c['id'])) . '">' . e($c['name']) . '</a>'],
        [$c['purchases'], e(Bn::money($c['purchases']))],
        [$c['payments'], e(Bn::money($c['payments']))],
        [$c['balance'], e(Bn::money($c['balance']))],
        [$c['last_entry'] ?? '', $c['last_entry'] ? e(Bn::date($c['last_entry'])) : '—'],
    ], $money['companies']),
]); ?>
<p class="muted small">এই ট্যাবে শুধু সময়ের ফিল্টার খাটে। বাকি, পাওনা ও লেজার সব সময়ের হিসাব।</p>
