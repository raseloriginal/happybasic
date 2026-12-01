(() => {
    'use strict';
    const H = window.HappyPartner;
    const esc = H.escapeHtml;
    const tk = (n) => H.formatMoney(Math.round(Number(n) || 0));
    const day = (d) => H.bnDigits(new Date(`${d}T00:00`).toLocaleDateString('bn-BD', { day: 'numeric', month: 'short' }));
    const METHODS = [['cash', 'নগদ'], ['bkash', 'বিকাশ'], ['nagad', 'নগদ (Nagad)']];

    H.registerPage(() => {
        const app = document.getElementById('duesApp');
        if (!app) return;
        const $ = (id) => document.getElementById(id);
        const dues = JSON.parse(app.dataset.dues || '[]');
        const books = JSON.parse(app.dataset.books || '{}');
        const today = JSON.parse(app.dataset.today || '{}');
        const DAYS = Number(app.dataset.days) || 15;
        let cur = null; // memo being acted on (approve / return / limit)

        // One entry per shop that still owes money (or waits for approval)
        const shops = Object.values(dues.reduce((a, d) => {
            if (d.state === 'done') return a;
            const s = a[d.retailer_id] ||= { id: d.retailer_id, name: d.retailer, phone: d.phone, limit: d.limit, custom: d.custom_limit, bal: 0, oldest: 0, memos: [] };
            s.bal += d.remaining;
            s.memos.push(d);
            if (d.state === 'approved') s.oldest = Math.max(s.oldest, d.age);
            return a;
        }, {})).map((s) => ({ ...s, bal: Math.round(s.bal * 100) / 100 }));
        const tone = (s) => (s.oldest > DAYS || s.bal > s.limit ? 'danger' : s.bal > s.limit * 0.7 ? 'warn' : 'ok');
        shops.sort((a, b) => (b.oldest > DAYS) - (a.oldest > DAYS) || b.bal / b.limit - a.bal / a.limit);
        const st = { sel: shops[0]?.id ?? null, pay: false, amt: '', method: 'cash' };
        const cur$ = () => shops.find((s) => s.id === st.sel) || null;
        // Money the shop can pay now: approved memos whose van is settled, oldest first
        const payable = (s) => s.memos.filter((m) => m.state === 'approved' && m.settled && m.remaining > 0.004);

        function kpis() {
            const tot = shops.reduce((a, s) => a + s.bal, 0);
            const old = shops.filter((s) => s.oldest > DAYS);
            const req = dues.filter((d) => d.state === 'pending').length;
            const k = (l, v, s, t) => `<article class="mm-kpi ${t ? `tone-box-${t}` : ''}"><span>${l}</span><b>${v}</b><small>${s}</small></article>`;
            $('bkKpis').innerHTML = k('মোট বাকি', tk(tot), `${H.bnNum(shops.length)}টি দোকানে`, 'danger')
                + k(`${H.bnNum(DAYS)} দিনের বেশি পুরনো`, `${H.bnNum(old.length)}টি দোকান`, old.length ? `${tk(old.reduce((a, s) => a + s.bal, 0))} আটকে আছে` : 'সব ঠিক আছে', old.length ? 'warn' : 'ok')
                + k('আজ জমা', tk(today.amount), `${H.bnNum(today.shops || 0)}টি দোকান`)
                + k('অনুমোদনের অপেক্ষায়', `${H.bnNum(req)}টি`, req ? 'উপরে দেখুন' : 'কিছু নেই');
        }

        function list() {
            $('bkShops').innerHTML = shops.map((s) => {
                const t = tone(s);
                return `<button type="button" class="bk-shop ${s.id === st.sel ? 'is-on' : ''}" data-shop="${s.id}">
                    <span class="bk-av tone-box-${t}">${esc([...s.name][0] || '?')}</span>
                    <span class="bk-shop-t"><b>${esc(s.name)}</b><small class="${s.oldest > DAYS ? 'tone-danger' : ''}">${s.oldest ? `সবচেয়ে পুরনো ${H.bnNum(s.oldest)} দিন` : 'অনুমোদনের অপেক্ষায়'}</small></span>
                    <span class="bk-shop-r"><b>${tk(s.bal)}</b><span class="bk-mini"><i class="tone-bg-${t}" style="width:${Math.min(100, Math.round(s.bal / s.limit * 100))}%"></i></span></span>
                </button>`;
            }).join('') || '<p class="bk-empty">🎉 কোনো দোকানে বাকি নেই</p>';
        }

        function book() {
            const s = cur$();
            if (!s) { $('bkBook').innerHTML = '<div class="mm-none"><span>✓</span><b>কোনো বাকি নেই</b></div>'; return; }
            const t = tone(s);
            const pct = Math.round(s.bal / s.limit * 100);
            const rows = books[s.id] || [];
            $('bkBook').innerHTML = `
                <div class="bk-bh"><span><h2>${esc(s.name)}</h2><small>${s.phone ? `${esc(H.bnDigits(s.phone))} · ` : ''}${H.bnNum(rows.length)}টি লেনদেন</small></span>
                    <span class="bk-bal"><small>এখন মোট বাকি</small><b>${tk(s.bal)}</b></span></div>
                <div class="bk-lim">
                    <div class="bk-lim-t"><span>বাকির সীমা ${tk(s.limit)}${s.custom ? ' (এই দোকানের)' : ''} <button type="button" class="bk-link" data-limit>বদলান</button></span><span>${H.bnNum(pct)}% ব্যবহার</span></div>
                    <span class="bk-bar"><i class="tone-bg-${t}" style="width:${Math.min(100, pct)}%"></i></span>
                    <b class="tone-${t}">${s.oldest > DAYS ? `⚠ ${H.bnNum(s.oldest)} দিনের পুরনো বাকি আছে · নতুন বাকিতে অনুমোদন লাগবে` : s.bal > s.limit ? '⚠ সীমা পার হয়েছে' : '✓ সীমার মধ্যে আছে'}</b>
                </div>
                <div class="bk-table">
                    <div class="bk-tr bk-th"><span>তারিখ</span><span>বিবরণ</span><span>বিল</span><span>জমা</span><span>মোট বাকি</span></div>
                    ${rows.map((r) => `<div class="bk-tr"><span>${day(r.date)}</span><span>${esc(H.bnDigits(r.text))}</span><span>${r.bill ? tk(r.bill) : '—'}</span><span class="${r.pay ? 'tone-ok' : ''}">${r.pay ? tk(r.pay) : '—'}</span><b>${tk(r.bal)}</b></div>`).join('')}
                </div>
                <details class="bk-memos"><summary>মেমো অনুযায়ী দেখুন (${H.bnNum(s.memos.length)})</summary>
                    ${s.memos.map((m) => `<div class="bk-memo" data-due="${m.id}"><span><b>${esc(H.bnDigits(m.code))}</b><small>${day(m.date)} · বাকি ${tk(m.remaining)}${m.settled ? '' : ' · ভ্যানের হিসাব বাকি'}${m.state === 'pending' ? ' · অনুমোদন বাকি' : ''}</small></span>
                        ${m.has_entry ? '<button type="button" class="bk-link" data-due-undo>আনডু</button>' : ''}
                        ${m.settled ? '<button type="button" class="bk-link tone-danger" data-due-return>মাল ফেরত</button>' : ''}</div>`).join('')}
                </details>
                <div class="bk-act">
                    <button type="button" class="bk-pay-btn" data-bk-pay ${payable(s).length ? '' : 'disabled'}>জমা নিন</button>
                    <button type="button" class="bk-sec" data-print-page>প্রিন্ট</button>
                </div>`;
        }

        // ------------------------------------------------------------- pay popup
        function pay() {
            const s = cur$();
            if (!st.pay || !s) { $('bkPay').innerHTML = ''; return; }
            const open = payable(s);
            const can = open.reduce((a, m) => a + m.remaining, 0);
            const amt = Math.max(0, Number(st.amt) || 0);
            let rem = amt;
            const alloc = open.map((m) => { const t = Math.min(rem, m.remaining); rem -= t; return `<div class="bk-al"><span>${day(m.date)} · মেমো ${esc(H.bnDigits(m.code))} (বাকি ${tk(m.remaining)})</span><b class="${t ? 'tone-ok' : 'muted'}">${t ? `−${tk(t)}` : '—'}</b></div>`; }).join('');
            const over = amt - can > 0.004;
            const ok = amt > 0 && !over;
            $('bkPay').innerHTML = `
            <div class="stl-drawer bk-modal">
                <button type="button" class="stl-scrim" data-pay-close aria-label="বন্ধ করুন"></button>
                <form class="bk-dialog" role="dialog" aria-label="জমা নিন" novalidate>
                    <div class="pd-dhead"><b>জমা নিন · ${esc(s.name)}</b><button type="button" class="icon-btn" data-pay-close aria-label="বন্ধ করুন">×</button></div>
                    <div class="pd-dbody">
                        <div class="bk-now">এখন মোট বাকি <b>${tk(s.bal)}</b>${can < s.bal - 0.004 ? `<small>এখন নেওয়া যায় ${tk(can)} · বাকিটা অনুমোদন বা ভ্যানের হিসাবের অপেক্ষায়</small>` : ''}</div>
                        <label class="pd-lb">কত টাকা জমা দিচ্ছেন<input class="stl-amt" type="number" inputmode="decimal" min="1" placeholder="৳" value="${esc(st.amt)}" data-amt></label>
                        <div class="pd-chips">${[['পুরো বাকি', can], ['অর্ধেক', Math.round(can / 2)], ['৳৫০০', 500]].filter(([, v]) => v > 0 && v <= can + 0.004)
                            .map(([l, v]) => `<button type="button" class="pd-chip ${Number(st.amt) === v ? 'is-on' : ''}" data-quick="${v}">${l}</button>`).join('')}</div>
                        <div class="pd-lb">কীভাবে<div class="pd-chips">${METHODS.map(([k, l]) => `<button type="button" class="pd-chip ${st.method === k ? 'is-on' : ''}" data-method="${k}">${l}</button>`).join('')}</div></div>
                        <div class="pd-lb">কোন বাকি থেকে কাটবে (পুরনো আগে)<div class="bk-alloc" data-alloc>${alloc}</div></div>
                        <div class="bk-after ${over ? 'tone-box-danger' : 'tone-box-ok'}" data-after>${over ? `এখন সর্বোচ্চ ${tk(can)} নেওয়া যায়` : `জমার পর বাকি থাকবে ${tk(Math.max(0, s.bal - amt))}`}</div>
                        <div class="modal-error" data-form-error hidden></div>
                    </div>
                    <div class="pd-dfoot"><button type="submit" class="pd-save" data-save ${ok ? '' : 'disabled'}>${amt ? `জমা সেভ করুন · ${tk(amt)}` : 'টাকার পরিমাণ লিখুন'}</button></div>
                </form>
            </div>`;
        }

        function render() { kpis(); list(); book(); pay(); }

        const post = (path, body) => H.api('POST', H.url(`/partner/dues/${path}`), body);
        const memo = (el) => dues.find((d) => String(d.id) === el.closest('[data-due]')?.dataset.due);
        function openModal(modal, form, sub) {
            H.formError(form, '');
            $(modal).querySelector('[data-due-name]').textContent = sub;
            H.openModal(modal);
        }
        const returnInputs = () => [...$('dueReturnItems').querySelectorAll('input')];
        function updateReturnValue() {
            const v = returnInputs().reduce((s, i) => s + (Number(i.value) || 0) * Number(i.dataset.rate), 0);
            $('dueReturnValue').textContent = H.formatBdt(Math.round(v * 100) / 100);
        }
        $('dueReturnItems').addEventListener('input', updateReturnValue);

        document.addEventListener('click', (e) => {
            if (!document.body.contains(app)) return;
            if (e.target.closest('[data-bk-pay]') && !e.target.closest('[data-bk-pay]').disabled) {
                if (!cur$()) { H.showToast('কোনো দোকানে বাকি নেই।'); return; }
                st.pay = true; st.amt = ''; pay();
                app.querySelector('[data-amt]')?.focus();
            }
        });

        app.addEventListener('click', (e) => {
            const sh = e.target.closest('[data-shop]');
            if (sh) { st.sel = Number(sh.dataset.shop); list(); book(); return; }
            if (e.target.closest('[data-pay-close]')) { st.pay = false; pay(); return; }
            const q = e.target.closest('[data-quick]');
            if (q) { st.amt = q.dataset.quick; pay(); return; }
            const m = e.target.closest('[data-method]');
            if (m) { st.method = m.dataset.method; pay(); return; }
            if (e.target.closest('[data-limit]')) {
                const s = cur$();
                cur = { retailer_id: s.id };
                $('dueLimitForm').elements.limit.value = s.custom ? s.limit : '';
                openModal('dueLimitModal', $('dueLimitForm'), s.name);
                return;
            }
            const btn = e.target.closest('button');
            if (!btn || !btn.closest('[data-due]')) return;
            cur = memo(btn);
            if (btn.hasAttribute('data-due-approve')) {
                H.submitAction(btn, null, '…', () => post(`${cur.id}/approve`));
            } else if (btn.hasAttribute('data-due-undo')) {
                if (window.confirm(`${cur.retailer}: শেষ কাজটি আনডু করবেন?`)) H.submitAction(btn, null, '…', () => post(`${cur.id}/undo`));
            } else if (btn.hasAttribute('data-due-return')) {
                const all = cur.items.reduce((s, i) => s + i.pcs * i.rate, 0) <= cur.remaining + 0.004;
                $('dueReturnItems').innerHTML = cur.items.map((i) => `
                    <label class="due-return-item"><span>${esc(i.name)} <small class="muted">সর্বোচ্চ ${H.bnDigits(i.pcs)} পিস · ${H.formatBdt(i.rate)}/পিস</small></span>
                    <input type="number" min="0" max="${i.pcs}" step="1" value="${all ? i.pcs : 0}" data-pid="${i.product_id}" data-rate="${i.rate}"></label>`).join('');
                updateReturnValue();
                openModal('dueReturnModal', $('dueReturnForm'), `${cur.retailer} · মেমো ${H.bnDigits(cur.code)} · বাকি ${H.formatBdt(cur.remaining)}`);
            }
        });

        app.addEventListener('input', (e) => {
            if (!e.target.matches('[data-amt]')) return;
            st.amt = e.target.value;
            const s = cur$();
            const open = payable(s);
            const can = open.reduce((a, x) => a + x.remaining, 0);
            const amt = Math.max(0, Number(st.amt) || 0);
            let rem = amt;
            app.querySelector('[data-alloc]').innerHTML = open.map((x) => { const t = Math.min(rem, x.remaining); rem -= t; return `<div class="bk-al"><span>${day(x.date)} · মেমো ${esc(H.bnDigits(x.code))} (বাকি ${tk(x.remaining)})</span><b class="${t ? 'tone-ok' : 'muted'}">${t ? `−${tk(t)}` : '—'}</b></div>`; }).join('');
            const over = amt - can > 0.004;
            const after = app.querySelector('[data-after]');
            after.className = `bk-after ${over ? 'tone-box-danger' : 'tone-box-ok'}`;
            after.textContent = over ? `এখন সর্বোচ্চ ${tk(can)} নেওয়া যায়` : `জমার পর বাকি থাকবে ${tk(Math.max(0, s.bal - amt))}`;
            const b = app.querySelector('[data-save]');
            b.disabled = !(amt > 0 && !over);
            b.textContent = amt ? `জমা সেভ করুন · ${tk(amt)}` : 'টাকার পরিমাণ লিখুন';
        });

        app.addEventListener('submit', (e) => {
            const f = e.target.closest('.bk-dialog');
            if (!f) return;
            e.preventDefault();
            H.submitAction(f.querySelector('[data-save]'), f, 'সেভ হচ্ছে…', () => post(`shops/${st.sel}/collect`, { amount: st.amt, method: st.method }));
        });

        const onSubmit = (id, task) => $(id).addEventListener('submit', (e) => {
            e.preventDefault();
            H.submitAction(e.target.querySelector('[type="submit"]'), e.target, 'সংরক্ষণ হচ্ছে…', () => task(e.target.elements));
        });
        onSubmit('dueSettingsForm', (f) => post('settings', { limit: f.limit.value, days: f.days.value }));
        onSubmit('dueLimitForm', (f) => post(`limits/${cur.retailer_id}`, { limit: f.limit.value }));
        onSubmit('dueReturnForm', () => post(`${cur.id}/return`, { items: Object.fromEntries(returnInputs().map((i) => [i.dataset.pid, i.value])) }));

        render();
    });
})();
