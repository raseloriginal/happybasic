(() => {
    'use strict';
    const H = window.HappyPartner;
    const esc = H.escapeHtml;
    const PALETTE = ['#1F5FD6', '#F57C00', '#0F8A5F', '#7A3FD1', '#C2325E', '#E59A12'];
    const color = (s) => PALETTE[[...String(s || '')].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7) % PALETTE.length];
    const tk = (n) => H.formatMoney(Number(n) || 0);
    const SRC = { company: 'কোম্পানি', dealer: 'ডিলার', hub: 'হাব' };
    const BOX = '<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" aria-hidden="true"><path d="M21 8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16Z"/><path d="m3.3 7 8.7 5 8.7-5M12 22V12"/></svg>';

    /** "4 কার্টন" or "4 কার্টন + 3 পিস". */
    function qty(pcs, it) {
        const q = Math.max(1, Number(it.qty_per_unit || 1));
        if (q === 1) return `${H.bnNum(pcs)} পিস`;
        const u = Math.floor(pcs / q);
        const r = pcs % q;
        return [u ? `${H.bnNum(u)} ${esc(H.bnUnit(it.unit_type))}` : '', r || !u ? `${H.bnNum(r)} পিস` : ''].filter(Boolean).join(' + ');
    }
    const when = (l) => {
        const d = H.bnDigits(new Date(`${l.date}T00:00`).toLocaleDateString('bn-BD', { day: 'numeric', month: 'short' }));
        const t = l.created_at ? new Date(l.created_at.replace(' ', 'T')).toLocaleTimeString('bn-BD', { hour: 'numeric', minute: '2-digit' }) : '';
        return `${d}${t ? ` ${t}` : ''}`;
    };

    H.registerPage(() => {
        const app = document.getElementById('lotsApp');
        if (!app) return;
        const lots = JSON.parse(app.dataset.lots || '[]');
        const companies = JSON.parse(app.dataset.companies || '[]');
        const products = JSON.parse(app.dataset.products || '[]');
        const st = { co: 'all', open: null };
        let f = null;

        function chips() {
            document.getElementById('ltChips').innerHTML = [{ id: 'all', name: 'সব' }, ...companies]
                .map((c) => `<button type="button" class="pd-chip ${String(st.co) === String(c.id) ? 'is-on' : ''}" data-co="${c.id}">${esc(c.name)}</button>`).join('');
        }

        function list() {
            const shown = lots.filter((l) => st.co === 'all' || String(l.company_id) === String(st.co));
            document.getElementById('ltList').innerHTML = shown.map((l) => {
                const open = st.open === l.id;
                const c = color(l.company);
                return `
                <section class="lt-card">
                    <button type="button" class="lt-head" data-open="${l.id}" aria-expanded="${open}">
                        <span class="lt-ic" style="background:${c}1A;color:${c}">${BOX}</span>
                        <span class="lt-title"><b>${esc(H.bnDigits(l.code))} · ${esc(l.company)}</b><span>${esc(when(l))} · ${esc(SRC[l.source] || 'কোম্পানি')}</span></span>
                        <span class="lt-cnt">${H.bnNum(l.items_count)}টি পণ্য · ${H.bnNum(l.total_pcs)} পিস</span>
                        <span class="lt-val"><b>${tk(l.total_value)}</b></span>
                        <span class="lt-arr ${open ? 'is-open' : ''}">${open ? 'লুকান ▴' : 'পণ্য দেখুন ▾'}</span>
                    </button>
                    ${open ? `
                    <div class="lt-body">
                        <div class="lt-grid lt-ghead"><span>পণ্য</span><span>পরিমাণ</span><span>দাম/পিস</span><span>মেয়াদ</span><span>মোট</span></div>
                        ${l.rows.map((r) => `
                        <div class="lt-grid"><b>${esc(r.product)}</b>
                            <span class="num"><b>${H.bnNum(r.pcs)} পিস</b>${r.qty_per_unit > 1 ? `<small class="muted"> (${qty(r.pcs, r)})</small>` : ''}</span>
                            <span class="num">${tk(r.company_price)}</span><span>${esc(H.bnDigits(r.expire_date || '—'))}</span><span class="num">${tk(r.subtotal)}</span></div>`).join('')}
                        <div class="lt-foot">
                            <span>চালান ${esc(l.challan_no || '—')}</span><span>গাড়ি ${esc(l.vehicle || '—')}</span><span>গ্রহণ করেছেন ${esc(l.received_by || '—')}</span>
                            ${l.challan_photo ? `<a href="${esc(l.challan_photo)}" target="_blank" rel="noopener">📷 চালানের ছবি দেখুন</a>` : '<span>📷 ছবি নেই</span>'}
                            <span class="lt-foot-act">
                                <button type="button" class="lt-edit" data-edit="${l.id}">✏️ বদলান</button>
                                ${l.deletable ? `<button type="button" class="pd-del" data-del="${l.id}">লট মুছুন</button>` : ''}
                            </span>
                        </div>
                    </div>` : ''}
                </section>`;
            }).join('') || '<div class="empty-state"><p>এখনো কোনো লট নেই। “+ নতুন লট” চাপুন।</p></div>';
        }

        // ------------------------------------------------------------- new lot drawer
        const coProducts = () => (f.co ? products.filter((p) => String(p.company_id) === String(f.co)) : products);
        const coName = () => companies.find((c) => String(c.id) === String(f.co))?.name || '';

        function open(lot) {
            if (lot) {
                // Products switched off since are not in the active list; keep them editable on this lot.
                lot.rows.forEach((r) => {
                    if (!products.some((p) => p.id === r.product_id)) {
                        products.push({ id: r.product_id, name: r.product, company_id: lot.company_id, unit_type: r.unit_type, qty_per_unit: r.qty_per_unit, price_pc: r.company_price, off: true });
                    }
                });
                f = {
                    id: lot.id, code: lot.code, locked: !lot.deletable, src: lot.source, co: lot.company_id, date: lot.date,
                    challan: lot.challan_no || '', vehicle: lot.vehicle || '', by: lot.received_by || '', hasPhoto: !!lot.challan_photo,
                    rows: lot.rows.map((r) => ({ pid: r.product_id, pcs: r.pcs, exp: r.expire_date || '', price: String(r.company_price) })),
                };
                drawer();
                return;
            }
            f = { src: 'company', co: null, date: app.dataset.today, challan: '', vehicle: '', by: '', rows: [] };
            drawer();
        }

        /** "= 5 ডজন + 3 পিস" under the pieces box (only when a unit holds more than one piece). */
        const conv = (r) => {
            const p = products.find((x) => x.id === r.pid);
            return p.qty_per_unit > 1 && r.pcs > 0 ? `= ${qty(r.pcs, p)}` : '';
        };

        function rowHtml(r, i) {
            const p = products.find((x) => x.id === r.pid);
            const u = esc(H.bnUnit(p.unit_type));
            if (f.locked) {
                return `
            <div class="lt-item is-locked">
                <div class="lt-item-head"><span class="lt-item-name"><b>${esc(p.name)}</b><small>${H.bnNum(p.qty_per_unit)} পিস/${u}</small></span></div>
                <div class="lt-ro"><span><small>পরিমাণ</small><b>${H.bnNum(r.pcs)} পিস</b></span><span><small>মেয়াদ</small><b>${esc(H.bnDigits(r.exp || '—'))}</b></span><span><small>দাম / পিস</small><b>${tk(r.price)}</b></span></div>
            </div>`;
            }
            return `
            <div class="lt-item" data-row="${i}">
                <div class="lt-item-head">
                    <span class="lt-item-name"><b>${esc(p.name)}</b><small>${H.bnNum(p.qty_per_unit)} পিস/${u}</small></span>
                    <button type="button" class="lt-rm" data-rm aria-label="পণ্য সরান" title="সরান">
                        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M3 6h18M8 6V4h8v2M19 6l-1 14H6L5 6"/></svg></button>
                </div>
                <div class="lt-item-more">
                    <label class="lt-f lt-f-qty"><span>পরিমাণ (পিস)</span>
                        <span class="lt-step"><button type="button" data-step="-1" aria-label="কমান">−</button>
                            <input type="number" min="0" inputmode="numeric" data-r="pcs" value="${r.pcs}" aria-label="পরিমাণ (পিস)"><small>পিস</small>
                            <button type="button" data-step="1" aria-label="বাড়ান">+</button></span>
                        <small class="lt-conv" data-conv>${conv(r)}</small></label>
                    <label class="lt-f"><span>মেয়াদ</span><input class="pd-in" type="date" data-r="exp" value="${esc(r.exp)}"></label>
                    <label class="lt-f"><span>দাম / পিস (৳)</span><input class="pd-in" type="number" min="0" step="0.01" inputmode="decimal" data-r="price" value="${esc(r.price)}"></label>
                </div>
            </div>`;
        }

        function sums() {
            let pcs = 0; let val = 0;
            f.rows.forEach((r) => {
                pcs += r.pcs;
                val += r.pcs * (Number(r.price) || 0);
            });
            return [pcs, val];
        }

        function drawer() {
            const box = document.getElementById('ltDrawer');
            const scroll = box.querySelector('.pd-dbody')?.scrollTop || 0;
            if (!f) { box.innerHTML = ''; return; }
            const opts = coProducts().filter((p) => !p.off && !f.rows.some((r) => r.pid === p.id));
            const [units, val] = sums();
            const sec = (n, t) => `<div class="lt-sec-h"><span class="stl-num">${H.bnNum(n)}</span><b>${t}</b></div>`;
            box.innerHTML = `
            <div class="stl-drawer">
                <button type="button" class="stl-scrim" data-close aria-label="বন্ধ করুন"></button>
                <form class="stl-drawer-panel pd-form lt-form" role="dialog" aria-label="নতুন লট এন্ট্রি" novalidate>
                    <div class="lt-dhead">
                        <span class="lt-dhead-ic">${BOX}</span>
                        <span class="lt-dhead-t"><b>${f.id ? `লট বদলান · ${esc(H.bnDigits(f.code))}` : 'নতুন লট এন্ট্রি'}</b><small>${f.id ? esc(coName()) : 'গুদামে মাল ঢুকলে চালান মিলিয়ে নিন'}</small></span>
                        <button type="button" class="lt-x" data-close aria-label="বন্ধ করুন">✕</button>
                    </div>
                    <div class="pd-dbody lt-dbody">
                        <section class="lt-sec">
                            ${sec(1, 'চালানের তথ্য')}
                            <div class="lt-fields">
                                <label class="lt-f"><span>চালান নম্বর</span><input class="pd-in" data-f="challan" value="${esc(f.challan)}" placeholder="CH-88214" maxlength="60"></label>
                                <label class="lt-f"><span>তারিখ</span><input class="pd-in" type="date" data-f="date" value="${esc(f.date)}" max="${app.dataset.today}"></label>
                                <label class="lt-f"><span>গাড়ি / ড্রাইভার</span><input class="pd-in" data-f="vehicle" value="${esc(f.vehicle)}" placeholder="রাজশাহী ট-11-2045" maxlength="100"></label>
                                <label class="lt-f"><span>গ্রহণ করছেন</span><input class="pd-in" data-f="by" value="${esc(f.by)}" placeholder="সাঈদ (গুদাম)" maxlength="100"></label>
                            </div>
                            <label class="lt-photo ${f.photo ? 'has-file' : ''}">
                                <span class="lt-photo-ic">📷</span>
                                <span class="lt-photo-t"><b>${esc(f.photo ? f.photo.name : f.hasPhoto ? 'চালানের ছবি আছে' : 'চালানের ছবি তুলুন')}</b><small>${f.photo ? '✓ যুক্ত হয়েছে · বদলাতে আবার চাপুন' : f.hasPhoto ? 'নতুন ছবি দিলে আগেরটা বদলে যাবে' : 'ঐচ্ছিক · JPG / PNG, 5 MB পর্যন্ত'}</small></span>
                                <input type="file" accept="image/jpeg,image/png,image/webp" capture="environment" name="challan_photo">
                            </label>
                        </section>
                        <section class="lt-sec">
                            ${sec(2, `পণ্য ও পরিমাণ${f.co ? ` <span class="lt-co">${esc(coName())}</span>` : ''}`)}
                            ${f.locked ? '<p class="lt-lock">🔒 এই লটের মাল ভ্যানে চলে গেছে, তাই পণ্য-পরিমাণ-দাম বদলানো যাবে না। চালানের তথ্য বদলাতে পারবেন।</p>' : ''}
                            ${f.rows.map(rowHtml).join('')}
                            ${f.locked ? '' : opts.length ? `<label class="lt-add"><span>＋ পণ্য যোগ করুন</span><select data-add aria-label="পণ্য যোগ করুন"><option value="">পণ্য বাছুন…</option>${f.co
                                ? opts.map((p) => `<option value="${p.id}">${esc(p.name)}</option>`).join('')
                                : companies.map((c) => { const g = opts.filter((p) => String(p.company_id) === String(c.id)); return g.length ? `<optgroup label="${esc(c.name)}">${g.map((p) => `<option value="${p.id}">${esc(p.name)}</option>`).join('')}</optgroup>` : ''; }).join('')}</select></label>`
                                : `<p class="lt-empty">${products.length ? 'এই কোম্পানির সব পণ্য যোগ হয়েছে' : 'কোনো চালু পণ্য নেই — আগে পণ্য পেজে যোগ করুন'}</p>`}
                            ${f.co && !f.locked ? '<p class="lt-hint">একটি লটে একই কোম্পানির পণ্য থাকে · অন্য কোম্পানির মাল আলাদা লটে দিন</p>' : ''}
                        </section>
                        <div class="modal-error" data-form-error hidden></div>
                    </div>
                    <div class="pd-dfoot lt-dfoot">
                        <div class="lt-sum"><span>${H.bnNum(f.rows.length)}টি পণ্য · ${H.bnNum(units)} পিস</span><b>${tk(val)}</b></div>
                        <button type="submit" class="pd-save" data-save ${f.rows.length ? '' : 'disabled'}>${f.id ? '✓ পরিবর্তন সেভ করুন' : '✓ গ্রহণ করুন · স্টকে যোগ'}</button>
                    </div>
                </form>
            </div>`;
            const body = box.querySelector('.pd-dbody');
            if (body) body.scrollTop = scroll;
        }

        app.addEventListener('click', async (e) => {
            const co = e.target.closest('[data-co]');
            if (co) { st.co = co.dataset.co; chips(); list(); return; }
            const op = e.target.closest('[data-open]');
            if (op) { st.open = st.open === Number(op.dataset.open) ? null : Number(op.dataset.open); list(); return; }
            const del = e.target.closest('[data-del]');
            if (del) {
                if (!window.confirm('এই লট মুছবেন? এর স্টক আর কোম্পানির খাতার এন্ট্রিও মুছে যাবে।')) return;
                await H.submitAction(del, null, 'মুছে ফেলা হচ্ছে…', () => H.api('DELETE', H.url(`/partner/lots/${del.dataset.del}`)));
                return;
            }
            const ed = e.target.closest('[data-edit]');
            if (ed) { open(lots.find((l) => String(l.id) === ed.dataset.edit)); return; }
            if (!f) return;
            if (e.target.closest('[data-close]')) { f = null; drawer(); return; }
            const row = e.target.closest('[data-row]');
            if (!row) return;
            const r = f.rows[Number(row.dataset.row)];
            const step = e.target.closest('[data-step]');
            if (step) {
                r.pcs = Math.max(0, r.pcs + Number(step.dataset.step));
                drawer();
                return;
            }
            if (e.target.closest('[data-rm]')) {
                f.rows.splice(Number(row.dataset.row), 1);
                if (!f.rows.length && !f.id) f.co = null; // an existing lot keeps its company
                drawer();
            }
        });

        app.addEventListener('input', (e) => {
            if (!f) return;
            const k = e.target.dataset.f;
            if (k) { f[k] = e.target.value; return; }
            const rk = e.target.dataset.r;
            const row = e.target.closest('[data-row]');
            if (!rk || !row) return;
            const r = f.rows[Number(row.dataset.row)];
            if (rk === 'pcs') {
                r.pcs = Math.max(0, Math.floor(Number(e.target.value) || 0));
                row.querySelector('[data-conv]').innerHTML = conv(r);
            } else if (rk === 'exp') r.exp = e.target.value;
            else if (rk === 'price') r.price = e.target.value;
            const [pcs, val] = sums();
            const sum = app.querySelector('.lt-sum');
            sum.innerHTML = `<span>${H.bnNum(f.rows.length)}টি পণ্য · ${H.bnNum(pcs)} পিস</span><b>${tk(val)}</b>`;
        });

        app.addEventListener('change', (e) => {
            if (!f) return;
            if (e.target.matches('[data-add]') && e.target.value) {
                const p = products.find((x) => String(x.id) === e.target.value);
                if (!f.co) f.co = p.company_id;
                f.rows.push({ pid: p.id, pcs: 0, exp: '', price: p.price_pc ? String(p.price_pc) : '' });
                drawer();
            }
            if (e.target.matches('input[name="challan_photo"]')) {
                f.photo = e.target.files[0] || null;
                drawer();
            }
        });

        app.addEventListener('submit', async (e) => {
            const form = e.target.closest('.lt-form');
            if (!form || !f) return;
            e.preventDefault();
            const bad = f.locked ? null : f.rows.find((r) => !r.exp || !(Number(r.price) > 0) || r.pcs < 1);
            if (bad) {
                const p = products.find((x) => x.id === bad.pid);
                H.formError(form, `${p.name}: ${bad.pcs < 1 ? 'কত পিস লিখুন' : !bad.exp ? 'মেয়াদ দিন' : 'দাম/পিস দিন'}।`);
                return;
            }
            const fd = new FormData();
            fd.append('company_id', f.co);
            fd.append('source', f.src);
            fd.append('lot_date', f.date);
            fd.append('challan_no', f.challan);
            fd.append('vehicle', f.vehicle);
            fd.append('received_by', f.by);
            if (f.photo) fd.append('challan_photo', f.photo);
            if (!f.locked) {
                f.rows.forEach((r, i) => {
                    fd.append(`items[${i}][product_id]`, r.pid);
                    fd.append(`items[${i}][pcs]`, r.pcs);
                    fd.append(`items[${i}][expire_date]`, r.exp);
                    fd.append(`items[${i}][price_pc]`, r.price);
                });
            }
            await H.submitAction(form.querySelector('[data-save]'), form, f.id ? 'সেভ হচ্ছে…' : 'গ্রহণ হচ্ছে…',
                () => H.api('POST', H.url(f.id ? `/partner/lots/${f.id}` : '/partner/lots'), fd));
        });

        document.querySelectorAll('[data-lot-new]').forEach((b) => b.addEventListener('click', () => open(null)));
        chips();
        list();
    });
})();
