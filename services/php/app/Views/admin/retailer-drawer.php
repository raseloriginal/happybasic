<div class="drawer-overlay" id="rpDrawer" aria-hidden="true">
    <div class="drawer-panel" role="dialog" aria-modal="true" aria-labelledby="rpDrawerTitle">
        <div class="drawer-head">
            <h2 id="rpDrawerTitle" class="card-title">দোকান এডিট</h2>
            <button type="button" class="icon-btn" data-drawer-close aria-label="Close">✕</button>
        </div>
        <form id="rpForm" class="drawer-body" data-base="<?= e(url('/admin/retailers')) ?>" novalidate>
            <input type="hidden" name="id">
            <div class="form-grid">
                <?php foreach (['name' => 'দোকানের নাম', 'owner_name' => 'মালিকের নাম', 'number' => 'ফোন', 'address' => 'ঠিকানা', 'lat' => 'Latitude', 'lng' => 'Longitude'] as $field => $label): ?>
                    <div class="form-group">
                        <label for="rp_<?= $field ?>"><?= e($label) ?></label>
                        <input id="rp_<?= $field ?>" name="<?= $field ?>" type="text">
                    </div>
                <?php endforeach; ?>
            </div>
            <p class="muted small">ফোন বদলালে দোকানের অ্যাপ লগইনও নতুন নম্বরে যাবে।</p>
            <button type="submit" class="btn btn-primary">সেভ করুন</button>
        </form>
    </div>
</div>
