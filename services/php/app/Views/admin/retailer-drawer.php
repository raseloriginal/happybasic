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
            <p class="muted small">লোকেশন বদলাতে ম্যাপে ক্লিক করুন, অথবা পিন টেনে সরান।</p>
            <div class="rp-map" id="rpEditMap"></div>
            <p class="muted small">ফোন বদলালে দোকানের অ্যাপ লগইনও নতুন নম্বরে যাবে।</p>
            <button type="submit" class="btn btn-primary">সেভ করুন</button>
        </form>
    </div>
</div>

<div class="rp-pickbar" id="rpPickBar" hidden>
    <span></span>
    <button type="button" class="btn btn-primary btn-sm" data-rp-pick-map>ম্যাপে দেখুন</button>
    <button type="button" class="btn btn-secondary btn-sm" data-rp-pick-clear>বাতিল</button>
</div>

<div class="drawer-overlay" id="rpMapDrawer" aria-hidden="true">
    <div class="drawer-panel" role="dialog" aria-modal="true" aria-labelledby="rpMapTitle">
        <div class="drawer-head">
            <h2 id="rpMapTitle" class="card-title">ম্যাপ</h2>
            <button type="button" class="icon-btn" data-drawer-close aria-label="Close">✕</button>
        </div>
        <div class="drawer-body">
            <div class="rp-map rp-map-pop" id="rpPopMap"
                 data-leaflet-css="<?= e(asset('vendor/leaflet/leaflet.css')) ?>" data-leaflet-js="<?= e(asset('vendor/leaflet/leaflet.js')) ?>" data-tiles-js="<?= e(asset('shared/js/map-tiles.js')) ?>"></div>
            <a class="btn btn-secondary btn-sm" id="rpMapGoogle" target="_blank" rel="noopener">Google Maps-এ খুলুন</a>
        </div>
    </div>
</div>
