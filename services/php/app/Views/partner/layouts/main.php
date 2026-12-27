<?php
use App\Models\PartnerNav;
use App\Support\Bn;

$nav = PartnerNav::state((int) ($currentPartner['id'] ?? 0));
$navMemo = ['key' => 'orders', 'label' => 'মেমো', 'path' => '/partner/orders', 'icon' => '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6M16 13H8M16 17H8M10 9H8"/>'];
$navReady = ['key' => 'ready-sell', 'label' => 'রেডি সেল', 'path' => '/partner/ready-sell', 'icon' => '<path d="M6 2 3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4z"/><path d="M3 6h18M16 10a4 4 0 0 1-8 0"/>'];
$navGroups = [
    'মাল' => [
        ['key' => 'stock', 'label' => 'স্টক', 'path' => '/partner/stock', 'icon' => '<path d="M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z"/><path d="m3.3 7 8.7 5 8.7-5M12 22V12"/>'],
        ['key' => 'products', 'label' => 'পণ্য', 'path' => '/partner/products', 'icon' => '<path d="M6 2 3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4Z"/><path d="M3 6h18"/><path d="M16 10a4 4 0 0 1-8 0"/>'],
        ['key' => 'lots', 'label' => 'লট (মাল আসা)', 'path' => '/partner/lots', 'icon' => '<rect x="1" y="3" width="15" height="13" rx="1.5"/><path d="M16 8h4l3 3v5h-7V8z"/><circle cx="5.5" cy="18.5" r="2.5"/><circle cx="18.5" cy="18.5" r="2.5"/>'],
        ['key' => 'damage', 'label' => 'ড্যামেজ', 'path' => '/partner/damage', 'badge' => $nav['damage'], 'icon' => '<path d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/><path d="M12 9v4M12 17h.01"/>'],
    ],
    'টাকা' => [
        ['key' => 'bank', 'label' => 'ব্যাংক জমা', 'path' => '/partner/bank', 'icon' => '<path d="M19 7V5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-3"/><path d="M15 12h6v4h-6a2 2 0 0 1 0-4z"/>'],
        ['key' => 'dues', 'label' => 'বাকি', 'path' => '/partner/dues', 'badge' => $nav['dues'], 'icon' => '<circle cx="12" cy="7" r="4"/><path d="M5.5 21a6.5 6.5 0 0 1 13 0"/>'],
    ],
    'মানুষ ও সেটিংস' => [
        ['key' => 'live', 'label' => 'লাইভ লোকেশন', 'path' => '/partner/live', 'icon' => '<path d="M20 10c0 6-8 12-8 12s-8-6-8-12a8 8 0 0 1 16 0Z"/><circle cx="12" cy="10" r="3"/>'],
        ['key' => 'delivery-men', 'label' => 'ডেলিভারি ম্যান', 'path' => '/partner/delivery-men', 'icon' => '<rect x="1" y="3" width="15" height="13" rx="1.5"/><path d="M16 8h4l3 3v5h-7V8z"/><circle cx="5.5" cy="18.5" r="2.5"/><circle cx="18.5" cy="18.5" r="2.5"/>'],
        ['key' => 'settings', 'label' => 'সেটিংস', 'path' => '/partner/settings', 'icon' => '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>'],
    ],
];
$vanLeft = $nav['trips'] - $nav['dispatched'];
$navSteps = [
    ['key' => 'trips', 'when' => 'সকাল', 'label' => 'আউট ফর ডেলিভারি', 'path' => '/partner/trips', 'bad' => false,
     'sub' => $nav['trips'] === 0 ? 'মাল তুলে ভ্যান রওনা' : ($vanLeft > 0 ? Bn::digits($vanLeft) . 'টি ভ্যান রওনা বাকি' : Bn::digits($nav['dispatched']) . 'টি ভ্যান রওনা হয়েছে')],
    ['key' => 'settlements', 'when' => 'সন্ধ্যা', 'label' => 'ভ্যানের হিসাব', 'path' => '/partner/settlements', 'bad' => $nav['unsettled'] > 0,
     'sub' => $nav['unsettled'] > 0 ? Bn::digits($nav['unsettled']) . 'টি ভ্যান ফেরা বাকি' : 'ভ্যান ফিরলে হিসাব মেলান'],
    ['key' => 'day-closing', 'when' => 'রাত', 'label' => 'ডে-ক্লোজিং', 'path' => '/partner/day-closing', 'bad' => false, 'sub' => 'সব মিলিয়ে দিন বন্ধ'],
];
$navIcon = static fn(string $paths): string => '<svg class="nav-ico" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' . $paths . '</svg>';
$navOn = static fn(string $key): string => ($activeNav ?? '') === $key ? ' is-active' : '';
?>
<!DOCTYPE html>
<html lang="bn">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <?= csrf_meta() ?>
    <title><?= e($title ?? 'ড্যাশবোর্ড') ?> — <?= e(config('app.name', 'HappyBasic')) ?> পার্টনার</title>
    <link rel="icon" type="image/jpeg" href="<?= e(asset('images/logo.jpg')) ?>">
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Noto+Sans+Bengali:wght@400;500;600;700;800&family=Inter:wght@500;600;700&display=swap">
    <link rel="stylesheet" href="<?= e(asset('partner/css/partner.css')) ?>">
    <noscript><style>#appBootLoader{display:none!important;}</style></noscript>
