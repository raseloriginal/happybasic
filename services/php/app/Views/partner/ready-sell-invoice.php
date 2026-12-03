<?php
use App\Support\Bn;

$s = $sale;
$p = $partner ?? [];
$tk = static fn(float $v): string => '৳' . Bn::digits(number_format($v, 2) === number_format(round($v), 2) ? number_format($v, 0) : number_format($v, 2));
$total = (float) $s['total'];
$paid = (float) $s['paid'];
$due = (float) $s['due'];
$prev = (float) $s['prev_due'];
$home = $s['retailer_id'] === null;
$qty = static function (array $it): string {
    $pcs = (int) $it['pcs'];
    $per = max(1, (int) $it['qty_per_unit']);
    if ($per === 1) {
        return Bn::digits((string) $pcs) . ' পিস';
    }
    $u = intdiv($pcs, $per);
    $r = $pcs % $per;

    return trim(($u ? Bn::digits((string) $u) . ' ' . Bn::unitType((string) $it['unit_type']) : '') . ($r ? ' ' . Bn::digits((string) $r) . ' পিস' : ''));
};
?>
<!doctype html>
<html lang="bn">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>ইনভয়েস <?= e($s['sale_code']) ?></title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+Bengali:wght@400;600;700;800&display=swap" rel="stylesheet">
<style>
    * { box-sizing: border-box; }
    body { margin: 0; background: #E9EDF4; font-family: 'Noto Sans Bengali', system-ui, sans-serif; color: #121A2B; }
    .bar { position: sticky; top: 0; z-index: 2; display: flex; align-items: center; gap: 12px; padding: 12px 20px; background: #fff; border-bottom: 1px solid #DDE3ED; }
    .bar span { flex: 1; text-align: center; font-weight: 700; color: #5B6577; }
    .bar a, .bar button { height: 40px; padding: 0 16px; border-radius: 12px; border: 1px solid #C9D2E0; background: #fff; color: #121A2B; font: 700 14px inherit; font-family: inherit; display: inline-flex; align-items: center; text-decoration: none; cursor: pointer; }
    .bar button { border: 0; background: #1F5FD6; color: #fff; }
    .page { width: 210mm; min-height: 297mm; margin: 20px auto; background: #fff; box-shadow: 0 10px 30px -12px rgba(18, 26, 43, .35); }
    .copy { height: 148.5mm; padding: 9mm 12mm 7mm; display: flex; flex-direction: column; gap: 3mm; overflow: hidden; }
    .copy + .copy { border-top: 1.5px dashed #888; }
    .hd { display: flex; align-items: center; gap: 12px; padding-bottom: 3mm; border-bottom: 2px solid #121A2B; }
    .hd img { width: 46px; height: 46px; object-fit: contain; }
    .hd .logo { width: 46px; height: 46px; border-radius: 10px; background: #1F5FD6; color: #fff; display: grid; place-items: center; font-weight: 800; font-size: 20px; }
    .hd .biz { flex: 1; display: flex; flex-direction: column; }
    .hd .biz b { font-size: 18px; }
    .hd .biz small { font-size: 11px; color: #5B6577; }
    .hd .no { display: flex; flex-direction: column; align-items: flex-end; }
    .hd .no span { padding: 2px 10px; border-radius: 999px; background: #EEF3FD; color: #1F5FD6; font-size: 11px; font-weight: 700; }
    .hd .no b { font-size: 15px; margin-top: 2px; }
    .meta { display: grid; grid-template-columns: 1fr auto; gap: 1mm 6mm; font-size: 12px; }
    .meta span:nth-child(even) { text-align: right; color: #5B6577; }
    table { width: 100%; border-collapse: collapse; font-size: 12px; }
    th { text-align: left; padding: 4px 6px; background: #F2F5FA; font-size: 11px; color: #5B6577; }
    td { padding: 4px 6px; border-bottom: 1px solid #E6EAF1; }
    .r { text-align: right; white-space: nowrap; }
    .co td { background: #FAFBFD; font-size: 11px; font-weight: 700; color: #5B6577; padding-top: 3px; padding-bottom: 3px; }
    .ft { margin-top: auto; display: flex; align-items: flex-end; gap: 6mm; }
    .stamp { flex: 1; display: flex; align-items: center; justify-content: center; }
    .stamp span { padding: 6px 14px; border: 2.5px solid; border-radius: 8px; font-weight: 800; font-size: 16px; transform: rotate(-6deg); letter-spacing: .04em; }
    .stamp .ok { color: #138A4E; border-color: #138A4E; }
    .stamp .due { color: #C0352B; border-color: #C0352B; }
    .sum { width: 70mm; font-size: 12px; }
    .sum div { display: flex; justify-content: space-between; padding: 2px 0; }
    .sum .big { border-top: 1.5px solid #121A2B; margin-top: 2px; padding-top: 4px; font-weight: 800; font-size: 14px; }
    .sum .red { color: #C0352B; }
    .sig { display: flex; justify-content: space-between; align-items: flex-end; padding-top: 7mm; font-size: 11px; color: #5B6577; }
    .sig span:not(:nth-child(2)) { width: 45mm; padding-top: 3px; border-top: 1px solid #121A2B; text-align: center; color: #121A2B; }
    @page { size: A4; margin: 0; }
    @media print { body { background: #fff; } .bar { display: none; } .page { margin: 0; box-shadow: none; } }
</style>
</head>
<body>
<div class="bar">
    <a href="<?= e(url('/partner/ready-sell')) ?>">‹ রেডি সেলে ফিরুন</a>
    <span>A4 · 2 কপি · উপরে অফিস কপি · নিচে কাস্টমার কপি · মাঝের দাগে কাটুন ✂</span>
    <button type="button" onclick="window.print()">🖨 প্রিন্ট করুন</button>
</div>
<div class="page">
    <?php foreach (['অফিস কপি', 'কাস্টমার কপি'] as $label): ?>
        <section class="copy">
            <div class="hd">
                <?php if (!empty($p['logo_path'])): ?><img src="<?= e(url((string) $p['logo_path'])) ?>" alt=""><?php else: ?><span class="logo"><?= e(mb_substr((string) ($p['name'] ?? 'H'), 0, 1)) ?></span><?php endif; ?>
                <span class="biz"><b><?= e($p['name'] ?? '') ?></b><small><?= e(Bn::digits(trim(($p['address'] ?? '') . (!empty($p['phone']) ? ' · ' . $p['phone'] : ''), ' ·'))) ?><?= !empty($p['trade_license']) ? ' · ট্রেড লাই: ' . e(Bn::digits((string) $p['trade_license'])) : '' ?></small></span>
                <span class="no"><span><?= $label ?></span><b><?= e(Bn::digits($s['sale_code'])) ?></b></span>
            </div>
            <div class="meta">
                <span><?= $home ? 'ক্রেতা' : 'দোকান' ?>: <b><?= e($s['customer_name']) ?></b></span>
                <span><?= e(Bn::digits(date('d/m/Y · h:i A', strtotime((string) $s['created_at'])))) ?></span>
                <span><?= $home ? 'গুদাম থেকে নগদ বিক্রি' : 'দোকানদার: ' . e($s['owner_name'] ?: '—') . ' · ' . e(Bn::digits((string) ($s['customer_phone'] ?: '—'))) ?></span>
                <span>রেডি সেল · বিক্রেতা: <?= e($s['seller'] ?? '—') ?></span>
            </div>
            <table>
                <thead><tr><th>#</th><th>পণ্য</th><th class="r">পরিমাণ</th><th class="r">দর/পিস</th><th class="r">টাকা</th></tr></thead>
                <tbody>
                <?php $i = 0; $lastCo = null; foreach ($items as $it): ?>
                    <?php if (count(array_unique(array_column($items, 'company'))) > 1 && $it['company'] !== $lastCo): $lastCo = $it['company']; ?>
                        <tr class="co"><td colspan="5"><?= e($it['company']) ?></td></tr>
                    <?php endif; ?>
                    <tr>
                        <td><?= Bn::digits((string) ++$i) ?></td>
                        <td><?= e($it['name']) ?></td>
                        <td class="r"><?= e($qty($it)) ?></td>
                        <td class="r"><?= $tk((float) $it['rate']) ?></td>
                        <td class="r"><b><?= $tk((int) $it['pcs'] * (float) $it['rate']) ?></b></td>
                    </tr>
                <?php endforeach; ?>
                </tbody>
            </table>
            <div class="ft">
                <div class="stamp"><?= $due > 0 ? '<span class="due">বাকি ' . $tk($due) . '</span>' : '<span class="ok">PAID ✓</span>' ?></div>
                <div class="sum">
                    <div><span>মোট বিল</span><b><?= $tk($total) ?></b></div>
                    <div><span>জমা দিল</span><span><?= $tk($paid) ?></span></div>
                    <div><span>এই বিলের বাকি</span><span><?= $tk($due) ?></span></div>
                    <?php if (!$home): ?>
                        <div><span>আগের বাকি</span><span><?= $tk($prev) ?></span></div>
                        <div class="big<?= $prev + $due > 0 ? ' red' : '' ?>"><span>মোট বাকি এখন</span><span><?= $tk($prev + $due) ?></span></div>
                    <?php endif; ?>
                </div>
            </div>
            <div class="sig"><span>ক্রেতার সই</span><span>ধন্যবাদ · আবার আসবেন</span><span>বিক্রেতার সই</span></div>
        </section>
    <?php endforeach; ?>
</div>
</body>
</html>
