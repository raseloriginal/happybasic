<?php /* Searchable, sortable table. $head: list of labels; $rows: list of cells [sort value, safe HTML]. */ ?>
<section class="sb-card an-block" data-an-table>
    <div class="sb-card-head"><h2><?= e($heading) ?></h2><input type="search" class="an-search" placeholder="খুঁজুন…" data-an-search></div>
    <div class="table-wrap">
        <table class="sb-table">
            <thead><tr><?php foreach ($head as $i => $label): ?><th class="an-th<?= $i ? ' r' : '' ?>"><?= e($label) ?></th><?php endforeach; ?></tr></thead>
            <tbody>
                <?php foreach ($rows as $cells): ?>
                    <tr><?php foreach ($cells as $i => [$value, $html]): ?><td<?= $i ? ' class="r"' : '' ?> data-v="<?= e($value) ?>"><?= $html ?></td><?php endforeach; ?></tr>
                <?php endforeach; ?>
            </tbody>
        </table>
    </div>
    <?php if ($rows === []): ?><p class="muted small">কোনো তথ্য নেই।</p><?php endif; ?>
</section>