</head>
<body>
<div class="app-loader" id="appBootLoader" role="status" aria-live="polite" aria-label="পার্টনার প্যানেল লোড হচ্ছে">
    <div class="app-loader-box">
        <span class="brand-mark brand-mark-lg" aria-hidden="true"><img src="<?= e(asset('images/logo.jpg')) ?>" alt="<?= e(config('app.name', 'HappyBasic')) ?>"></span>
        <div class="app-loader-bar"><span></span></div>
        <span class="muted small">পার্টনার প্যানেল লোড হচ্ছে…</span>
    </div>
</div>
<div class="spa-progress" id="spaProgress" aria-hidden="true"></div>

<div class="app-shell">
    <div class="sidebar-backdrop" data-sidebar-close></div>

    <aside class="sidebar" id="sidebar">
        <div class="sidebar-brand">
            <a href="<?= e(url('/partner/orders')) ?>" class="brand-link">
                <span class="brand-mark" aria-hidden="true"><img src="<?= e(asset('images/logo.jpg')) ?>" alt="<?= e(config('app.name', 'HappyBasic')) ?>"></span>
                <span class="brand-text">
                    <strong><?= e($currentPartner['name'] ?? config('app.name', 'HappyBasic')) ?></strong>
                    <small class="brand-chip">PARTNER</small>
                </span>
            </a>
            <button type="button" class="icon-btn mobile-only" data-sidebar-close aria-label="মেনু বন্ধ করুন">
                <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M18 6 6 18M6 6l12 12"/></svg>
            </button>
        </div>

        <nav class="sidebar-nav" aria-label="প্রধান মেনু">
            <span class="nav-label">দিনের কাজ · ধাপে ধাপে</span>
            <?php foreach ($navSteps as $i => $st): $n = $i + 1; ?>
                <a href="<?= e(url($st['path'])) ?>" class="nav-item nav-step<?= $navOn($st['key']) ?>" data-nav-key="<?= e($st['key']) ?>" title="<?= e($st['sub']) ?>">
                    <i class="nav-step-dot"><?= Bn::digits($n) ?></i>
                    <span class="nav-text"><?= e($st['label']) ?></span>
                </a>
            <?php endforeach; ?>

            <span class="nav-label">বিক্রি</span>
            <a href="<?= e(url('/partner/analytics')) ?>" class="nav-item<?= $navOn('analytics') ?>" data-nav-key="analytics">
                <?= $navIcon('<path d="M3 3v18h18"/><path d="M8 17v-5M13 17V8M18 17v-9"/>') ?>
                <span class="nav-text">বিশ্লেষণ</span>
            </a>
            <a href="<?= e(url($navMemo['path'])) ?>" class="nav-item<?= $navOn('orders') ?>" data-nav-key="orders">
                <?= $navIcon($navMemo['icon']) ?>
                <span class="nav-text"><?= e($navMemo['label']) ?></span>
            </a>
            <a href="<?= e(url($navReady['path'])) ?>" class="nav-item<?= $navOn('ready-sell') ?>" data-nav-key="ready-sell">
                <?= $navIcon($navReady['icon']) ?>
                <span class="nav-text"><?= e($navReady['label']) ?></span>
            </a>


            <?php foreach ($navGroups as $group => $items): ?>
                <span class="nav-label"><?= e($group) ?></span>
                <?php foreach ($items as $item): ?>
                    <a href="<?= e(url($item['path'])) ?>" class="nav-item<?= $navOn($item['key']) ?>" data-nav-key="<?= e($item['key']) ?>">
                        <?= $navIcon($item['icon']) ?>
                        <span class="nav-text"><?= e($item['label']) ?></span>
                        <?php if (!empty($item['badge'])): ?><span class="nav-badge"><?= Bn::digits((int) $item['badge']) ?></span><?php endif; ?>
                    </a>
                <?php endforeach; ?>
            <?php endforeach; ?>
        </nav>

        <div class="sidebar-footer">
            <?php $pName = (string) ($currentPartner['name'] ?? 'পার্টনার'); ?>
            <div class="profile-row">
                <span class="avatar"><?= e(mb_strtoupper(mb_substr($pName, 0, 2))) ?></span>
                <div class="profile-meta">
                    <strong><?= e($pName) ?></strong>
                    <small><?= e($currentPartner['area'] ?? '') ?></small>
                </div>
                <form method="POST" action="<?= e(url('/partner/logout')) ?>" class="logout-form">
                    <?= csrf_field() ?>
                    <button type="submit" class="icon-btn" title="লগ আউট" aria-label="লগ আউট">
                        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9"/></svg>
                    </button>
                </form>
            </div>
        </div>
    </aside>

    <div class="app-main">
        <header class="topbar">
            <div class="topbar-left">
                <button type="button" class="icon-btn mobile-only" data-sidebar-open aria-label="মেনু খুলুন">
                    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M3 12h18M3 6h18M3 18h18"/></svg>
                </button>
                <h1 class="page-title" id="partnerPageTitle"><?= e($title ?? 'ড্যাশবোর্ড') ?></h1>
            </div>
            <div class="topbar-right">
                <a href="<?= e(url('/partner/dues')) ?>#requests" class="due-bell<?= $nav['requests'] ? ' is-on' : '' ?>" id="dueBell" data-count="<?= (int) $nav['requests'] ?>" data-url="<?= e(url('/partner/due-requests')) ?>" title="ডেলিভারি থেকে বাকির অনুরোধ" aria-label="বাকির অনুরোধ">
                    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.94 1.94 0 0 0 3.4 0"/></svg>
                    <b data-bell-n<?= $nav['requests'] ? '' : ' hidden' ?>><?= Bn::digits((string) $nav['requests']) ?></b>
                </a>
                <div id="partnerTopbarActions" class="topbar-actions"><?= $this->yield('topbar_actions') ?></div>
            </div>
        </header>

        <main class="content" id="partnerContent">
            <?php $this->include('partials.flash'); ?>
            <?= $this->yield('content') ?>
        </main>
    </div>
</div>

<div class="toast-stack" id="toastStack" aria-live="polite"></div>

<script src="<?= e(asset('partner/js/partner.js')) ?>"></script>
<?php foreach (['trips', 'settlements', 'products', 'lots', 'delivery-men', 'orders-ledger', 'attendance', 'dsr-monitor', 'dues', 'live', 'stock', 'bank', 'day-closing', 'settings', 'ready-sell', 'due-requests', 'analytics'] as $pageJs): ?>
<script src="<?= e(asset("partner/js/pages/{$pageJs}.js")) ?>"></script>
<?php endforeach; ?>
</body>
</html>
