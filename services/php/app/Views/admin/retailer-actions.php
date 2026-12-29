<?php
$data = e(json_encode([
    'id' => (int) $shop['id'], 'name' => $shop['name'], 'owner_name' => $shop['owner_name'], 'number' => $shop['phone'],
    'address' => $shop['address'], 'lat' => $shop['lat'], 'lng' => $shop['lng'],
], JSON_UNESCAPED_UNICODE));
$pin = e(json_encode([['name' => $shop['name'], 'lat' => (float) $shop['lat'], 'lng' => (float) $shop['lng']]], JSON_UNESCAPED_UNICODE));
?>
<button type="button" class="btn btn-secondary btn-sm" data-rp-map="<?= $pin ?>">ম্যাপ</button>
<?php if ($shop['status'] === 'active'): ?>
    <button type="button" class="btn btn-secondary btn-sm" data-rp-edit data-shop="<?= $data ?>">এডিট</button>
    <button type="button" class="btn btn-danger-ghost btn-sm" data-rp-delete data-shop="<?= $data ?>">ডিলিট</button>
<?php else: ?>
    <button type="button" class="btn btn-secondary btn-sm" data-rp-restore data-shop="<?= $data ?>">ফিরিয়ে আনুন</button>
<?php endif; ?>
