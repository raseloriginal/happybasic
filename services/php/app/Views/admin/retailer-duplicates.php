<?php $this->extend('admin.layouts.main'); ?>

<?php $this->section('content'); ?>
<div class="rp">
    <div class="rp-actions">
        <a class="text-link" href="<?= e(url('/admin/retailers')) ?>">← সব দোকান</a>
        <span class="muted small"><?= number_format(count($groups)) ?> টি গ্রুপ · <?= number_format(array_sum(array_map('count', $groups))) ?> টি দোকান</span>
    </div>
    <p class="muted small">৫০ মিটারের মধ্যে কাছাকাছি নামের দোকান। প্রতি গ্রুপে যার অর্ডার বেশি সে উপরে। ডিলিটের আগে নাম ও ফোন মিলিয়ে নিন।</p>

    <?php if ($groups): ?>
        <section class="panel">
            <div class="table-wrap">
                <table class="data-table rp-table">
                    <colgroup><col style="width:44px"><col><col style="width:90px"><col style="width:80px"><col style="width:100px"><col style="width:220px"></colgroup>
                    <thead><tr><th></th><th>দোকান</th><th class="text-right">দূরত্ব</th><th class="text-right">অর্ডার</th><th class="text-right">বাকি</th><th class="text-right">অ্যাকশন</th></tr></thead>
                    <?php foreach ($groups as $n => $group): ?>
                        <tbody>
                            <tr class="rp-group"><th colspan="6">গ্রুপ <?= $n + 1 ?> · <?= count($group) ?> টি দোকান
                                <button type="button" class="btn btn-secondary btn-xs" data-rp-map="<?= e(json_encode(array_map(static fn(array $s): array => ['name' => $s['name'] . ' #' . $s['id'], 'lat' => (float) $s['lat'], 'lng' => (float) $s['lng']], $group), JSON_UNESCAPED_UNICODE)) ?>">সবগুলো ম্যাপে</button></th></tr>
                            <?php foreach ($group as $s): ?>
                                <tr>
                                    <td><input type="checkbox" class="rp-pick" aria-label="ম্যাপের জন্য বাছাই" data-rp-pick="<?= e(json_encode(['name' => $s['name'], 'lat' => (float) $s['lat'], 'lng' => (float) $s['lng']], JSON_UNESCAPED_UNICODE)) ?>"></td>
                                    <td>
                                        <a class="cell-primary" href="<?= e(url('/admin/retailers/' . $s['id'])) ?>" title="<?= e($s['name']) ?>"><?= e($s['name']) ?></a>
                                        <span class="cell-sub" title="<?= e($s['address']) ?>">#<?= (int) $s['id'] ?> · <?= e($s['phone'] ?: 'ফোন নেই') ?> · <?= e($s['address']) ?></span>
                                    </td>
                                    <td class="text-right nowrap"><?= (int) $s['metres'] ?> মি</td>
                                    <td class="text-right tabular"><?= (int) $s['orders'] ?></td>
                                    <td class="text-right tabular"><?= $s['due'] > 0 ? '৳' . number_format($s['due']) : '—' ?></td>
                                    <td class="text-right nowrap"><?php $this->include('admin.retailer-actions', ['shop' => $s]); ?></td>
                                </tr>
                            <?php endforeach; ?>
                        </tbody>
                    <?php endforeach; ?>
                </table>
            </div>
        </section>
    <?php endif; ?>
    <?php if (!$groups): ?><div class="empty-state"><p>কোনো ডুপ্লিকেট পাওয়া যায়নি।</p></div><?php endif; ?>
    <?php $this->include('admin.retailer-drawer'); ?>
</div>
<?php $this->endSection(); ?>
