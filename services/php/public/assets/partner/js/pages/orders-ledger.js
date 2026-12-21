(() => {
    'use strict';
    const H = window.HappyPartner;
    const esc = H.escapeHtml;
    const tk = (n) => H.formatMoney(Math.round(Number(n) || 0));
    const sg = (n) => `${n > 0.004 ? '+' : n < -0.004 ? '−' : ''}${tk(Math.abs(n))}`;
    // pending = waiting to go to market; assigned = on a trip; delivered / due / partial = done
    const ST = {
        wait: ['অপেক্ষমান', 'warn', '#E09A00'],
        trip: ['মার্কেটে আছে', 'info', '#1F5FD6'],
        done: ['ডেলিভারি হয়েছে', 'ok', '#17783F'],
        cancel: ['বাতিল', 'danger', '#B8283F'],
    };
    const stage = (o) => (o.status_key === 'cancelled' ? 'cancel' : o.status_key === 'pending' && !o.trip ? 'wait'
        : ['delivered', 'due', 'partial'].includes(o.status_key) ? 'done' : 'trip');
    const loadScript = (src, ready) => (ready() ? Promise.resolve() : new Promise((ok, no) => {
        const s = document.createElement('script');
        s.src = src; s.onload = ok; s.onerror = no;
        document.head.appendChild(s);
    }));

    H.registerPage(() => {
        const app = document.getElementById('memoApp');
        if (!app) return;
        const orders = JSON.parse(app.dataset.orders || '[]');
        const st = { tab: 'all', sr: '', co: '', q: '', open: null, view: 'list', pick: null };
        let map = null; let layer = null;

        // filter options
        const opt = (sel, vals) => { sel.insertAdjacentHTML('beforeend', vals.map((v) => `<option value="${esc(v)}">${esc(v)}</option>`).join('')); };
        opt(app.querySelector('[data-mm-sr]'), [...new Set(orders.map((o) => o.sr))]);
        opt(app.querySelector('[data-mm-co]'), [...new Set(orders.map((o) => o.company))]);

        const base = () => orders.filter((o) => (!st.sr || o.sr === st.sr) && (!st.co || o.company === st.co)
            && (!st.q || o.retailer.toLowerCase().includes(st.q) || o.code.toLowerCase().includes(st.q) || H.bnDigits(o.code).includes(st.q)));
        const shown = () => base().filter((o) => st.tab === 'all' || stage(o) === st.tab);
        const sum = (a) => a.reduce((x, o) => x + o.sr_total, 0);
        const ocSum = (a) => a.filter((o) => stage(o) !== 'cancel').reduce((x, o) => x + o.oc, 0);
        const badge = (o) => { const s = ST[stage(o)]; return `<span class="mm-st tone-box-${s[1]}">${s[0]}</span>`; };

        function kpis() {
            const live = orders.filter((o) => stage(o) !== 'cancel');
            const wait = orders.filter((o) => stage(o) === 'wait');
            const done = orders.filter((o) => stage(o) === 'done');
            const k = (l, v, s, t) => `<article class="mm-kpi ${t ? `tone-box-${t}` : ''}"><span>${l}</span><b>${v}</b><small>${s}</small></article>`;
            const box = document.getElementById('mmKpis');
            if (!box) return;
            box.innerHTML = k('মেমো', `${H.bnNum(live.length)}টি`, tk(sum(live)))
                + k('অপেক্ষমান', `${H.bnNum(wait.length)}টি`, `${tk(sum(wait))} · মার্কেটে পাঠানো বাকি`, 'warn')
                + k('ডেলিভারি হয়েছে', `${H.bnNum(done.length)}টি`, tk(sum(done)), 'ok')
                + k('SR ওভার/কমিশন (O/C)', sg(ocSum(orders)), 'বেজ দরের তুলনায়');
        }

        function tabs() {
            const b = base();
            document.getElementById('mmTabs').innerHTML = [['all', 'সব', b.length], ...Object.entries(ST).map(([k, v]) => [k, v[0], b.filter((o) => stage(o) === k).length])]
                .map(([k, l, n]) => `<button type="button" class="pd-chip ${st.tab === k ? 'is-on' : ''}" data-tab="${k}">${l} <b>${H.bnNum(n)}</b></button>`).join('');
        }

        function items(o) {
            return o.items.map((i) => `
                <div class="mm-irow"><b>${esc(i.name)}</b><span>${H.bnNum(i.pcs)} পিস</span><span>${H.formatMoney(i.base_rate_pc)}</span>
                    <span class="${i.sr_rate_pc > i.base_rate_pc ? 'tone-ok' : i.sr_rate_pc < i.base_rate_pc ? 'tone-danger' : ''}">${H.formatMoney(i.sr_rate_pc)}</span><b>${tk(i.total)}</b></div>`).join('');
        }

        // waiting → edit / cancel / delete; cancelled → restore / delete; on trip or delivered → locked
        function actions(o) {
            const s = stage(o);
            if (s === 'wait') {
                return `<button type="button" class="mm-cancel mm-plain" data-edit="${o.id}">✏️ বদলান</button>
                    <button type="button" class="mm-cancel" data-cancel="${o.id}">বাতিল</button>
                    <button type="button" class="mm-cancel" data-del="${o.id}">🗑 মুছুন</button>
                    <a class="mm-go" href="${esc(app.dataset.tripsUrl)}">মার্কেটে পাঠান ›</a>`;
            }
            if (s === 'cancel' && !o.trip) {
                return `<button type="button" class="mm-cancel mm-plain" data-restore="${o.id}">↺ আবার চালু</button>
                    <button type="button" class="mm-cancel" data-del="${o.id}">🗑 মুছুন</button>`;
            }
            if (o.is_ready_sale && ['dispatched', 'in_review'].includes(o.trip_status)) {
                return `<button type="button" class="mm-cancel" data-rs-del="${o.id}">🗑 ভুল Ready Sale মুছুন</button>`;
            }
            return '<span class="muted small">🔒 মার্কেটে গেছে, বদলানো যাবে না</span>';
        }

        // ---------------------------------------------------------------- edit modal
        const ed = { o: null, rows: [], cat: [] };
        const edForm = document.getElementById('memoEditForm');
        const edTotal = () => ed.rows.reduce((a, r) => a + r.pcs * r.rate, 0);
        function edRender() {
            document.getElementById('memoEditRows').innerHTML = ed.rows.map((r, i) => `
                <div class="me-row" data-i="${i}">
                    <b>${esc(r.name)}${r.stock !== undefined && r.pcs > r.stock ? `<small class="tone-danger">স্টকে ${H.bnNum(Math.max(0, r.stock))} পিস</small>` : ''}</b>
                    <input type="number" class="pd-in num" min="1" step="1" value="${r.pcs}" data-f="pcs" aria-label="পিস">
                    <input type="number" class="pd-in num" min="0" step="0.01" value="${r.rate}" data-f="rate" aria-label="দর">
                    <b class="r num">${tk(r.pcs * r.rate)}</b>
                    <button type="button" class="icon-btn" data-rm="${i}" aria-label="সরান">✕</button>
                </div>`).join('') || '<p class="muted">কোনো পণ্য নেই। নিচ থেকে যোগ করুন।</p>';
            const have = new Set(ed.rows.map((r) => r.product_id));
            document.getElementById('memoEditAdd').innerHTML = '<option value="">+ পণ্য যোগ করুন</option>'
                + ed.cat.filter((p) => !have.has(p.id)).map((p) => `<option value="${p.id}">${esc(p.name)} · ${H.formatMoney(p.base)}</option>`).join('');
            document.getElementById('memoEditTotal').textContent = `মোট ${tk(edTotal())}`;
        }
        async function edOpen(o) {
            ed.o = o;
            ed.rows = o.items.map((i) => ({ product_id: i.product_id, name: i.name, pcs: i.pcs, rate: i.sr_rate_pc }));
            ed.cat = [];
            document.getElementById('memoEditTitle').textContent = `✏️ ${H.bnDigits(o.code)} · ${o.retailer}`;
            H.formError(edForm, '');
            edRender();
            H.openModal('memoEditModal');
            try {
                ed.cat = (await H.api('GET', H.url(`/partner/orders/${o.id}/catalog`))).products || [];
                const stock = new Map(ed.cat.map((p) => [p.id, p.stock + (o.items.find((i) => i.product_id === p.id)?.pcs || 0)]));
                ed.rows.forEach((r) => { if (stock.has(r.product_id)) r.stock = stock.get(r.product_id); });
                edRender();
            } catch (err) { H.formError(edForm, err.message); }
        }
        if (edForm && !edForm.dataset.bound) {
            edForm.dataset.bound = '1';
            edForm.addEventListener('input', (e) => {
                const row = e.target.closest('[data-i]');
                if (!row) return;
                const r = ed.rows[Number(row.dataset.i)];
                r[e.target.dataset.f] = Number(e.target.value) || 0;
                row.querySelector('.r').textContent = tk(r.pcs * r.rate);
                document.getElementById('memoEditTotal').textContent = `মোট ${tk(edTotal())}`;
            });
            edForm.addEventListener('change', (e) => {
                if (e.target.id !== 'memoEditAdd' || !e.target.value) return;
                const p = ed.cat.find((x) => x.id === Number(e.target.value));
                if (p) ed.rows.push({ product_id: p.id, name: p.name, pcs: 1, rate: p.base, stock: p.stock });
                edRender();
            });
            edForm.addEventListener('click', (e) => {
                const rm = e.target.closest('[data-rm]');
                if (rm) { ed.rows.splice(Number(rm.dataset.rm), 1); edRender(); }
            });
            edForm.addEventListener('submit', async (e) => {
                e.preventDefault();
                if (!ed.rows.length) { H.formError(edForm, 'অন্তত একটি পণ্য রাখুন। পুরো মেমো বাদ দিতে চাইলে বাতিল বা মুছুন ব্যবহার করুন।'); return; }
                const items = ed.rows.map((r) => ({ product_id: r.product_id, pcs: Math.round(r.pcs), total: Math.round(r.pcs * r.rate * 100) / 100 }));
                await H.submitAction(edForm.querySelector('[data-me-save]'), edForm, 'সেভ হচ্ছে…', () => H.api('PUT', H.url(`/partner/orders/${ed.o.id}`), { items }));
            });
        }

        function list() {
            const L = shown();
            document.getElementById('mmList').innerHTML = `
                <div class="mm-row mm-head"><span>মেমো</span><span>দোকান</span><span>SR / কোম্পানি</span><span class="r">পণ্য</span><span class="r">বেজ মোট</span><span class="r">SR মোট</span><span class="r">O/C</span><span>অবস্থা</span><span></span></div>
                ${L.map((o) => {
                    const on = st.open === o.id;
                    return `
                    <div class="mm-item ${on ? 'is-open' : ''}">
                        <div class="mm-row">
                            <span class="mm-c"><b>${esc(H.bnDigits(o.code))}</b><small>${esc(H.bnDigits(new Date(`${o.date}T00:00`).toLocaleDateString('bn-BD', { day: 'numeric', month: 'short' })))} · ${esc(H.bnDigits(o.time))}</small></span>
                            <span class="mm-c"><b>${esc(o.retailer)}</b><small>📍 ${esc(o.retailer_address || '—')}</small></span>
                            <span class="mm-c"><span>${esc(o.sr)}</span><small>${esc(o.company)}</small></span>
                            <span class="r num">${H.bnNum(o.items.length)}</span>
                            <span class="r num muted">${tk(o.base_total)}</span>
                            <b class="r num">${tk(o.sr_total)}</b>
                            <span class="r num ${o.oc > 0 ? 'tone-ok' : o.oc < 0 ? 'tone-danger' : 'muted'}"><b>${sg(o.oc)}</b></span>
                            <span>${badge(o)}</span>
                            <span class="r"><button type="button" class="mm-tog ${on ? 'is-on' : ''}" data-open="${o.id}">${on ? 'লুকান ▴' : 'পণ্য দেখুন ▾'}</button></span>
                        </div>
                        ${on ? `
                        <div class="mm-detail">
                            <div class="mm-irow mm-ihead"><span>পণ্য</span><span>পরিমাণ</span><span>বেজ দর</span><span>SR দর</span><span>মোট</span></div>
                            ${items(o)}
                            <div class="mm-dfoot">
                                <span class="muted">${o.lat !== null ? `GPS ${H.bnDigits(o.lat.toFixed(4))}, ${H.bnDigits(o.lng.toFixed(4))}` : 'দোকানের লোকেশন নেই'}${o.trip ? ` · ট্রিপ ${esc(H.bnDigits(o.trip))}` : ''}</span>
                                ${actions(o)}
                            </div>
                        </div>` : ''}
                    </div>`;
                }).join('') || '<div class="empty-state"><p>এই ফিল্টারে কোনো মেমো নেই।</p></div>'}
                <div class="mm-foot"><span>${H.bnNum(L.length)}টি মেমো · O/C ${sg(ocSum(L))}</span><b>মোট ${tk(sum(L))}</b></div>`;
        }

        // ---------------------------------------------------------------- map view
        function side() {
            const o = orders.find((x) => x.id === st.pick);
            document.getElementById('mmSide').innerHTML = o ? `
                <div class="mm-sh"><span><b>${esc(o.retailer)}</b><small>📍 ${esc(o.retailer_address || '—')}</small></span>${badge(o)}</div>
                <dl class="mm-dl"><dt>মেমো</dt><dd>${esc(H.bnDigits(o.code))}</dd><dt>SR</dt><dd>${esc(o.sr)}</dd><dt>কোম্পানি</dt><dd>${esc(o.company)}</dd><dt>সময়</dt><dd>${esc(H.bnDigits(o.time))}</dd></dl>
                <div class="mm-sitems">${o.items.map((i) => `<div><span>${esc(i.name)} × <b>${H.bnNum(i.pcs)}</b></span><b>${tk(i.total)}</b></div>`).join('')}</div>
                <div class="mm-ssum"><span>মোট</span><b>${tk(o.sr_total)}</b></div>
                <div class="mm-acts">${actions(o)}</div>`
                : '<div class="mm-none"><span>👆</span><b>ম্যাপে পিনে চাপ দিন</b><small>দোকানের মেমো এখানে দেখাবে</small></div>';
        }

        function pins() {
            if (!map) return;
            layer.clearLayers();
            const L = shown().filter((o) => o.lat !== null);
            L.forEach((o, i) => {
                const c = ST[stage(o)][2];
                const on = st.pick === o.id;
                const icon = window.L.divIcon({
                    className: 'mm-pin',
                    html: `<span class="mm-dot ${on ? 'is-on' : ''}" style="background:${c};--c:${c}">${H.bnNum(i + 1)}</span><span class="mm-lab">${esc(o.retailer)}</span>`,
                    iconSize: [0, 0],
                });
                window.L.marker([o.lat, o.lng], { icon, zIndexOffset: on ? 1000 : 0 }).on('click', () => { st.pick = on ? null : o.id; side(); pins(); }).addTo(layer);
            });
            const b = shown();
            document.getElementById('mmLegend').innerHTML = Object.entries(ST).map(([k, v]) => `<span><i style="background:${v[2]}"></i>${v[0]} <b>${H.bnNum(b.filter((o) => stage(o) === k).length)}</b></span>`).join('')
                + (b.length > L.length ? `<span class="muted">${H.bnNum(b.length - L.length)}টি দোকানের লোকেশন নেই</span>` : '');
            return L;
        }

        async function showMap() {
            if (!map) {
                if (!document.querySelector('link[data-leaflet]')) {
                    const l = document.createElement('link');
                    l.rel = 'stylesheet'; l.href = app.dataset.leafletCss; l.dataset.leaflet = '1';
                    document.head.appendChild(l);
                    await new Promise((ok) => { l.onload = l.onerror = ok; });
                }
                await loadScript(app.dataset.leafletJs, () => !!window.L);
                await loadScript(app.dataset.tilesJs, () => !!window.HbMapTiles);
                if (!document.body.contains(app)) return;
                map = window.L.map('mmMap', { zoomControl: false, zoomSnap: 0.5 }).setView([24.28, 88.75], 13);
                window.L.control.zoom({ position: 'topright' }).addTo(map);
                layer = window.L.layerGroup().addTo(map);
                window.HbMapTiles.attach(map, document.getElementById('mmMap'));
            }
            map.invalidateSize();
            const L = pins();
            if (L && L.length) map.fitBounds(L.map((o) => [o.lat, o.lng]), { padding: [40, 40], maxZoom: 16, animate: false });
            side();
        }

        // total ordered qty per product over the listed memos (cancelled excluded) — the van loading list
        let sumRows = []; let sumTitle = '';
        const qtyTxt = (i) => (i.qty_per_unit > 1 ? `${Math.floor(i.pcs / i.qty_per_unit)} ${i.unit_type} ${i.pcs % i.qty_per_unit} pcs` : `${i.pcs} pcs`);
        function summary() {
            const by = new Map();
            const list = shown().filter((o) => stage(o) !== 'cancel');
            list.forEach((o) => o.items.forEach((i) => {
                const r = by.get(i.product_id) || { ...i, pcs: 0 };
                r.pcs += i.pcs;
                by.set(i.product_id, r);
            }));
            sumRows = [...by.values()].sort((a, b) => a.name.localeCompare(b.name));
            const f = app.querySelector('[name=from]').value; const t = app.querySelector('[name=to]').value;
            sumTitle = `ভ্যানে তোলার সামারি · ${f === t ? f : `${f} → ${t}`}`;
            const img = (i) => (i.image ? `<img src="${esc(i.image)}" alt="" style="width:100%;height:100%;object-fit:cover">` : esc(i.code || ''));
            const tp = sumRows.reduce((a, i) => a + i.pcs, 0);
            document.getElementById('memoSummarySub').textContent = `${H.bnNum(list.length)}টি মেমো · ${H.bnNum(sumRows.length)}টি পণ্য · মোট ${H.bnNum(tp)} পিস`;
            const td = 'padding:3px 8px;border-bottom:1px solid var(--border)';
            document.getElementById('memoSummaryRows').innerHTML = sumRows.length ? `
                <table style="width:100%;border-collapse:collapse;font-size:13px;line-height:1.2">
                    <thead><tr style="text-align:left;color:var(--text-muted,#667)"><th style="${td};width:28px">#</th><th style="${td};width:34px"></th><th style="${td}">পণ্য</th><th style="${td};text-align:right">পিস</th><th style="${td};text-align:right">ইউনিট</th></tr></thead>
                    <tbody>${sumRows.map((i, n) => `<tr>
                        <td style="${td}">${H.bnNum(n + 1)}</td>
                        <td style="${td}"><div style="width:28px;height:28px;border-radius:6px;overflow:hidden;display:grid;place-items:center;font-size:10px;font-weight:700;background:${esc(i.tint || '#eff6ff')}">${img(i)}</div></td>
                        <td style="${td}">${esc(i.name)}</td>
                        <td style="${td};text-align:right"><b>${H.bnNum(i.pcs)}</b></td>
                        <td style="${td};text-align:right">${i.qty_per_unit > 1 ? esc(H.bnDigits(qtyTxt(i))) : '—'}</td></tr>`).join('')}</tbody>
                    <tfoot><tr><td style="${td}" colspan="3"><b>মোট</b></td><td style="${td};text-align:right"><b>${H.bnNum(tp)}</b></td><td style="${td}"></td></tr></tfoot>
                </table>` : '<p>কোনো মেমো নেই।</p>';
            H.openModal('memoSummaryModal');
        }

        // draw the same table on a canvas and save it as a PNG
        async function summaryPng(btn) {
            if (!sumRows.length) return;
            btn.disabled = true;
            try {
            const imgs = await Promise.all(sumRows.map((i) => new Promise((ok) => {
                if (!i.image) return ok(null);
                const im = new Image(); im.crossOrigin = 'anonymous'; im.onload = () => ok(im); im.onerror = () => ok(null); im.src = i.image;
            })));
            const W = 720; const RH = 44; const top = 70; const Hh = top + RH * (sumRows.length + 2) + 16;
            const sc = 2; const cv = document.createElement('canvas'); cv.width = W * sc; cv.height = Hh * sc;
            const g = cv.getContext('2d'); g.scale(sc, sc);
            const ff = 'system-ui, "Noto Sans Bengali", "Segoe UI", sans-serif';
            g.fillStyle = '#fff'; g.fillRect(0, 0, W, Hh);
            g.fillStyle = '#111'; g.font = `bold 18px ${ff}`; g.fillText(sumTitle, 16, 30);
            g.fillStyle = '#667'; g.font = `13px ${ff}`; g.fillText(document.getElementById('memoSummarySub').textContent, 16, 52);
            const line = (y) => { g.strokeStyle = '#e3e6ec'; g.beginPath(); g.moveTo(16, y); g.lineTo(W - 16, y); g.stroke(); };
            g.font = `bold 13px ${ff}`; g.fillStyle = '#667';
            g.fillText('#', 20, top + 28); g.fillText('পণ্য', 110, top + 28); g.textAlign = 'right'; g.fillText('পিস', 560, top + 28); g.fillText('ইউনিট', W - 20, top + 28); g.textAlign = 'left';
            line(top + RH - 2);
            sumRows.forEach((i, n) => {
                const y = top + RH * (n + 1);
                g.fillStyle = '#111'; g.font = `13px ${ff}`; g.fillText(String(n + 1), 20, y + 28);
                if (imgs[n]) { g.save(); g.beginPath(); rr(g, 48, y + 4, 36, 36, 6); g.clip(); g.drawImage(imgs[n], 48, y + 4, 36, 36); g.restore(); }
                else { g.fillStyle = i.tint || '#eff6ff'; g.beginPath(); rr(g, 48, y + 4, 36, 36, 6); g.fill(); g.fillStyle = '#334'; g.font = `bold 11px ${ff}`; g.textAlign = 'center'; g.fillText(i.code || '', 66, y + 27); g.textAlign = 'left'; }
                g.fillStyle = '#111'; g.font = `13px ${ff}`; g.fillText(i.name, 110, y + 28, 340);
                g.textAlign = 'right'; g.font = `bold 14px ${ff}`; g.fillText(String(i.pcs), 560, y + 28);
                g.font = `12px ${ff}`; g.fillText(i.qty_per_unit > 1 ? qtyTxt(i) : '—', W - 20, y + 28); g.textAlign = 'left';
                line(y + RH - 2);
            });
            const y = top + RH * (sumRows.length + 1);
            g.fillStyle = '#111'; g.font = `bold 14px ${ff}`; g.fillText('মোট', 110, y + 28); g.textAlign = 'right'; g.fillText(String(sumRows.reduce((a, i) => a + i.pcs, 0)), 560, y + 28);
            const blob = await new Promise((ok) => cv.toBlob(ok, 'image/png'));
            const a = document.createElement('a');
            a.href = URL.createObjectURL(blob); a.download = `van-summary-${app.querySelector('[name=from]').value}.png`;
            document.body.appendChild(a); a.click(); a.remove();
            setTimeout(() => URL.revokeObjectURL(a.href), 4000);
            } catch (err) { H.showToast('ছবি তৈরি হয়নি। আবার চেষ্টা করুন।'); } finally { btn.disabled = false; }
        }
        const rr = (g, x, y, w, h, r) => { g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); };
        document.querySelector('[data-mm-png]')?.addEventListener('click', (e) => summaryPng(e.currentTarget));

        function render() {
            kpis(); tabs();
            if (st.view === 'list') list(); else { pins(); side(); }
        }

        app.addEventListener('input', (e) => {
            if (e.target.matches('[data-mm-q]')) { st.q = e.target.value.trim().toLowerCase(); render(); }
        });
        app.addEventListener('change', (e) => {
            if (e.target.matches('[data-mm-sr]')) { st.sr = e.target.value; render(); }
            if (e.target.matches('[data-mm-co]')) { st.co = e.target.value; render(); }
        });
        app.addEventListener('click', async (e) => {
            if (e.target.closest('[data-mm-summary]')) { summary(); return; }
            const t = e.target.closest('[data-tab]');
            if (t) { st.tab = t.dataset.tab; render(); return; }
            const v = e.target.closest('[data-view]');
            if (v) {
                st.view = v.dataset.view;
                app.querySelectorAll('[data-view]').forEach((b) => b.classList.toggle('is-on', b === v));
                document.getElementById('mmList').hidden = st.view !== 'list';
                document.getElementById('mmMapWrap').hidden = st.view !== 'map';
                if (st.view === 'map') showMap().catch(() => H.showToast('ম্যাপ লোড হয়নি। পেজ রিলোড করুন।'));
                else list();
                return;
            }
            const op = e.target.closest('[data-open]');
            if (op) { st.open = st.open === Number(op.dataset.open) ? null : Number(op.dataset.open); list(); return; }
            const c = e.target.closest('[data-cancel]');
            if (c) {
                if (!window.confirm('এই মেমো বাতিল করবেন? SR-এর এই অর্ডার আর মার্কেটে যাবে না।')) return;
                await H.submitAction(c, null, 'বাতিল হচ্ছে…', () => H.api('POST', H.url(`/partner/orders/${c.dataset.cancel}/cancel`)));
                return;
            }
            const edb = e.target.closest('[data-edit]');
            if (edb) { const o = orders.find((x) => x.id === Number(edb.dataset.edit)); if (o) edOpen(o); return; }
            const rs = e.target.closest('[data-restore]');
            if (rs) {
                if (!window.confirm('এই মেমো আবার অপেক্ষমান করবেন? এটা আবার মার্কেটে পাঠানো যাবে।')) return;
                await H.submitAction(rs, null, 'চালু হচ্ছে…', () => H.api('POST', H.url(`/partner/orders/${rs.dataset.restore}/restore`)));
                return;
            }
            const rsd = e.target.closest('[data-rs-del]');
            if (rsd) {
                if (!window.confirm('ডেলিভারি ম্যানের এই Ready Sale মুছবেন? মাল ভ্যানে ফেরত যাবে। হিসাব জমা দেওয়া থাকলে সেটা ডেলিভারি ম্যানের কাছে আবার জমা দেওয়ার জন্য ফেরত যাবে।')) return;
                await H.submitAction(rsd, null, 'মুছছে…', () => H.api('DELETE', H.url(`/partner/orders/${rsd.dataset.rsDel}/ready-sale`)));
                return;
            }
            const d = e.target.closest('[data-del]');
            if (d) {
                if (!window.confirm('এই মেমো একেবারে মুছে ফেলবেন? মুছলে আর ফেরত আনা যাবে না।')) return;
                await H.submitAction(d, null, 'মুছছে…', () => H.api('DELETE', H.url(`/partner/orders/${d.dataset.del}`)));
            }
        });

        render();
    });
})();
