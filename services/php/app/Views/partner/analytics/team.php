<?php
use App\Support\Bn;

$pct = static function (float $done, float $all): array {
    $v = $all > 0 ? round($done / $all * 100, 1) : 0;

    return [$v, $all > 0 ? Bn::digits((string) $v) . '%' : '—'];
};
$num = static fn($v): array => [$v, Bn::digits((string) (float) $v)];
$tk = static fn($v): array => [$v, e(Bn::money((float) $v))];

$this->include('partner.analytics.table', [
    'heading' => 'SR-এর কাজ',
    'head' => ['SR', 'অর্ডার', 'বাতিল', 'দোকান', 'অর্ডারের টাকা', 'ডেলিভারি', 'ডেলিভারি হার', 'নতুন বাকি'],
    'rows' => array_map(static fn(array $r): array => [
        [$r['name'], e($r['name']) . '<br><small class="muted">' . e($r['area']) . '</small>'],
        $num($r['orders']), $num($r['cancelled']), $num($r['shops']), $tk($r['ordered']), $tk($r['delivered']),
        $pct((float) $r['delivered'], (float) $r['ordered']), $tk($r['due']),
    ], $srs),
]);
$this->include('partner.analytics.table', [
    'heading' => 'DSR-এর কাজ',
    'head' => ['DSR', 'ট্রিপ', 'ডেলিভারি', 'ডেলিভারি হার', 'নতুন বাকি', 'পুরনো বাকি আদায়', 'ট্রিপ খরচ'],
    'rows' => array_map(static fn(array $r): array => [
        [$r['name'], e($r['name'])], $num($r['trips']), $tk($r['delivered']), $pct((float) $r['delivered'], (float) $r['ordered']),
        $tk($r['due']), $tk($r['collected']), $tk($r['expense']),
    ], $dsrs),
]);
$this->include('partner.analytics.table', [
    'heading' => 'DSR-এর হাজিরা ও বেতন',
    'head' => ['DSR', 'উপস্থিত (দিন)', 'অনুপস্থিত', 'দেরি (দিন)', 'বেতন দেওয়া', 'অগ্রিম', 'ক্যাশ শর্ট'],
    'rows' => array_map(static fn(array $r): array => [
        [$r['name'], e($r['name'])], $num($r['present']), $num($r['absent']), $num($r['late']), $tk($r['salary']), $tk($r['advance']), $tk($r['short_amount']),
    ], $dsrs),
]);
