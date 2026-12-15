<?php $this->extend('admin.layouts.main'); ?>

<?php $this->section('content'); ?>
<section class="panel instant-talk" id="instantTalkApp"
    data-signal-url="<?= e(url('/admin/instant-talk/signal')) ?>"
    data-rt-url="<?= e(url('/rt/admin')) ?>"
    data-ice="<?= e(json_encode($ice, JSON_UNESCAPED_SLASHES)) ?>"
>
    <div class="toolbar">
        <div class="toolbar-filters">
            <div class="search-box">
                <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/></svg>
                <input type="search" id="talkSearch" placeholder="Search name, number, role, partner..." autocomplete="off">
            </div>
            <button type="button" class="btn btn-sm" id="talkPing">Refresh who's online</button>
        </div>
        <p class="talk-hint">Click the mic on a person to open their phone's microphone and listen live. They see a
            banner and hear a tone — this is not covert. Works on Android with the app running.</p>
    </div>

    <div class="talk-list" id="talkList">
        <?php if (empty($people)): ?>
            <p class="empty">No active partners, SRs or DSRs yet.</p>
        <?php else: foreach ($people as $p): ?>
            <div class="talk-row" data-id="<?= (int) $p['id'] ?>"
                 data-search="<?= e(mb_strtolower($p['name'] . ' ' . $p['phone'] . ' ' . $p['badge'] . ' ' . $p['sub'])) ?>">
                <span class="talk-dot" title="Unknown — click the mic to connect"></span>
                <span class="talk-avatar tone-<?= e($p['tone']) ?>"><?= e(mb_strtoupper(mb_substr($p['name'] ?: '•', 0, 1))) ?></span>
                <div class="talk-meta">
                    <strong><?= e($p['name'] ?: 'Unnamed') ?> <span class="talk-badge tone-<?= e($p['tone']) ?>"><?= e($p['badge']) ?></span></strong>
                    <small><?= e($p['sub'] ?: $p['phone']) ?></small>
                </div>
                <button type="button" class="talk-mic" data-mic aria-label="Listen to <?= e($p['name']) ?>">
                    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9">
                        <path d="M12 2a3 3 0 0 0-3 3v6a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3z"/><path d="M19 10v1a7 7 0 0 1-14 0v-1"/><line x1="12" y1="18" x2="12" y2="22"/>
                    </svg>
                </button>
            </div>
        <?php endforeach; endif; ?>
    </div>

    <!-- Active-call dock -->
    <div class="talk-dock" id="talkDock" hidden>
        <div class="talk-dock-level"><span id="talkBars"></span></div>
        <div class="talk-dock-meta">
            <strong id="talkWho">—</strong>
            <small id="talkState">Connecting…</small>
        </div>
        <button type="button" class="btn btn-sm" id="talkMuteSpk">Mute</button>
        <button type="button" class="btn btn-sm btn-danger" id="talkStop">Stop</button>
    </div>
    <audio id="talkAudio" autoplay></audio>
</section>
<?php $this->endSection(); ?>
