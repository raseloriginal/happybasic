<?php
$this->extend('admin.layouts.main');
$segments = ['active' => ['সক্রিয়', 'success'], 'risk' => ['ঝুঁকিতে', 'warning'], 'lost' => ['হারানো', 'danger'], 'new' => ['অর্ডার নেই', 'neutral']];
$taka = static fn(float $v): string => '৳' . number_format($v);
$link = static fn(array $change): string => url('/admin/retailers') . '?' . http_build_query(array_filter(
    $change + ['q' => $q, 'filter' => $filter, 'sort' => $sort],
    static fn($v): bool => $v !== '' && $v !== null
));
?>

<?php $this->section('content'); ?>
<div class="rp">
    <div class="rp-kpis">
        <?php foreach ([
            ['মোট দোকান', number_format($summary['shops']), ''],
            ['সক্রিয়', number_format($summary['active']), 'active'],
            ['ঝুঁকিতে', number_format($summary['risk']), 'risk'],
            ['হারানো', number_format($summary['lost']), 'lost'],
            ['মোট বাকি · ' . number_format($summary['owing']) . ' দোকান', $taka($summary['due']), 'due'],
        ] as [$label, $value, $key]): ?>
            <a class="rp-kpi <?= $filter === $key ? 'is-on' : '' ?>" href="<?= e($link(['filter' => $key, 'page' => null])) ?>">
                <span><?= e($label) ?></span><strong><?= e($value) ?></strong>
            </a>
        <?php endforeach; ?>
    </div>

    <section class="panel">
        <form class="toolbar" method="GET" action="<?= e(url('/admin/retailers')) ?>" id="rpFilter">
            <div class="toolbar-filters">
                <div class="search-box"><input type="search" name="q" value="<?= e($q) ?>" placeholder="নাম, ফোন, ঠিকানা বা #আইডি" aria-label="Search retailers"></div>
                <select name="filter" class="select-input" aria-label="Filter">
                    <?php foreach (['' => 'সব দোকান', 'active' => 'সক্রিয়', 'risk' => 'ঝুঁকিতে', 'lost' => 'হারানো', 'new' => 'অর্ডার নেই', 'due' => 'বাকি আছে', 'A' => 'A গ্রেড', 'B' => 'B গ্রেড', 'C' => 'C গ্রেড', 'D' => 'D গ্রেড', 'deleted' => 'ডিলিট করা'] as $k => $v): ?>
                        <option value="<?= e($k) ?>" <?= $filter === (string) $k ? 'selected' : '' ?>><?= e($v) ?></option>
                    <?php endforeach; ?>
                </select>
                <select name="sort" class="select-input" aria-label="Sort">
                    <?php foreach (['total' => 'বেশি কেনা আগে', 'score' => 'স্কোর', 'due' => 'বেশি বাকি', 'last' => 'সাম্প্রতিক অর্ডার', 'name' => 'নাম'] as $k => $v): ?>
                        <option value="<?= e($k) ?>" <?= $sort === $k ? 'selected' : '' ?>><?= e($v) ?></option>
                    <?php endforeach; ?>
                </select>
                <button type="submit" class="btn btn-primary btn-sm">খুঁজুন</button>
            </div>
            <span class="muted small"><?= number_format($found) ?> টি দোকান · <a class="text-link" href="<?= e(url('/admin/retailers/duplicates')) ?>">ডুপ্লিকেট দোকান</a></span>
        </form>

        <div class="table-wrap">
            <table class="data-table rp-table">
                <colgroup><col style="width:44px"><col><col style="width:84px"><col style="width:104px"><col style="width:112px"><col style="width:96px"><col style="width:112px"><col style="width:220px"></colgroup>
                <thead><tr><th><input type="checkbox" class="rp-pick" data-rp-pick-all aria-label="সব বাছাই"></th><th>দোকান</th><th>গ্রেড</th><th>অবস্থা</th><th class="text-right">মোট কেনা</th><th class="text-right">বাকি</th><th class="text-right">শেষ অর্ডার</th><th class="text-right">অ্যাকশন</th></tr></thead>
                <tbody>
                <?php foreach ($rows as $s): [$label, $tone] = $segments[$s['segment']]; ?>
                    <tr>
                        <td><input type="checkbox" class="rp-pick" aria-label="ম্যাপের জন্য বাছাই" data-rp-pick="<?= e(json_encode(['name' => $s['name'], 'lat' => (float) $s['lat'], 'lng' => (float) $s['lng']], JSON_UNESCAPED_UNICODE)) ?>"></td>
                        <td>
                            <a class="rp-shop" href="<?= e(url('/admin/retailers/' . $s['id'])) ?>">
                                <?php if ($s['photo_path']): ?>
                                    <img class="rp-photo" src="<?= e(url($s['photo_path'])) ?>" alt="" loading="lazy">
                                <?php else: ?>
                                    <span class="rp-photo"><?= e(mb_substr((string) $s['name'], 0, 1)) ?></span>
                                <?php endif; ?>
                                <span><span class="cell-primary"><?= e($s['name']) ?></span><span class="cell-sub">#<?= (int) $s['id'] ?> · <?= e($s['phone'] ?: 'ফোন নেই') ?> · <?= e(mb_strimwidth((string) $s['address'], 0, 40, '…')) ?></span></span>
                            </a>
                        </td>
                        <td><span class="rp-grade g-<?= e($s['grade']) ?>"><?= e($s['grade']) ?></span><?= $s['score'] !== null ? ' <span class="muted small">' . (int) $s['score'] . '</span>' : '' ?></td>
                        <td><span class="badge badge-<?= $tone ?>"><?= e($label) ?></span></td>
                        <td class="text-right tabular"><?= $s['total'] > 0 ? e($taka($s['total'])) : '—' ?></td>
                        <td class="text-right tabular <?= $s['due'] > 0 ? 'rp-red' : 'muted' ?>"><?= $s['due'] > 0 ? e($taka($s['due'])) : '—' ?></td>
                        <td class="text-right nowrap"><?= $s['last'] ? e($s['since'] === 0 ? 'আজ' : $s['since'] . ' দিন আগে') : '—' ?></td>
                        <td class="text-right nowrap"><?php $this->include('admin.retailer-actions', ['shop' => $s]); ?></td>
                    </tr>
                <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <?php if (!$rows): ?><div class="empty-state"><p>কোনো দোকান পাওয়া যায়নি।</p></div><?php endif; ?>

        <?php if ($pages > 1): ?>
            <div class="rp-pager">
                <?php if ($page > 1): ?><a class="btn btn-secondary btn-sm" href="<?= e($link(['page' => $page - 1])) ?>">← আগের</a><?php endif; ?>
                <span class="muted small">পেজ <?= $page ?> / <?= $pages ?></span>
                <?php if ($page < $pages): ?><a class="btn btn-secondary btn-sm" href="<?= e($link(['page' => $page + 1])) ?>">পরের →</a><?php endif; ?>
            </div>
        <?php endif; ?>
    </section>
    <?php $this->include('admin.retailer-drawer'); ?>
</div>
<?php $this->endSection(); ?>
