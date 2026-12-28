(() => {
    'use strict';
    const H = window.HappyPartner;

    // Day closing: pick how a cash gap is settled, then close / reopen the day
    H.registerPage(() => {
        const app = document.querySelector('.dcx');
        if (!app) return;
        const date = app.dataset.date;
        const groups = (app.dataset.fixes || '').split(',').filter(Boolean); // short and / or over
        const fix = {};
        const btn = app.querySelector('[data-dc-close]');
        const sub = app.querySelector('[data-close-sub]');
        const box = app.querySelector('[data-close-box]');

        app.addEventListener('click', async (e) => {
            const co = e.target.closest('[data-co-open]');
            if (co) {
                document.getElementById('coModal' + co.dataset.coOpen)?.classList.add('is-open');
                return;
            }
            const f = e.target.closest('[data-fix]');
            if (f) {
                fix[f.dataset.group] = f.dataset.fix;
                app.querySelectorAll(`[data-group="${f.dataset.group}"]`).forEach((b) => b.setAttribute('aria-pressed', String(b === f)));
                if (btn && btn.dataset.ready !== '0' && groups.every((g) => fix[g])) {
                    btn.disabled = false;
                    box?.classList.add('is-ready');
                    if (sub) sub.textContent = `গরমিলের সমাধান: ${[...app.querySelectorAll('[data-fix][aria-pressed="true"] b')].map((b) => b.textContent).join(' + ')} · এখন দিন বন্ধ করা যাবে`;
                }
                return;
            }
            if (e.target.closest('[data-dc-close]')) {
                if (!groups.every((g) => fix[g]) || !window.confirm('আজকের দিন বন্ধ করবেন? হিসাব লক হয়ে যাবে।')) return;
                await H.submitAction(btn, null, 'বন্ধ হচ্ছে…', () => H.api('POST', H.url('/partner/day-closing/close'), { date, fix: fix.short || 'none', fix_over: fix.over || '' }));
                return;
            }
            const re = e.target.closest('[data-dc-reopen]');
            if (re) {
                if (!window.confirm('দিন আবার খুলবেন? DM-এর নামে লেখা গরমিল থাকলে সেটাও মুছে যাবে।')) return;
                await H.submitAction(re, null, 'খোলা হচ্ছে…', () => H.api('POST', H.url('/partner/day-closing/reopen'), { date }));
            }
        });
    });
})();
