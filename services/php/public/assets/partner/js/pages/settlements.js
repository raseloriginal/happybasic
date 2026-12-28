(() => {
    'use strict';
    const H = window.HappyPartner;
    const esc = H.escapeHtml;
    const PALETTE = ['#1F5FD6', '#0F8A5F', '#F57C00', '#7A3FD1', '#C2325E', '#E59A12'];
    const color = (s) => PALETTE[[...String(s || '')].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7) % PALETTE.length];
    const tk = (n) => H.formatMoney(Math.abs(Number(n) || 0));
    const sg = (n) => `${n > 0.004 ? '+' : n < -0.004 ? '−' : ''}${tk(n)}`;
    const time = (s) => (s ? new Date(s.replace(' ', 'T')).toLocaleTimeString('bn-BD', { hour: 'numeric', minute: '2-digit' }) : '');

    function qty(pcs, it) {
        const q = Math.max(1, Number(it.qty_per_unit || 1));
        if (q === 1) return `${H.bnNum(pcs)} পিস`;
        const u = Math.floor(pcs / q);
        const r = pcs % q;
        return [u ? `${H.bnNum(u)} ${esc(H.bnUnit(it.unit_type))}` : '', r || !u ? `${H.bnNum(r)} পিস` : ''].filter(Boolean).join(' + ');
    }

    const numHead = (n, title) => `<h2 class="stl-h"><span class="stl-num">${H.bnNum(n)}</span>${title}</h2>`;

    const WHY = ['দোকান দাম কমাতে বলেছে', 'কোম্পানির অফার', 'SR ভুল দাম লিখেছে', 'বেশি পরিমাণে নিয়েছে'];
    const EXP = [['oil', '⛽', 'তেল'], ['food', '🍛', 'খাবার'], ['toll', '🛣️', 'টোল'], ['chada', '🚧', 'রাস্তার চাঁদা'], ['fix', '🔧', 'মেরামত'], ['load', '📦', 'লেবার'], ['other', '➕', 'অন্য']];
    const EXP_ICON = { Fuel: '⛽', Food: '🍛', 'Toll & Parking': '🛣️', 'Van Repair': '🔧', Helper: '📦', 'Mobile / Communication': '📱', Other: '➕' };

    /** Tab label + tone for a trip. */
    function status(s) {
        const t = s.trip;
        if (t.status_key === 'settled') return ['সেটেল্ড', 'ok'];
        if (t.status_key === 'in_review') {
            const d = (s.cash.counted ?? 0) - s.summary.net_pay;
            return [d < -0.004 ? `কনফার্ম বাকি · ${tk(d)} কম` : d > 0.004 ? `কনফার্ম বাকি · ${tk(d)} বেশি` : 'কনফার্ম বাকি', d < -0.004 ? 'danger' : 'brand'];
        }
        if (t.settlement_status === 'returned') return ['DM-এর কাছে ফেরত', 'warn'];
        return [`রাস্তায় · ${H.bnNum(s.counts.stops_done)}/${H.bnNum(s.counts.stops_total)}`, 'warn'];
    }

    H.registerPage(() => {
        const app = document.getElementById('settleApp');
        if (!app) return;
        const list = JSON.parse(app.dataset.settlements || '[]');
        const forms = {};

        // The DSR hands in the trip → open it here at once (realtime event, 20 s poll as fallback)
        const waiting = list.some((s) => s.trip.status_key === 'dispatched');
        const rt = typeof EventSource === 'function' ? new EventSource(H.url('/rt/partner'), { withCredentials: true }) : null;
        const alive = () => document.body.contains(app);
        rt?.addEventListener('settlement', (e) => {
            if (!alive()) { rt.close(); return; }
            let d = {}; try { d = JSON.parse(e.data || '{}'); } catch { /* */ }
            H.showToast(`🧾 ${d.body || 'DM ভ্যানের হিসাব জমা দিয়েছে'}`);
            H.reloadPage();
        });
        rt?.addEventListener('error', () => { if (rt.readyState === 2) rt.close(); });
        if (waiting) {
            const poll = setInterval(async () => {
                if (!alive()) { clearInterval(poll); rt?.close(); return; }
                if (document.hidden) return;
                try {
                    const html = await (await fetch(window.location.href, { credentials: 'same-origin' })).text();
                    const m = html.match(/data-settlements="([^"]*)"/);
                    const box = document.createElement('textarea');
                    box.innerHTML = m ? m[1] : '[]';
                    const fresh = JSON.parse(box.value || '[]');
                    const now = fresh.filter((s) => s.trip.status_key === 'in_review').map((s) => s.trip.id);
                    const before = list.filter((s) => s.trip.status_key === 'in_review').map((s) => s.trip.id);
                    if (now.some((id) => !before.includes(id))) { clearInterval(poll); H.showToast('🧾 DM ভ্যানের হিসাব জমা দিয়েছে'); H.reloadPage(); }
                } catch { /* offline: try again */ }
            }, 20000);
        }
        let cur = list.find((s) => s.trip.id === Number(app.dataset.selected))
            || list.find((s) => s.trip.status_key === 'in_review') || list[0] || null;

        /** Editable state of a trip under review (kept while switching tabs). */
        function form(s) {
            if (!forms[s.trip.id]) {
                forms[s.trip.id] = {
                    cash: s.cash.counted ?? s.summary.net_pay,
                    ret: Object.fromEntries(s.return_items.map((r) => [r.product_id, r.counted_return_pcs])),
                    dmg: Object.fromEntries(s.damage_review.companies.map((c) => [c.company_id, c.amount])),
                    sr: Object.fromEntries(s.sr_oc_rows.map((r) => [r.sr_id, { o: r.over, c: r.commission, ok: false, why: '' }])),
                    missFix: '',
                    dmgFix: 'dm',
                    rf: 'all',
                    rok: {},
                    exp: { type: 'oil', amt: '', place: '' },
                    expOpen: false,
                };
            }
            return forms[s.trip.id];
        }

        function tabs() {
            document.getElementById('stlTabs').innerHTML = list.map((s) => {
                const [txt, tone] = status(s);
                return `<button type="button" role="tab" class="stl-tab ${cur && cur.trip.id === s.trip.id ? 'is-on' : ''}" data-trip="${s.trip.id}" aria-selected="${cur && cur.trip.id === s.trip.id}">
                    <b>${esc(H.bnDigits(s.trip.code))} · ${esc(s.trip.dsr)}</b><span class="tone-${tone}">${esc(txt)}</span></button>`;
            }).join('') || '';
        }

        function day() {
            const open = list.filter((s) => s.trip.status_key !== 'settled');
            const box = document.getElementById('stlDay');
            box.innerHTML = `<div><b>ডে-ক্লোজ</b><span class="muted">${open.length
                ? `সব ট্রিপ সেটেল হলে খুলবে · ${open.map((s) => esc(H.bnDigits(s.trip.code))).join(', ')} বাকি`
                : list.length ? 'সব ট্রিপ সেটেল্ড · দিন বন্ধ করা যায়' : 'আজ কোনো ট্রিপ নেই'}</span></div>
                ${open.length ? '<span class="btn stl-day-btn is-off">ডে-ক্লোজ করুন</span>' : `<a class="btn stl-day-btn" href="${esc(app.dataset.closeUrl)}">ডে-ক্লোজ করুন ›</a>`}`;
        }

        function body() {
            const el = document.getElementById('stlBody');
            if (!cur) { el.innerHTML = '<div class="stl-note">কোনো ট্রিপ সেটেলমেন্টের অপেক্ষায় নেই।</div>'; return; }
            const s = cur;
            const t = s.trip;
            if (t.status_key === 'settled') {
                const got = s.cash.partner_received ?? s.cash.counted ?? 0;
                const d = s.cash.partner_diff ?? 0;
                el.innerHTML = `<div class="stl-done tone-box-ok"><b>${esc(H.bnDigits(t.code))} সেটেল্ড${t.approved_at ? ` · ${time(t.approved_at)}` : ''}</b>
                    <span>${tk(got)} জমা · ${Math.abs(d) < 0.005 ? 'কোনো গরমিল নেই' : d < 0 ? `${tk(d)} কম · ডে-ক্লোজিংয়ে ঠিক হবে` : `${tk(d)} বেশি জমা`}</span>
                    ${s.charges.missing_cost > 0 || s.charges.missing > 0 ? `<span>হারানো মাল · ${s.charges.missing > 0 ? `${tk(s.charges.missing)} ${esc(t.dsr)}-এর নামে` : `কেনা দামে ${tk(s.charges.missing_cost)} লোকসান`}</span>` : ''}
                    ${s.charges.damage > 0 ? `<span>মেলেনি এমন ড্যামেজ · ${tk(s.charges.damage)} ${esc(t.dsr)}-এর নামে</span>` : ''}</div>`;
                return;
            }
            if (t.status_key !== 'in_review') {
                const total = s.counts.stops_total || 0;
                const done = s.counts.stops_done || 0;
                const pct = total ? Math.round(done / total * 100) : 0;
                el.innerHTML = `<div class="stl-wait">
                    <span class="stl-wait-ic" aria-hidden="true">🚚</span>
                    <b>${esc(H.bnDigits(t.code))} · ${esc(t.dsr)} এখনো হিসাব জমা দেয়নি</b>
                    ${t.settlement_status === 'returned' && t.review_note ? `<span class="tone-warn">DM-কে ফেরত পাঠানো হয়েছে: “${esc(t.review_note)}”</span>` : ''}
                    <span class="stl-wait-bar"><i style="width:${pct}%"></i></span>
                    <span class="muted">${H.bnNum(done)}/${H.bnNum(total)} দোকান শেষ · সব দোকান শেষ করে DM হিসাব জমা দিলে ফেরত মাল, ড্যামেজ, SR ওভার আর ক্যাশ — সব এখানে নিজে খুলে যাবে</span>
                </div>`;
                return;
            }
            el.innerHTML = review(s);
            calc();
        }

        function review(s) {
            const f = form(s);
            const sum = s.summary;
            const counted = s.cash.counted ?? 0;
            const diff = counted - sum.net_pay;
            const retCos = [...new Set(s.return_items.map((r) => r.company))];
            const shown = s.return_items.filter((r) => f.rf === 'all' || r.company === f.rf);
            const allOk = shown.length > 0 && shown.every((r) => f.rok[r.product_id]);
            const cashOpts = Math.abs(diff) < 0.005 ? '' : `
                <div class="stl-q"><span>গুনে দেখেছেন?</span>
                    <div class="stl-seg" role="group" aria-label="ক্যাশ যাচাই">
                        <button type="button" data-cash="${counted}" aria-pressed="${f.cash === counted}">DM-এর মতো ${tk(counted)}</button>
                        <button type="button" data-cash="${sum.net_pay}" aria-pressed="${f.cash === sum.net_pay}">পুরো ${tk(sum.net_pay)} পেয়েছি</button>
                    </div></div>`;
            const dmNotes = s.damage_review.items.filter((d) => d.note).map((d) => `${d.retailer}: ${d.note}`);
            return `
            <div class="stl-grid">
                <section class="stl-card is-cash">
                    <div class="stl-card-head">${numHead(4, 'ক্যাশ')}<span class="muted small">DM ${esc(s.trip.dsr)}${s.trip.submitted_at ? ` · ${time(s.trip.submitted_at)}` : ''}</span></div>
                    <div class="stl-lines">
                        <div><span class="muted">সিস্টেমে ক্যাশ বিক্রি</span><span class="num">${tk(sum.system_cash)}</span></div>
                        ${sum.credit_used > 0 ? `<div><span class="muted small">এর মধ্যে দোকানের আগের জমা কেটেছে</span><span class="num small">− ${tk(sum.credit_used)}</span></div>` : ''}
                        ${sum.shop_advance > 0 ? `<div><span class="muted small">এর মধ্যে দোকানের অগ্রিম</span><span class="num small">+ ${tk(sum.shop_advance)}</span></div>` : ''}
                        <div class="stl-exp-line"><span class="muted">খরচ · ${H.bnNum(s.expenses.length)}টি খরচ</span>
                            <button type="button" class="stl-exp-btn" data-exp-open>＋ খরচ যোগ / দেখুন</button>
                            <span class="num tone-danger">− ${tk(sum.daily_expenses)}</span></div>
                        <div class="is-line"><b>জমা দেওয়ার কথা</b><b class="num big">${tk(sum.net_pay)}</b></div>
                        <div><b>DM জমা দিয়েছে</b><b class="num big">${tk(counted)}</b></div>
                    </div>
                    <div class="stl-diff tone-box-${Math.abs(diff) < 0.005 ? 'ok' : diff < 0 ? 'danger' : 'info'}">
                        <b class="num">${Math.abs(diff) < 0.005 ? '✓ ক্যাশ মিলেছে' : `${tk(diff)} ${diff < 0 ? 'কম' : 'বেশি'}`}</b>
                        ${s.cash.dsr_note ? `<span>DM-এর নোট: “${esc(s.cash.dsr_note)}”</span>` : ''}
                    </div>
                    ${cashOpts}
                    ${s.refunds.length ? `<div class="stl-note-box"><b>বাকি বাতিল · দোকানকে ফেরত দেওয়া টাকা</b>${s.refunds.map((r) => `<span>${esc(r.retailer)} · ${tk(r.amount)} ${r.done ? '✓ DM বলেছে ফেরত দিয়েছে' : '(এখনো বাকি)'}</span>`).join('')}</div>` : ''}
                </section>

                <section class="stl-card">
                    <div class="stl-card-head">${numHead(1, 'ফেরত মাল')}
                        ${shown.length ? `<button type="button" class="stl-allok ${allOk ? 'is-on' : ''}" data-ret-all>${allOk ? '✓ সব ঠিক আছে' : `এগুলো সব ঠিক আছে (${H.bnNum(shown.length)})`}</button>` : ''}</div>
                    ${retCos.length > 1 ? `<div class="stl-chips">${[['all', 'সব কোম্পানি', s.return_items.length], ...retCos.map((c) => [c, c, s.return_items.filter((r) => r.company === c).length])]
                        .map(([k, l, n]) => `<button type="button" class="stl-chip ${f.rf === k ? 'is-on' : ''}" data-rf="${esc(k)}">${esc(l)} · ${H.bnNum(n)}</button>`).join('')}</div>` : ''}
                    ${s.return_items.length ? `<div class="stl-scroll"><table class="stl-table">
                        <thead><tr><th>পণ্য</th><th>ফেরত আসার কথা</th><th>ফেরত এসেছে</th></tr></thead>
                        <tbody>${shown.map((r) => `
                            <tr data-ret="${r.product_id}">
                                <td><div class="stl-prod"><img src="${H.productImg(r)}" alt=""><span><b>${f.rok[r.product_id] ? '<span class="tone-ok">✓</span> ' : ''}${esc(r.name)} <span class="stl-co" style="color:${color(r.company)};background:${color(r.company)}1A">${esc(r.company)}</span></b></span></div></td>
                                <td class="num">${qty(r.expected_return_pcs, r)}</td>
                                <td><span class="stl-qty">${r.qty_per_unit > 1 ? `
                                    <span class="stl-step"><button type="button" data-step="-${r.qty_per_unit}" aria-label="কমান">−</button><b data-u></b><button type="button" data-step="${r.qty_per_unit}" aria-label="বাড়ান">+</button></span>
                                    <span class="stl-plus">+</span>` : ''}
                                    <span class="stl-step is-pc"><button type="button" data-step="-1" aria-label="পিস কমান">−</button><b data-p></b><button type="button" data-step="1" aria-label="পিস বাড়ান">+</button></span>
                                </span></td>
                            </tr>`).join('')}</tbody></table></div>` : '<p class="muted">কোনো মাল ফেরত আসেনি — সব বিক্রি হয়েছে।</p>'}
                    <div class="stl-q stl-choice" id="stlMiss" hidden><span></span>
                        <div class="stl-seg" role="group" aria-label="হারানো মাল কার নামে">
                            <button type="button" data-miss="dm">DM-এর নামে লিখুন</button>
                            <button type="button" data-miss="loss">আমার লোকসান</button>
                        </div></div>

                    ${s.damage_review.companies.length ? `
                    <div class="stl-dmg">
                        <div class="stl-dmg-head">${numHead(2, 'ড্যামেজ')}<b class="num tone-danger" id="stlDmgTotal"></b></div>
                        ${s.damage_review.companies.map((c) => `
                            <div class="stl-dmg-row" data-dmg="${c.company_id}">
                                <span class="stl-bar" style="background:${color(c.company)}"></span>
                                <span class="stl-dmg-name"><b>${esc(c.company)}</b><span class="muted small">${H.bnNum(c.pcs)} পিস · DM লিখেছে ${tk(c.amount)}</span></span>
                                <span class="stl-step is-sm"><button type="button" data-step="-10" aria-label="কমান">−</button><b data-val></b><button type="button" data-step="10" aria-label="বাড়ান">+</button></span>
                            </div>`).join('')}
                        ${sum.damage_credit > 0 ? `<span class="small">এর মধ্যে ${tk(sum.damage_credit)} বিলের চেয়ে বেশি ছিল — ক্যাশ থেকে কাটেনি, দোকানের পরের বিলে কাটবে</span>` : ''}
                        <div class="stl-q stl-choice" id="stlDmgFix" hidden><span></span>
                            <div class="stl-seg" role="group" aria-label="না মেলা ড্যামেজ কার নামে">
                                <button type="button" data-dmgfix="dm">DM-এর নামে লিখুন</button>
                                <button type="button" data-dmgfix="loss">মাফ করুন</button>
                            </div></div>
                        ${dmNotes.length ? `<span class="small">DM-এর নোট: “${esc(dmNotes.join(' · '))}”</span>` : ''}
                    </div>` : ''}

                    ${s.sr_oc_rows.length ? `
                    <div class="stl-sr">
                        ${numHead(3, 'SR ওভার / কমিশন')}
                        <div class="table-wrap"><table class="stl-table is-right">
                            <thead><tr><th>SR</th><th>দোকান</th><th>ওভার</th><th>কমিশন</th><th>নিট</th><th>মাসে এ পর্যন্ত</th><th></th></tr></thead>
                            <tbody>${s.sr_oc_rows.map((r) => `
                                <tr data-sr="${r.sr_id}">
                                    <td><b>${esc(r.sr_name)}</b></td>
                                    <td class="num">${H.bnNum(r.shops)}টি</td>
                                    <td><span class="stl-step is-sm is-ok"><button type="button" data-k="o" data-step="-10" aria-label="ওভার কমান">−</button><b data-o></b><button type="button" data-k="o" data-step="10" aria-label="ওভার বাড়ান">+</button></span></td>
                                    <td><span class="stl-step is-sm is-bad"><button type="button" data-k="c" data-step="-10" aria-label="কমিশন কমান">−</button><b data-c></b><button type="button" data-k="c" data-step="10" aria-label="কমিশন বাড়ান">+</button></span></td>
                                    <td class="num" data-net></td>
                                    <td class="num muted" data-month></td>
                                    <td><button type="button" class="stl-ok" data-ok></button></td>
                                </tr>
                                <tr class="stl-why-row" data-why="${r.sr_id}" hidden><td colspan="7"><div class="stl-why">
                                    <div class="stl-why-top"><span data-why-chg></span><span class="stl-why-tag" data-why-tag></span></div>
                                    <div class="stl-chips">${WHY.map((l) => `<button type="button" class="stl-chip is-sm" data-why-pick="${esc(l)}">${esc(l)}</button>`).join('')}</div>
                                    <input type="text" class="select-input" maxlength="150" placeholder="অথবা নিজে কারণ লিখুন…" data-why-in>
                                </div></td></tr>`).join('')}</tbody></table></div>
                        <div class="stl-srnet"><span>মোট নিট</span><b class="num" id="stlSrNet"></b></div>
                    </div>` : ''}
                </section>
            </div>
            <div class="stl-foot">
                <span class="stl-summary" id="stlSummary"></span>
                <button type="button" class="btn stl-flag" data-flag>গরমিল ফ্ল্যাগ করুন</button>
                <button type="button" class="btn stl-confirm" data-confirm></button>
            </div>
            ${f.expOpen ? drawer(s, f) : ''}`;
        }

        /** Side panel: add / remove trip expenses. */
        function drawer(s, f) {
            const amt = Number(f.exp.amt) || 0;
            return `
            <div class="stl-drawer">
                <button type="button" class="stl-scrim" data-exp-close aria-label="বন্ধ"></button>
                <div class="stl-drawer-panel" role="dialog" aria-label="খরচ যোগ করুন">
                    <div class="stl-drawer-head"><span>🧾</span><span><b>খরচ যোগ করুন</b><small>DM ${esc(s.trip.dsr)} · ${esc(H.bnDigits(s.trip.code))}</small></span>
                        <button type="button" data-exp-close aria-label="বন্ধ">✕</button></div>
                    <div class="stl-drawer-body">
                        <div class="stl-fld"><b>1. কিসের খরচ?</b><div class="stl-cats">${EXP.map(([k, i, n]) => `
                            <button type="button" class="stl-cat ${f.exp.type === k ? 'is-on' : ''}" data-exp-type="${k}" aria-pressed="${f.exp.type === k}"><span>${i}</span><small>${n}</small></button>`).join('')}</div></div>
                        <label class="stl-fld"><b>2. কত টাকা?</b><input type="number" inputmode="numeric" min="1" class="stl-amt" value="${esc(f.exp.amt)}" placeholder="যেমন 150" data-exp-amt></label>
                        <label class="stl-fld"><b>3. কোথায়?</b><input type="text" maxlength="200" class="stl-place" value="${esc(f.exp.place)}" placeholder="যেমন: বাঘা টোল প্লাজা" data-exp-place></label>
                        <button type="button" class="stl-exp-save" data-exp-save ${amt > 0 ? '' : 'disabled'}>${amt > 0 ? `+ যোগ করুন · ${tk(amt)}` : 'টাকার অঙ্ক লিখুন'}</button>
                        <div class="stl-exp-list">
                            <div class="stl-exp-tot"><b>আজকের খরচ</b><b class="num tone-danger">মোট ${tk(s.summary.daily_expenses)}</b></div>
                            ${s.expenses.map((x) => `
                                <div class="stl-exp-row"><span class="stl-exp-ic">${EXP_ICON[x.category] || '➕'}</span>
                                    <span class="stl-exp-main"><b>${esc(x.title)}</b><small class="muted">📍 ${esc(x.note || 'জায়গা লেখা হয়নি')}</small></span>
                                    <b class="num tone-danger">−${tk(x.amount)}</b>
                                    <button type="button" class="pill-x" data-exp-del="${x.id}" aria-label="মুছুন">✕</button></div>`).join('') || '<p class="muted small">এখনো কোনো খরচ নেই।</p>'}
                        </div>
                    </div>
                    <div class="stl-drawer-foot"><button type="button" data-exp-close>শেষ · ক্যাশ হিসাবে যোগ হবে</button></div>
                </div>
            </div>`;
        }

        /** Swap in fresh figures from the server (after an expense change). */
        function refresh(next) {
            const i = list.findIndex((x) => x.trip.id === next.trip.id);
            const f = form(cur);
            if (f.cash !== (next.cash.counted ?? 0)) f.cash = next.summary.net_pay;
            list[i] = next;
            cur = next;
            tabs();
            body();
        }

        /** Re-paint numbers after any change without rebuilding the page. */
        /** Goods the DM should have brought back but did not: pieces and dealer price. */
        function missing(s, f) {
            return s.return_items.reduce((a, r) => {
                const n = Math.max(0, r.expected_return_pcs - f.ret[r.product_id]);
                return { pcs: a.pcs + n, amt: a.amt + n * r.base_rate };
            }, { pcs: 0, amt: 0 });
        }

        function choice(id, show, text, attr, value) {
            const box = document.getElementById(id);
            if (!box) return;
            box.hidden = !show;
            box.querySelector('span').textContent = text;
            box.querySelectorAll('button').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset[attr] === value)));
        }

        function calc() {
            const s = cur;
            const f = form(s);
            const el = document.getElementById('stlBody');
            el.querySelectorAll('[data-cash]').forEach((b) => b.setAttribute('aria-pressed', String(Number(b.dataset.cash) === f.cash)));
            let mism = 0;
            s.return_items.forEach((r) => {
                const row = el.querySelector(`[data-ret="${r.product_id}"]`);
                const v = f.ret[r.product_id];
                const off = v !== r.expected_return_pcs;
                if (off) mism += 1;
                if (!row) return;
                row.classList.toggle('is-off', off);
                const q = Math.max(1, r.qty_per_unit);
                const u = row.querySelector('[data-u]');
                if (u) u.innerHTML = `${H.bnNum(Math.floor(v / q))} <small>${esc(H.bnUnit(r.unit_type))}</small>`;
                row.querySelector('[data-p]').innerHTML = `${H.bnNum(q > 1 ? v % q : v)} <small>পিস</small>`;
                row.querySelectorAll('[data-u], [data-p]').forEach((b) => b.classList.toggle('tone-danger', off));
            });
            let dmg = 0;
            s.damage_review.companies.forEach((c) => {
                const v = f.dmg[c.company_id];
                dmg += v;
                el.querySelector(`[data-dmg="${c.company_id}"] [data-val]`).textContent = tk(v);
            });
            const dt = document.getElementById('stlDmgTotal');
            if (dt) dt.textContent = `মোট ${tk(dmg)}`;
            const miss = missing(s, f);
            const less = Math.max(0, s.damage_review.dsr_amount - dmg);
            choice('stlMiss', miss.pcs > 0, `${H.bnNum(miss.pcs)} পিস মাল কম (${tk(miss.amt)}) — কার নামে যাবে?`, 'miss', f.missFix);
            choice('stlDmgFix', less > 0.004, `DM-এর লেখার চেয়ে ${tk(less)} কম — এই টাকা?`, 'dmgfix', f.dmgFix);
            let srNet = 0;
            s.sr_oc_rows.forEach((r) => {
                const row = el.querySelector(`[data-sr="${r.sr_id}"]`);
                const x = f.sr[r.sr_id];
                const net = x.o + x.c;
                srNet += net;
                row.querySelector('[data-o]').textContent = sg(x.o);
                row.querySelector('[data-c]').textContent = sg(x.c);
                const n = row.querySelector('[data-net]');
                n.textContent = sg(net);
                n.className = `num ${net >= 0 ? 'tone-ok' : 'tone-danger'}`;
                row.querySelector('[data-month]').textContent = sg(r.month + net);
                const dO = Math.round((x.o - r.over) * 100) / 100;
                const dC = Math.round((x.c - r.commission) * 100) / 100;
                const chg = dO !== 0 || dC !== 0;
                const needWhy = chg && !x.why.trim();
                const ok = row.querySelector('[data-ok]');
                ok.textContent = x.ok ? '✓ অনুমোদিত' : needWhy ? 'কারণ দিন' : 'অনুমোদন দিন';
                ok.className = `stl-ok ${x.ok ? 'is-on' : needWhy ? 'is-need' : 'is-go'}`;
                row.querySelectorAll('[data-step]').forEach((b) => { b.disabled = x.ok; });
                const why = el.querySelector(`[data-why="${r.sr_id}"]`);
                why.hidden = !chg;
                if (chg) {
                    why.querySelector('.stl-why').classList.toggle('is-ok', x.ok);
                    why.querySelector('[data-why-chg]').textContent = `✏️ ${[dO ? `ওভার ${sg(dO)}` : '', dC ? `কমিশন ${sg(dC)}` : ''].filter(Boolean).join(' · ')} বদলেছেন`;
                    const tag = why.querySelector('[data-why-tag]');
                    tag.textContent = x.ok ? `✓ অনুমোদিত · ${x.why}` : x.why.trim() ? 'কারণ দেওয়া হয়েছে' : 'কারণ ছাড়া অনুমোদন হবে না';
                    tag.className = `stl-why-tag ${x.ok || x.why.trim() ? 'tone-box-ok' : 'tone-box-danger'}`;
                    why.querySelectorAll('[data-why-pick]').forEach((b) => { b.classList.toggle('is-on', b.dataset.whyPick === x.why); b.disabled = x.ok; });
                    const inp = why.querySelector('[data-why-in]');
                    if (document.activeElement !== inp) inp.value = WHY.includes(x.why) ? '' : x.why;
                    inp.disabled = x.ok;
                }
            });
            const retAll = el.querySelector('[data-ret-all]');
            if (retAll) {
                const shown = s.return_items.filter((r) => f.rf === 'all' || r.company === f.rf);
                const allOk = shown.every((r) => f.rok[r.product_id]);
                retAll.textContent = allOk ? '✓ সব ঠিক আছে' : `এগুলো সব ঠিক আছে (${H.bnNum(shown.length)})`;
                retAll.classList.toggle('is-on', allOk);
            }
            const sn = document.getElementById('stlSrNet');
            if (sn) sn.textContent = `এই ট্রিপে নিট ${sg(srNet)}`;

            const short = f.cash - s.summary.net_pay;
            const cashOk = Math.abs(short) < 1; // paisa is not a gap
            const charge = (f.missFix === 'dm' ? miss.amt : 0) + (f.dmgFix === 'dm' ? less : 0);
            const sumEl = document.getElementById('stlSummary');
            sumEl.textContent = `${cashOk ? 'ক্যাশ মিলেছে' : `${tk(short)} ${short < 0 ? 'কম' : 'বেশি'} ক্যাশ`} · ${mism ? `${H.bnNum(mism)}টি ফেরতে অমিল` : 'ফেরত মিলেছে'}${charge > 0.004 ? ` · DM-এর নামে ${tk(charge)}` : ''}`;
            sumEl.className = `stl-summary ${cashOk && !mism ? 'tone-ok' : 'tone-warn'}`;
            el.querySelector('[data-confirm]').textContent = cashOk && !mism ? 'কনফার্ম · ট্রিপ বন্ধ'
                : miss.pcs && !f.missFix ? 'হারানো মাল কার নামে বাছুন' : !cashOk && short < 0 ? `যেমন আছে কনফার্ম (${tk(short)} কম)` : 'যেমন আছে কনফার্ম';
        }

        app.addEventListener('click', async (e) => {
            const tab = e.target.closest('[data-trip]');
            if (tab) {
                cur = list.find((s) => s.trip.id === Number(tab.dataset.trip));
                tabs();
                body();
                return;
            }
            if (!cur || cur.trip.status_key !== 'in_review') return;
            const f = form(cur);
            const cash = e.target.closest('[data-cash]');
            const step = e.target.closest('[data-step]');
            const ok = e.target.closest('[data-ok]');
            if (cash) { f.cash = Number(cash.dataset.cash); calc(); return; }
            if (ok) {
                const id = ok.closest('[data-sr]').dataset.sr;
                const x = f.sr[id];
                const r = cur.sr_oc_rows.find((y) => String(y.sr_id) === id);
                const chg = Math.abs(x.o - r.over) > 0.004 || Math.abs(x.c - r.commission) > 0.004;
                if (x.ok || (chg && !x.why.trim())) return;
                x.ok = true;
                calc();
                return;
            }
            const mf = e.target.closest('[data-miss]');
            if (mf) { f.missFix = mf.dataset.miss; calc(); return; }
            const df = e.target.closest('[data-dmgfix]');
            if (df) { f.dmgFix = df.dataset.dmgfix; calc(); return; }
            const pick = e.target.closest('[data-why-pick]');
            if (pick) { f.sr[pick.closest('[data-why]').dataset.why].why = pick.dataset.whyPick; calc(); return; }
            const rf = e.target.closest('[data-rf]');
            if (rf) { f.rf = rf.dataset.rf; body(); return; }
            if (e.target.closest('[data-ret-all]')) {
                cur.return_items.filter((r) => f.rf === 'all' || r.company === f.rf).forEach((r) => { f.rok[r.product_id] = true; });
                body();
                return;
            }
            if (e.target.closest('[data-exp-open]')) { f.expOpen = true; body(); app.querySelector('[data-exp-amt]')?.focus(); return; }
            if (e.target.closest('[data-exp-close]')) { f.expOpen = false; body(); return; }
            const et = e.target.closest('[data-exp-type]');
            if (et) { f.exp.type = et.dataset.expType; body(); return; }
            const save = e.target.closest('[data-exp-save]');
            if (save) {
                try {
                    const res = await H.withButtonLoading(save, 'যোগ হচ্ছে…', () => H.api('POST', H.url(`/partner/settlements/${cur.trip.id}/expenses`), {
                        type: f.exp.type, amount: f.exp.amt, place: f.exp.place,
                    }));
                    f.exp.amt = '';
                    f.exp.place = '';
                    refresh(res.settlement);
                    H.showToast(res.message);
                } catch (err) { H.showToast(err.message); }
                return;
            }
            const del = e.target.closest('[data-exp-del]');
            if (del) {
                if (!window.confirm('এই খরচ মুছবেন?')) return;
                try {
                    const res = await H.api('DELETE', H.url(`/partner/settlements/${cur.trip.id}/expenses/${del.dataset.expDel}`));
                    refresh(res.settlement);
                } catch (err) { H.showToast(err.message); }
                return;
            }
            if (step) {
                const d = Number(step.dataset.step);
                const ret = step.closest('[data-ret]');
                const dm = step.closest('[data-dmg]');
                const sr = step.closest('[data-sr]');
                if (ret) {
                    const r = cur.return_items.find((x) => String(x.product_id) === ret.dataset.ret);
                    const want = f.ret[r.product_id] + d;
                    if (want > r.expected_return_pcs) H.showToast('বাকি পিস দোকানে বিক্রি দেখানো আছে। বেশি মাল এলে “গরমিল ফ্ল্যাগ” করে DM-কে ডেলিভারি ঠিক করতে বলুন।');
                    f.ret[r.product_id] = Math.min(r.expected_return_pcs, Math.max(0, want));
                } else if (dm) {
                    f.dmg[dm.dataset.dmg] = Math.max(0, f.dmg[dm.dataset.dmg] + d);
                } else if (sr) {
                    const x = f.sr[sr.dataset.sr];
                    if (step.dataset.k === 'o') x.o = Math.max(0, x.o + d);
                    else x.c = Math.min(0, x.c - d);
                }
                calc();
                return;
            }
            if (e.target.closest('[data-flag]')) {
                const note = window.prompt('DM-কে কী ঠিক করতে হবে? (এই নোটসহ হিসাব DM-এর কাছে ফেরত যাবে)');
                if (!note || !note.trim()) return;
                await H.submitAction(e.target.closest('[data-flag]'), null, 'পাঠানো হচ্ছে…',
                    () => H.api('POST', H.url(`/partner/settlements/${cur.trip.id}/send-back`), { note: note.trim() }));
                return;
            }
            const btn = e.target.closest('[data-confirm]');
            if (!btn) return;
            const noWhy = cur.sr_oc_rows.find((r) => {
                const x = f.sr[r.sr_id];
                return (Math.abs(x.o - r.over) > 0.004 || Math.abs(x.c - r.commission) > 0.004) && !x.why.trim();
            });
            if (noWhy) { H.showToast(`${noWhy.sr_name}-এর ওভার/কমিশন বদলানোর কারণ লিখুন।`); return; }
            if (missing(cur, f).pcs && !f.missFix) {
                H.showToast('হারানো মাল কার নামে যাবে বাছুন।');
                document.getElementById('stlMiss').scrollIntoView({ block: 'center', behavior: 'smooth' });
                return;
            }
            if (!window.confirm(`${H.bnDigits(cur.trip.code)} কনফার্ম করবেন? ফেরত মাল স্টকে উঠবে আর ট্রিপ বন্ধ হবে।`)) return;
            await H.submitAction(btn, null, 'কনফার্ম হচ্ছে…', () => H.api('POST', H.url(`/partner/settlements/${cur.trip.id}/approve`), {
                cash_received: f.cash,
                returns: f.ret,
                missing_fix: f.missFix || null,
                damage_by_company: f.dmg,
                damage_fix: f.dmgFix,
                sr_oc: Object.fromEntries(Object.entries(f.sr).map(([id, x]) => [id, Math.round((x.o + x.c) * 100) / 100])),
                sr_oc_reason: Object.fromEntries(Object.entries(f.sr).map(([id, x]) => [id, x.why.trim()])),
            }));
        });

        // Typing: reason text, expense amount / place (keep focus — no full re-render)
        app.addEventListener('input', (e) => {
            if (!cur || cur.trip.status_key !== 'in_review') return;
            const f = form(cur);
            const why = e.target.closest('[data-why-in]');
            if (why) { f.sr[why.closest('[data-why]').dataset.why].why = why.value; calc(); return; }
            if (e.target.matches('[data-exp-place]')) { f.exp.place = e.target.value; return; }
            if (e.target.matches('[data-exp-amt]')) {
                f.exp.amt = e.target.value;
                const amt = Number(f.exp.amt) || 0;
                const b = app.querySelector('[data-exp-save]');
                b.disabled = amt <= 0;
                b.textContent = amt > 0 ? `+ যোগ করুন · ${tk(amt)}` : 'টাকার অঙ্ক লিখুন';
            }
        });
        document.addEventListener('keydown', (e) => {
            if (e.key === 'Escape' && document.body.contains(app) && cur && forms[cur.trip.id]?.expOpen) { forms[cur.trip.id].expOpen = false; body(); }
        });

        tabs();
        body();
        day();
    });
})();
