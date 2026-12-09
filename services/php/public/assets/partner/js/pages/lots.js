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

        // ------------------------------------------------------------- lot popup
        // One company per lot: pick it on top, every product of it is one table row; blank rows are ignored.
        const prod = (id) => products.find((x) => x.id === id);
        const coProducts = () => products.filter((p) => String(p.company_id) === String(f.co) && (!p.off || f.rows[p.id]));
        const coName = () => companies.find((c) => String(c.id) === String(f.co))?.name || '';
        const openCompanies = () => companies.filter((c) => !products.some((p) => p.off && String(p.company_id) === String(c.id)));

        const row = (pid) => (f.rows[pid] ||= { ctn: '', pc: '', exp: '', price: prod(pid).price_pc ? String(prod(pid).price_pc) : '' });
        const pcsOf = (pid) => {
            const r = f.rows[pid];
            if (!r) return 0;
            const n = (v) => Math.max(0, Math.floor(Number(v) || 0));
            return n(r.ctn) * Math.max(1, prod(pid).qty_per_unit) + n(r.pc);
        };
        const filled = () => Object.keys(f.rows).map(Number).filter((pid) => pcsOf(pid) > 0);
        const lineValue = (pid) => pcsOf(pid) * (Number(f.rows[pid]?.price) || 0);

        /** Read-only: a fixed-price product's margin follows the buying price typed here. */
        const marginText = (pid) => {
            const p = prod(pid);
            if (p.price_mode !== 'price') return p.margin === undefined ? '—' : `${H.bnNum(p.margin)}%`;
            const buy = Number(f.rows[pid] ? f.rows[pid].price : p.price_pc);
            return buy > 0 ? `${H.bnNum(Math.round((p.sell_pc / buy - 1) * 10000) / 100)}%` : '—';
        };

        function open(lot) {
            if (lot) {
                // Products switched off since are not in the active list; keep them editable on this lot.
                lot.rows.forEach((r) => {
                    if (!prod(r.product_id)) {
                        products.push({ id: r.product_id, name: r.product, company_id: lot.company_id, unit_type: r.unit_type, qty_per_unit: r.qty_per_unit, price_pc: r.company_price, off: true });
                    }
                });
                f = {
                    id: lot.id, code: lot.code, locked: !lot.deletable, src: lot.source, co: lot.company_id, date: lot.date,
                    challan: lot.challan_no || '', vehicle: lot.vehicle || '', by: lot.received_by || '', hasPhoto: !!lot.challan_photo, rows: {},
                };
                lot.rows.forEach((r) => {
                    const q = Math.max(1, r.qty_per_unit);
                    f.rows[r.product_id] = {
                        ctn: q > 1 && r.pcs >= q ? String(Math.floor(r.pcs / q)) : '',
                        pc: String(q > 1 ? (r.pcs % q || '') : r.pcs),
                        exp: r.expire_date || '', price: String(r.company_price),
                    };
                });
            } else {
                const list = openCompanies();
                const pre = list.find((c) => String(c.id) === String(st.co)) || (list.length === 1 ? list[0] : null);
                f = { src: 'company', co: pre?.id || null, date: app.dataset.today, challan: '', vehicle: '', by: '', rows: {} };
            }
            modal();
        }

        function rowHtml(p) {
            const r = f.rows[p.id] || { ctn: '', pc: '', exp: '', price: p.price_pc ? String(p.price_pc) : '' };
            const many = p.qty_per_unit > 1;
            const off = f.locked ? 'disabled' : '';
            const num = (k, label, step = '1') => `<input class="pd-in" type="number" min="0" step="${step}" inputmode="decimal" data-r="${k}" value="${esc(r[k])}" aria-label="${esc(p.name)} ${label}" ${off}>`;
            return `
            <tr data-pid="${p.id}" data-name="${esc(p.name.toLowerCase())}" class="${pcsOf(p.id) ? 'is-on' : ''}">
                <th scope="row"><b>${esc(p.name)}</b><small>${many ? `${H.bnNum(p.qty_per_unit)} পিস/${esc(H.bnUnit(p.unit_type))}` : 'পিস হিসাবে'}</small></th>
                <td>${many ? `<span class="lt-unit">${num('ctn', H.bnUnit(p.unit_type))}<small>${esc(H.bnUnit(p.unit_type))}</small></span>` : '<span class="muted">—</span>'}</td>
                <td><span class="lt-unit">${num('pc', 'পিস')}<small>পিস</small></span></td>
                <td class="num" data-qty>${pcsOf(p.id) ? `${H.bnNum(pcsOf(p.id))} পিস` : '—'}</td>
                <td><input class="pd-in" type="date" data-r="exp" value="${esc(r.exp)}" aria-label="${esc(p.name)} মেয়াদ" ${off}></td>
                <td>${num('price', 'কেনা দাম প্রতি পিস', '0.01')}</td>
                <td class="num" data-margin>${marginText(p.id)}</td>
                <td class="num" data-total>${pcsOf(p.id) ? tk(lineValue(p.id)) : '—'}</td>
            </tr>`;
        }

        const sumHtml = () => {
            const ids = filled();
            return `<span>${H.bnNum(ids.length)}টি পণ্য · ${H.bnNum(ids.reduce((a, id) => a + pcsOf(id), 0))} পিস</span><b>${tk(ids.reduce((a, id) => a + lineValue(id), 0))}</b>`;
        };

        function modal() {
            const box = document.getElementById('ltDrawer');
            const scroll = box.querySelector('.lt-mbody')?.scrollTop || 0;
            if (!f) { box.innerHTML = ''; return; }
            const list = f.co ? coProducts() : [];
            const fixed = !!f.id;
            box.innerHTML = `
            <div class="stl-drawer lt-modal">
                <button type="button" class="stl-scrim" data-close aria-label="বন্ধ করুন"></button>
                <form class="stl-drawer-panel pd-form lt-form" role="dialog" aria-label="লট এন্ট্রি" novalidate>
                    <div class="lt-dhead">
                        <span class="lt-dhead-ic">${BOX}</span>
                        <span class="lt-dhead-t"><b>${f.id ? `লট বদলান · ${esc(H.bnDigits(f.code))}` : 'নতুন লট এন্ট্রি'}</b><small>এক লটে এক কোম্পানির মাল</small></span>
                        <button type="button" class="lt-x" data-close aria-label="বন্ধ করুন">✕</button>
                    </div>
                    <div class="lt-top">
                        <label class="lt-f lt-f-co"><span>কোম্পানি</span><select class="pd-in" data-company ${fixed ? 'disabled' : ''}>
                            ${fixed ? `<option>${esc(coName())}</option>` : `<option value="">কোম্পানি বাছুন…</option>${openCompanies().map((c) => `<option value="${c.id}" ${String(c.id) === String(f.co) ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}`}
                        </select></label>
                        <label class="lt-f"><span>তারিখ</span><input class="pd-in" type="date" data-f="date" value="${esc(f.date)}" max="${app.dataset.today}"></label>
                        <label class="lt-f"><span>চালান নম্বর</span><input class="pd-in" data-f="challan" value="${esc(f.challan)}" maxlength="60"></label>
                        <label class="lt-f"><span>গাড়ি / ড্রাইভার</span><input class="pd-in" data-f="vehicle" value="${esc(f.vehicle)}" maxlength="100"></label>
                        <label class="lt-f"><span>গ্রহণ করছেন</span><input class="pd-in" data-f="by" value="${esc(f.by)}" maxlength="100"></label>
                        <label class="lt-f"><span>চালানের ছবি</span><span class="pd-in lt-file">📷 ${esc(f.photo ? f.photo.name : f.hasPhoto ? 'ছবি আছে · বদলান' : 'ছবি দিন')}<input type="file" accept="image/jpeg,image/png,image/webp" name="challan_photo"></span></label>
                    </div>
                    <div class="lt-mbody">
                        ${f.locked ? '<p class="lt-lock">🔒 এই লটের মাল ভ্যানে চলে গেছে, তাই পণ্য-পরিমাণ-দাম বদলানো যাবে না। উপরের তথ্য বদলাতে পারবেন।</p>' : ''}
                        ${!f.co ? '<p class="lt-empty">উপরে কোম্পানি বাছুন — তার সব পণ্য এখানে আসবে</p>'
        : !list.length ? '<p class="lt-empty">এই কোম্পানির কোনো চালু পণ্য নেই — আগে পণ্য পেজে যোগ করুন</p>' : `
                        ${list.length > 6 ? '<input class="pd-in lt-search" type="search" data-q placeholder="পণ্য খুঁজুন…" aria-label="পণ্য খুঁজুন">' : ''}
                        <table class="lt-table">
                            <thead><tr><th rowspan="2">পণ্য</th><th colspan="3" class="lt-qh">পরিমাণ (Qty)</th><th rowspan="2">মেয়াদ</th><th rowspan="2">কেনা/পিস ৳</th><th rowspan="2">মার্জিন</th><th rowspan="2">মোট ৳</th></tr>
                                <tr><th>ইউনিট</th><th>+ পিস</th><th>মোট পিস</th></tr></thead>
                            <tbody>${list.map(rowHtml).join('')}</tbody>
                        </table>`}
                    </div>
                    <div class="lt-mfoot">
                        <div class="modal-error" data-form-error hidden></div>
                        <div class="lt-sum">${sumHtml()}</div>
                        <button type="submit" class="pd-save" data-save>${f.id ? '✓ পরিবর্তন সেভ করুন' : '✓ গ্রহণ করুন · স্টকে যোগ'}</button>
                    </div>
                </form>
            </div>`;
            box.querySelector('.lt-mbody').scrollTop = scroll;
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
            if (f && e.target.closest('[data-close]')) {
                if (!f.id && filled().length && !window.confirm('লেখা তথ্য মুছে যাবে। বন্ধ করবেন?')) return;
                f = null;
                modal();
            }
        });

        app.addEventListener('input', (e) => {
            if (!f) return;
            if (e.target.matches('[data-q]')) {
                const q = e.target.value.trim().toLowerCase();
                app.querySelectorAll('.lt-table tbody tr').forEach((tr) => { tr.hidden = !tr.dataset.name.includes(q); });
                return;
            }
            const k = e.target.dataset.f;
            if (k) { f[k] = e.target.value; return; }
            const rk = e.target.dataset.r;
            const tr = e.target.closest('[data-pid]');
            if (!rk || !tr) return;
            const pid = Number(tr.dataset.pid);
            row(pid)[rk] = e.target.value;
            tr.classList.toggle('is-on', pcsOf(pid) > 0);
            tr.querySelector('[data-margin]').textContent = marginText(pid);
            tr.querySelector('[data-qty]').textContent = pcsOf(pid) ? `${H.bnNum(pcsOf(pid))} পিস` : '—';
            tr.querySelector('[data-total]').textContent = pcsOf(pid) ? tk(lineValue(pid)) : '—';
            app.querySelector('.lt-sum').innerHTML = sumHtml();
        });

        // Enter jumps down the same column instead of saving.
        app.addEventListener('keydown', (e) => {
            if (e.key !== 'Enter' || !f || !e.target.matches('.lt-form input')) return;
            e.preventDefault();
            const k = e.target.dataset.r;
            let tr = e.target.closest('[data-pid]')?.nextElementSibling;
            while (tr && (tr.hidden || !tr.querySelector(`[data-r="${k}"]`))) tr = tr.nextElementSibling;
            tr?.querySelector(`[data-r="${k}"]`).focus();
        });

        app.addEventListener('change', (e) => {
            if (!f) return;
            if (e.target.matches('[data-company]')) {
                if (filled().length && !window.confirm('কোম্পানি বদলালে লেখা পরিমাণ মুছে যাবে। বদলাবেন?')) { e.target.value = f.co; return; }
                f.co = e.target.value ? Number(e.target.value) : null;
                f.rows = {};
                modal();
            }
            if (e.target.matches('input[name="challan_photo"]')) {
                f.photo = e.target.files[0] || null;
                modal();
            }
        });

        app.addEventListener('submit', async (e) => {
            const form = e.target.closest('.lt-form');
            if (!form || !f) return;
            e.preventDefault();
            const ids = filled();
            if (!f.locked) {
                if (!f.co) { H.formError(form, 'আগে কোম্পানি বাছুন।'); return; }
                if (!ids.length) { H.formError(form, 'অন্তত একটি পণ্যের পরিমাণ লিখুন।'); return; }
                const bad = ids.find((id) => !f.rows[id].exp || !(Number(f.rows[id].price) > 0));
                if (bad) {
                    const k = !f.rows[bad].exp ? 'exp' : 'price';
                    H.formError(form, `${prod(bad).name}: ${k === 'exp' ? 'মেয়াদ দিন' : 'কেনা দাম দিন'}।`);
                    form.querySelector(`[data-pid="${bad}"] [data-r="${k}"]`)?.focus();
                    return;
                }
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
                ids.forEach((id, i) => {
                    fd.append(`items[${i}][product_id]`, id);
                    fd.append(`items[${i}][pcs]`, pcsOf(id));
                    fd.append(`items[${i}][expire_date]`, f.rows[id].exp);
                    fd.append(`items[${i}][price_pc]`, f.rows[id].price);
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
