(() => {
    'use strict';
    const H = window.HappyPartner;

    // Day closing: pick how a cash gap is settled, then close / reopen the day
    H.registerPage(() => {
        const app = document.querySelector('.dcx');
        if (!app) return;
        const date = app.dataset.date;
        const gap = Number(app.dataset.gap) || 0;
        let fix = Math.abs(gap) < 0.01 ? 'none' : null;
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
                fix = f.dataset.fix;
                app.querySelectorAll('[data-fix]').forEach((b) => b.setAttribute('aria-pressed', String(b === f)));
                if (btn && btn.dataset.ready !== '0') {
                    btn.disabled = false;
                    box?.classList.add('is-ready');
                    if (sub) sub.textContent = `গরমিলের সমাধান: ${f.querySelector('b').textContent} · এখন দিন বন্ধ করা যাবে`;
                }
                return;
            }
            if (e.target.closest('[data-dc-close]')) {
                if (!fix || !window.confirm('আজকের দিন বন্ধ করবেন? হিসাব লক হয়ে যাবে।')) return;
                await H.submitAction(btn, null, 'বন্ধ হচ্ছে…', () => H.api('POST', H.url('/partner/day-closing/close'), { date, fix }));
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
