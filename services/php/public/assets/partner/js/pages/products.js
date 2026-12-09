(() => {
    'use strict';
    const H = window.HappyPartner;
    const esc = H.escapeHtml;
    const PALETTE = ['#1F5FD6', '#F57C00', '#0F8A5F', '#7A3FD1', '#C2325E', '#E59A12'];
    const color = (s) => PALETTE[[...String(s || '')].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7) % PALETTE.length];
    const tk = (n) => H.formatMoney(Number(n) || 0);

    // Products page: list with search + company filter, চালু/বন্ধ switch, add / edit drawer
    H.registerPage(() => {
        const app = document.getElementById('productsApp');
        if (!app || !document.getElementById('pdRows')) return;
        const products = JSON.parse(app.dataset.products || '[]');
        const companies = JSON.parse(app.dataset.companies || '[]');
        const categories = JSON.parse(app.dataset.categories || '[]');
        const units = JSON.parse(app.dataset.units || '[]');
        const st = { co: 'all', q: '' };
        let f = null; // drawer form state

        function chips() {
            document.getElementById('pdChips').innerHTML = [{ id: 'all', name: 'সব' }, ...companies]
                .map((c) => `<button type="button" class="pd-chip ${String(st.co) === String(c.id) ? 'is-on' : ''}" data-co="${c.id}">${esc(c.name)}</button>`).join('');
        }

        function rows() {
            const q = st.q.trim().toLowerCase();
            const list = products.filter((p) => (st.co === 'all' || String(p.company_id) === String(st.co))
                && (!q || p.name.toLowerCase().includes(q) || String(p.sku || '').toLowerCase().includes(q)));
            document.getElementById('pdRows').innerHTML = list.map((p) => {
                const off = p.status_key === 'inactive';
                const profit = p.dealer_price_pc - p.company_price_pc;
                const gain = p.company_price_pc > 0 && p.dealer_price_pc > 0;
                return `
                <div class="pd-row ${off ? 'is-off' : ''}" data-id="${p.id}">
                    <img class="pd-pic" src="${H.productImg(p)}" alt="">
                    <span class="pd-name"><b>${esc(p.name)}</b>
                        <span><b style="color:${color(p.company)}">${esc(p.company || '')}</b> · ${H.bnNum(p.qty_per_unit)} পিস/${esc(H.bnUnit(p.unit_type))}${p.sku ? ` · ${esc(p.sku)}` : ''}</span></span>
                    <span class="num">${p.company_price_pc > 0 ? tk(p.company_price_pc) : '—'}</span>
                    <span class="num">${p.dealer_price_pc > 0 ? tk(p.dealer_price_pc) : '—'}</span>
                    <span class="num muted">${p.mrp ? tk(p.mrp) : '—'}</span>
                    <span class="num pd-profit">${gain ? `${profit < 0 ? '−' : '+'}${tk(Math.abs(profit))}` : '—'}</span>
                    <span class="pd-act">
                        <button type="button" class="pd-tog ${off ? '' : 'is-on'}" data-tog>${off ? 'বন্ধ' : 'চালু'}</button>
                        <button type="button" class="pd-edit" data-edit aria-label="পণ্য বদলান" title="বদলান">✏️</button>
                        <a class="pd-more" href="${H.url(`/partner/stock?product=${p.id}`)}">বিস্তারিত ›</a>
                    </span>
                </div>`;
            }).join('') || '<div class="empty-state"><p>কোনো পণ্য পাওয়া যায়নি।</p></div>';
        }

        // ------------------------------------------------------------- drawer
        function open(p) {
            f = p ? {
                id: p.id, name: p.name, co: p.company_id, cat: p.category_id, unit: p.unit_type, per: String(p.qty_per_unit),
                buy: p.company_price_pc || 0, mode: p.price_mode, margin: String(p.dealer_margin ?? ''), sell: p.sell_price_unit ? String(p.sell_price_unit) : '',
                mrp: p.mrp ? String(p.mrp) : '', locked: p.has_lots, status: p.status_key === 'inactive' ? 'inactive' : 'active',
            } : { id: 0, name: '', co: companies[0]?.id, cat: categories[0]?.id, unit: 'Carton', per: '12', buy: 0, mode: 'margin', margin: '', sell: '', mrp: '', locked: false, status: 'active' };
            drawer();
            app.querySelector('[data-f="name"]')?.focus();
            if (f.id) loadHistory(f);
        }

        async function loadHistory(form) {
            try {
                form.history = (await H.api('GET', H.url(`/partner/products/${form.id}/history`))).history;
                if (f === form) app.querySelector('[data-history]').innerHTML = historyHtml();
            } catch (err) { /* history is optional */ }
        }
        const historyHtml = () => !f.history?.length ? '' : `<details><summary>পরিবর্তনের ইতিহাস (${H.bnNum(f.history.length)})</summary>${f.history.map((h) =>
            `<p class="pd-bhint"><b>${esc(H.bnDigits(h.at.slice(0, 16)))}</b><br>${h.changes.map((c) => `${esc(c.label)}: ${esc(c.old || '—')} → ${esc(c.new || '—')}`).join('<br>')}</p>`).join('')}</details>`;

        function profitText() {
            if (f.mode === 'price') {
                const s = Number(f.sell) / Math.max(1, Number(f.per));
                const buy = Number(f.buy);
                if (!(s > 0)) return [`প্রতি ${H.bnUnit(f.unit)} বিক্রি দর লিখুন — মার্জিন নিজে হিসাব হবে`, 'neutral'];
                if (!(buy > 0)) return [`প্রতি পিস বিক্রি ${tk(s)} · লট এলে মার্জিন হিসাব হবে`, 'ok'];
                const pct = Math.round((s / buy - 1) * 10000) / 100;
                return [`কেনা ${tk(buy)} · বিক্রি ${tk(s)} · মার্জিন ${H.bnNum(pct)}%${pct < 0 ? ' (লোকসান!)' : ''}`, pct < 0 ? 'neutral' : 'ok'];
            }
            const m = Number(f.margin); const b = Number(f.buy);
            if (f.margin === '' || !(m >= 0)) return ['মার্জিন % লিখুন — লট এলে কেনা দর + মার্জিন = বিক্রি দর', 'neutral'];
            if (!(b > 0)) return [`লট এলে বিক্রি দর = কেনা দর + ${H.bnNum(m)}% (যেমন কেনা ১০০ → বিক্রি ${tk(100 * (1 + m / 100))})`, 'ok'];
            const s = Math.round(b * (1 + m / 100) * 100) / 100;
            return [`কেনা ${tk(b)} + ${H.bnNum(m)}% = বিক্রি ${tk(s)} · প্রতি পিসে লাভ ${tk(s - b)}`, 'ok'];
        }
        const priceOk = (x, mode) => mode === 'price' ? Number(x.sell) > 0 : x.margin !== '' && Number(x.margin) >= 0 && Number(x.margin) <= 999;
        const ready = () => f.name.trim() && priceOk(f, f.mode);

        function drawer() {
            const box = document.getElementById('pdDrawer');
            if (!f) { box.innerHTML = ''; return; }
            const [pt, tone] = profitText();
            box.innerHTML = `
            <div class="stl-drawer">
                <button type="button" class="stl-scrim" data-close aria-label="বন্ধ করুন"></button>
                <form class="stl-drawer-panel pd-form" role="dialog" aria-label="${f.id ? 'পণ্য বদলান' : 'নতুন পণ্য যোগ'}" novalidate>
                    <div class="pd-dhead"><b>${f.id ? 'পণ্য বদলান' : 'নতুন পণ্য যোগ'}</b><button type="button" class="icon-btn" data-close aria-label="বন্ধ করুন">×</button></div>
                    <div class="pd-dbody">
                        <label class="pd-lb">পণ্যের নাম<input class="pd-in" data-f="name" value="${esc(f.name)}" placeholder="যেমন সয়াবিন তেল 1 লি." maxlength="150"></label>
                        <div class="pd-lb">কোম্পানি<div class="pd-chips">${companies.map((c) => `<button type="button" class="pd-chip ${String(f.co) === String(c.id) ? 'is-on' : ''}" data-pick-co="${c.id}" ${f.locked && String(f.co) !== String(c.id) ? 'disabled' : ''}>${esc(c.name)}</button>`).join('')}</div></div>
                        <div class="pd-grid">
                            <label class="pd-lb">ইউনিট<select class="pd-in" data-f="unit">${units.map((u) => `<option value="${esc(u)}" ${u === f.unit ? 'selected' : ''}>${esc(H.bnUnit(u))}</option>`).join('')}</select></label>
                            <label class="pd-lb">${esc(H.bnUnit(f.unit))}-এ কত পিস<input class="pd-in" type="number" min="1" data-f="per" value="${esc(f.per)}" ${f.locked ? 'disabled' : ''}></label>
                            <label class="pd-lb">দরের ধরন<select class="pd-in" data-f="mode"><option value="margin">মার্জিন (%)</option><option value="price" ${f.mode === 'price' ? 'selected' : ''}>টাকা (বিক্রি দর)</option></select></label>
                            ${f.mode === 'price'
        ? `<label class="pd-lb">বিক্রি দর (প্রতি ${esc(H.bnUnit(f.unit))})<input class="pd-in" type="number" min="0" step="0.01" data-f="sell" value="${esc(f.sell)}" placeholder="৳"></label>`
        : `<label class="pd-lb">মার্জিন (%)<input class="pd-in" type="number" min="0" max="999" step="0.01" data-f="margin" value="${esc(f.margin)}" placeholder="যেমন 5"></label>`}
                            <label class="pd-lb">MRP<input class="pd-in" type="number" min="0" step="0.01" data-f="mrp" value="${esc(f.mrp)}" placeholder="৳"></label>
                            <label class="pd-lb">ক্যাটাগরি<select class="pd-in" data-f="cat">${categories.map((c) => `<option value="${c.id}" ${String(c.id) === String(f.cat) ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select></label>
                            <label class="pd-lb">ছবি (ঐচ্ছিক)<input class="pd-in pd-file" type="file" accept="image/jpeg,image/png,image/webp" name="image"></label>
                        </div>
                        <div class="pd-profit-box tone-box-${tone}" data-profit>${esc(pt)}</div>
                        <div class="modal-error" data-form-error hidden></div>
                        <div data-history>${historyHtml()}</div>
                        ${f.id ? '<button type="button" class="pd-del" data-del>এই পণ্য মুছুন</button>' : ''}
                    </div>
                    <div class="pd-dfoot"><button type="submit" class="pd-save" data-save ${ready() ? '' : 'disabled'}>${ready() ? 'পণ্য সেভ করুন' : 'নাম আর দর/মার্জিন লিখুন'}</button></div>
                </form>
            </div>`;
        }

        function refreshForm() {
            const [pt, tone] = profitText();
            const box = app.querySelector('[data-profit]');
            box.textContent = pt;
            box.className = `pd-profit-box tone-box-${tone}`;
            const save = app.querySelector('[data-save]');
            save.disabled = !ready();
            save.textContent = ready() ? 'পণ্য সেভ করুন' : 'নাম আর দর/মার্জিন লিখুন';
        }

        function upsert(p) {
            const i = products.findIndex((x) => x.id === p.id);
            if (i >= 0) products[i] = p; else products.unshift(p);
            rows();
        }

        app.addEventListener('input', (e) => {
            if (e.target.matches('[data-pd-q]')) { st.q = e.target.value; rows(); return; }
            const k = e.target.dataset.f;
            if (!f || !k) return;
            f[k] = e.target.value;
            if (k === 'unit' || k === 'mode') { drawer(); return; }
            refreshForm();
        });
        app.addEventListener('change', (e) => {
            const k = e.target.dataset.f;
            if (f && (k === 'unit' || k === 'mode')) { f[k] = e.target.value; drawer(); }
            if (f && e.target.matches('input[name="image"]')) f.img = e.target.files[0] || null;
        });

        app.addEventListener('click', async (e) => {
            const co = e.target.closest('[data-co]');
            if (co) { st.co = co.dataset.co; chips(); rows(); return; }
            const row = e.target.closest('[data-id]');
            if (row && e.target.closest('[data-edit]')) { open(products.find((p) => String(p.id) === row.dataset.id)); return; }
            if (row && e.target.closest('[data-tog]')) {
                const btn = e.target.closest('[data-tog]');
                try {
                    const res = await H.withButtonLoading(btn, '…', () => H.api('POST', H.url(`/partner/products/${row.dataset.id}/toggle`)));
                    upsert(res.product);
                    H.showToast(res.message);
                } catch (err) { H.showToast(err.message); }
                return;
            }
            if (e.target.closest('[data-close]')) { f = null; drawer(); return; }
            const pc = e.target.closest('[data-pick-co]');
            if (pc && f) { f.co = pc.dataset.pickCo; app.querySelectorAll('[data-pick-co]').forEach((b) => b.classList.toggle('is-on', b === pc)); return; }
            if (e.target.closest('[data-del]') && f) {
                if (!window.confirm(`“${f.name}” মুছবেন? স্টক বা খোলা অর্ডার থাকলে মোছা যাবে না — তখন বন্ধ করুন।`)) return;
                try {
                    const res = await H.api('DELETE', H.url(`/partner/products/${f.id}`));
                    const i = products.findIndex((x) => x.id === f.id);
                    if (i >= 0) products.splice(i, 1);
                    f = null;
                    drawer();
                    rows();
                    H.showToast(res.message);
                } catch (err) { H.showToast(err.message); }
            }
        });

        app.addEventListener('submit', async (e) => {
            const form = e.target.closest('.pd-form');
            if (!form || !f) return;
            e.preventDefault();
            if (!ready()) return;
            const fd = new FormData();
            fd.append('name', f.name.trim());
            fd.append('company_id', f.co);
            fd.append('category_id', f.cat);
            fd.append('unit_type', f.unit);
            fd.append('quantity_per_unit', f.per);
            fd.append('price_mode', f.mode);
            fd.append(f.mode === 'price' ? 'sell_price_unit' : 'margin', f.mode === 'price' ? f.sell : f.margin);
            fd.append('mrp', f.mrp);
            if (f.id) fd.append('status', f.status);
            if (f.img) fd.append('image', f.img);
            H.formError(form, '');
            try {
                const res = await H.withButtonLoading(form.querySelector('[data-save]'), 'সেভ হচ্ছে…',
                    () => H.api('POST', H.url(f.id ? `/partner/products/${f.id}` : '/partner/products'), fd));
                upsert(res.product);
                f = null;
                drawer();
                H.showToast(res.message);
            } catch (err) { H.formError(form, err.message); }
        });

        // ------------------------------------------------------- bulk add
        // One company + category for the batch; rows typed or pasted from Excel (name, unit, pcs, buy, sell, MRP, barcode).
        const cols = () => ['name', 'cat', 'unit', 'per', bk.mode === 'price' ? 'sell' : 'margin', 'mrp'];
        const blank = () => ({ name: '', cat: String(bk?.rows.at(-1)?.cat || categories[0]?.id || ''), unit: 'Carton', per: '12', margin: '', sell: '', mrp: '', img: null, url: '', src: '' });
        let bk = null;
        const unitOf = (v) => {
            const t = String(v || '').trim().toLowerCase();
            return units.find((u) => u.toLowerCase() === t || String(H.bnUnit(u)).toLowerCase() === t) || null;
        };
        const catOf = (v) => {
            const t = String(v || '').trim().toLowerCase();
            const c = categories.find((x) => x.name.toLowerCase() === t);
            return c ? String(c.id) : null;
        };
        const touched = (x) => x.name.trim() || x.margin || x.sell || x.mrp || x.src;
        const thumb = (x) => x.src ? `<img src="${esc(x.src)}" alt="">` : '＋';

        // CSV: quoted fields allowed; columns found by header name, in any order.
        function parseCsv(text) {
            const out = [[]]; let v = ''; let q = false;
            for (let i = 0; i < text.length; i++) {
                const c = text[i];
                if (q) {
                    if (c !== '"') v += c; else if (text[i + 1] === '"') { v += '"'; i++; } else q = false;
                } else if (c === '"') q = true;
                else if (c === ',') { out.at(-1).push(v); v = ''; }
                else if (c === '\n') { out.at(-1).push(v); v = ''; out.push([]); }
                else if (c !== '\r') v += c;
            }
            out.at(-1).push(v);
            return out.filter((r) => r.some((x) => x.trim()));
        }
        const HEADS = {
            name: /name|নাম/i, url: /image|photo|ছবি/i, cat: /categor|ক্যাটাগরি/i, unit: /box type|unit type|^unit$|ইউনিট/i,
            per: /pcs|pieces? per|piece\s*\/\s*unit|পিস/i, margin: /margin|commission|মার্জিন|কমিশন/i, sell: /sell|বিক্রি/i, mrp: /mrp/i,
        };
        async function loadCsv(file) {
            const [head, ...lines] = parseCsv((await file.text()).replace(/^\uFEFF/, ''));
            const at = {};
            Object.entries(HEADS).forEach(([k, re]) => { at[k] = (head || []).findIndex((h) => re.test(h.trim())); });
            if (at.name < 0 || !lines.length) { H.showToast('ফাইলে "Name" কলাম বা কোনো পণ্য পাওয়া যায়নি'); return; }
            const keep = bk.rows.filter(touched);
            const base = blank();
            bk.rows = keep.concat(lines.map((line) => {
                const get = (k) => String(at[k] >= 0 ? line[at[k]] || '' : '').trim();
                const num = (k) => get(k).replace(/[^\d.]/g, '');
                const url = /^https?:\/\//i.test(get('url')) ? get('url') : '';
                return {
                    name: get('name'), cat: catOf(get('cat')) || base.cat, unit: unitOf(get('unit')) || 'Piece',
                    per: num('per') || '1', margin: num('margin'), sell: num('sell'), mrp: num('mrp'), img: null, url, src: url,
                };
            }));
            if (at.sell >= 0 && at.margin < 0) bk.mode = 'price';
            else if (at.margin >= 0 && at.sell < 0) bk.mode = 'margin';
            bulk();
            H.showToast(`${H.bnNum(lines.length)}টি পণ্য ফাইল থেকে এসেছে — দেখে সেভ করুন`);
        }
        app.addEventListener('change', (e) => {
            if (!bk) return;
            const el = e.target;
            if (el.matches('[data-bmode]')) { bk.mode = el.value; bulk(); return; }
            if (el.matches('[data-bcsv]') && el.files[0]) { loadCsv(el.files[0]); return; }
            if (el.matches('[data-bcat]') && el.value) {
                bk.rows.forEach((x) => { x.cat = el.value; });
                app.querySelectorAll('[data-b="cat"]').forEach((s) => { s.value = el.value; });
                return;
            }
            if (el.matches('[data-bimg]') && el.files[0]) {
                const x = bk.rows[Number(el.dataset.bimg)];
                x.img = el.files[0];
                x.src = URL.createObjectURL(x.img);
                el.previousElementSibling.innerHTML = thumb(x);
                bulkFoot();
            }
        });
        const filled = () => bk.rows.filter(touched);
        const rowOk = (x) => x.name.trim() && priceOk(x, bk.mode) && Number(x.per) >= 1;

        function bulkFoot() {
            const btn = app.querySelector('[data-bsave]');
            if (!btn) return;
            const list = filled();
            const bad = list.filter((x) => !rowOk(x)).length;
            btn.disabled = list.length === 0 || bad > 0;
            btn.textContent = list.length === 0 ? 'পণ্যের তথ্য লিখুন'
                : bad ? `${H.bnNum(bad)}টি সারিতে নাম / দর বাকি` : `${H.bnNum(list.length)}টি পণ্য সেভ করুন`;
            app.querySelectorAll('[data-brow]').forEach((el) => {
                const x = bk.rows[Number(el.dataset.brow)];
                el.classList.toggle('is-bad', !!x && !!touched(x) && !rowOk(x));
            });
        }

        function bulk() {
            const box = document.getElementById('pdDrawer');
            if (!bk) { box.innerHTML = ''; return; }
            const cell = (i, k, x, attrs = '') => `<input class="pd-in" data-b="${k}" data-i="${i}" value="${esc(x[k])}" ${attrs}>`;
            box.innerHTML = `
            <div class="stl-drawer">
                <button type="button" class="stl-scrim" data-bclose aria-label="বন্ধ করুন"></button>
                <form class="stl-drawer-panel pd-form pd-bulk" role="dialog" aria-label="একসাথে অনেক পণ্য যোগ" novalidate>
                    <div class="pd-dhead"><b>একসাথে অনেক পণ্য যোগ</b><button type="button" class="icon-btn" data-bclose aria-label="বন্ধ করুন">×</button></div>
                    <div class="pd-dbody">
                        <div class="pd-lb">কোম্পানি<div class="pd-chips">${companies.map((c) => `<button type="button" class="pd-chip ${String(bk.co) === String(c.id) ? 'is-on' : ''}" data-bco="${c.id}">${esc(c.name)}</button>`).join('')}</div></div>
                        <div class="pd-btools">
                            <select class="pd-in" data-bmode><option value="margin">মার্জিন (%) দিয়ে</option><option value="price" ${bk.mode === 'price' ? 'selected' : ''}>টাকা (বিক্রি দর) দিয়ে</option></select>
                            <label class="btn btn-secondary">📄 CSV ফাইল আপলোড<input type="file" accept=".csv,text/csv" data-bcsv hidden></label>
                            <select class="pd-in" data-bcat><option value="">সব সারির ক্যাটাগরি…</option>${categories.map((c) => `<option value="${c.id}">${esc(c.name)}</option>`).join('')}</select>
                        </div>
                        <p class="pd-bhint">CSV কলাম: Name · Image URL · Category · Unit Type · Pcs / Box · Margin অথবা Selling Price<br>💡 Excel থেকে কপি করে প্রথম ঘরে পেস্ট করুন — কলাম ক্রম: নাম · ক্যাটাগরি · ইউনিট · পিস · ${bk.mode === 'price' ? 'বিক্রি দর/ইউনিট' : 'মার্জিন %'} · MRP</p>
                        <div class="pd-bgrid">
                            <div class="pd-brow pd-bhead"><span>#</span><span>ছবি</span><span>পণ্যের নাম</span><span>ক্যাটাগরি</span><span>ইউনিট</span><span>পিস</span><span>${bk.mode === 'price' ? 'বিক্রি/ইউনিট' : 'মার্জিন %'}</span><span>MRP</span><span></span></div>
                            ${bk.rows.map((x, i) => `
                            <div class="pd-brow" data-brow="${i}">
                                <span class="muted">${H.bnNum(i + 1)}</span>
                                <label class="pd-bimg" title="ছবি দিন"><span>${thumb(x)}</span><input type="file" accept="image/jpeg,image/png,image/webp" data-bimg="${i}" hidden></label>
                                ${cell(i, 'name', x, 'maxlength="150" placeholder="নাম"')}
                                <select class="pd-in" data-b="cat" data-i="${i}">${categories.map((c) => `<option value="${c.id}" ${String(c.id) === String(x.cat) ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select>
                                <select class="pd-in" data-b="unit" data-i="${i}">${units.map((u) => `<option value="${esc(u)}" ${u === x.unit ? 'selected' : ''}>${esc(H.bnUnit(u))}</option>`).join('')}</select>
                                ${cell(i, 'per', x, 'type="number" min="1"')}
                                ${bk.mode === 'price' ? cell(i, 'sell', x, 'type="number" min="0" step="0.01" placeholder="৳"') : cell(i, 'margin', x, 'type="number" min="0" max="999" step="0.01" placeholder="%"')}
                                ${cell(i, 'mrp', x, 'type="number" min="0" step="0.01" placeholder="৳"')}
                                <button type="button" class="pd-bdel" data-bdel="${i}" aria-label="সারি মুছুন">×</button>
                            </div>`).join('')}
                        </div>
                        <button type="button" class="pd-badd" data-badd>+ আরও ৫টি সারি</button>
                        <div class="modal-error" data-form-error hidden></div>
                    </div>
                    <div class="pd-dfoot"><button type="submit" class="pd-save" data-bsave disabled></button></div>
                </form>
            </div>`;
            bulkFoot();
        }

        function openBulk() {
            f = null;
            bk = { co: st.co !== 'all' ? st.co : companies[0]?.id, mode: 'margin', rows: [] };
            bk.rows = Array.from({ length: 5 }, blank);
            bulk();
            app.querySelector('[data-b="name"]')?.focus();
        }

        app.addEventListener('paste', (e) => {
            const el = e.target.closest('[data-b]');
            if (!bk || !el) return;
            const text = (e.clipboardData || window.clipboardData).getData('text');
            if (!/[\t\n]/.test(text.trim())) return;
            e.preventDefault();
            const lines = text.replace(/\r/g, '').split('\n').filter((l) => l.trim());
            const r0 = Number(el.dataset.i); const c0 = cols().indexOf(el.dataset.b);
            lines.forEach((line, li) => {
                const ri = r0 + li;
                while (bk.rows.length <= ri) bk.rows.push(blank());
                line.split('\t').forEach((v, ci) => {
                    const k = cols()[c0 + ci];
                    if (!k) return;
                    v = v.trim();
                    if (k === 'cat') { bk.rows[ri].cat = catOf(v) || bk.rows[ri].cat; return; }
                    if (k === 'unit') { bk.rows[ri].unit = unitOf(v) || bk.rows[ri].unit; return; }
                    if (['per', 'margin', 'sell', 'mrp'].includes(k)) v = v.replace(/[^\d.]/g, '');
                    bk.rows[ri][k] = v;
                });
            });
            bulk();
            H.showToast(`${H.bnNum(lines.length)}টি সারি পেস্ট হয়েছে`);
        });
        app.addEventListener('input', (e) => {
            const el = e.target.closest('[data-b]');
            if (!bk || !el) return;
            bk.rows[Number(el.dataset.i)][el.dataset.b] = el.value;
            bulkFoot();
        });
        app.addEventListener('click', (e) => {
            if (!bk) return;
            if (e.target.closest('[data-bclose]')) { bk = null; bulk(); return; }
            const co = e.target.closest('[data-bco]');
            if (co) { bk.co = co.dataset.bco; app.querySelectorAll('[data-bco]').forEach((b) => b.classList.toggle('is-on', b === co)); return; }
            if (e.target.closest('[data-badd]')) { for (let k = 0; k < 5; k++) bk.rows.push(blank()); bulk(); return; }
            const del = e.target.closest('[data-bdel]');
            if (del) { bk.rows.splice(Number(del.dataset.bdel), 1); if (!bk.rows.length) bk.rows.push(blank()); bulk(); }
        });
        app.addEventListener('submit', async (e) => {
            const form = e.target.closest('.pd-bulk');
            if (!form || !bk) return;
            e.preventDefault();
            const list = filled();
            if (!list.length || list.some((x) => !rowOk(x))) return;
            H.formError(form, '');
            try {
                const res = await H.withButtonLoading(form.querySelector('[data-bsave]'), 'সেভ হচ্ছে…', () => H.api('POST', H.url('/partner/products/bulk'), {
                    rows: list.map((x) => ({
                        name: x.name.trim(), company_id: bk.co, category_id: x.cat, unit_type: x.unit, quantity_per_unit: x.per,
                        price_mode: bk.mode, margin: x.margin, sell_price_unit: x.sell, mrp: x.mrp,
                    })),
                }));
                // Products are saved; images go one by one so a bad one does not undo the batch.
                const btn = form.querySelector('[data-bsave]');
                btn.disabled = true;
                let failed = 0;
                for (let i = 0; i < list.length; i++) {
                    const x = list[i];
                    if (!x.img && !x.url) continue;
                    btn.textContent = `ছবি সেভ হচ্ছে ${H.bnNum(i + 1)}/${H.bnNum(list.length)}…`;
                    const fd = new FormData();
                    if (x.img) fd.append('image', x.img); else fd.append('url', x.url);
                    try {
                        res.products[i] = (await H.api('POST', H.url(`/partner/products/${res.products[i].id}/image`), fd)).product;
                    } catch (err) { failed++; }
                }
                res.products.forEach((p) => products.unshift(p));
                rows();
                if (failed) res.message = `${H.bnNum(res.products.length)}টি পণ্য যোগ হয়েছে, ${H.bnNum(failed)}টির ছবি যায়নি (✏️ দিয়ে দিন)।`;
                bk = null;
                bulk();
                H.showToast(res.message);
            } catch (err) { H.formError(form, err.message); }
        });

        document.querySelectorAll('[data-prod-new]').forEach((b) => b.addEventListener('click', () => { bk = null; open(null); }));
        document.querySelectorAll('[data-prod-bulk]').forEach((b) => b.addEventListener('click', openBulk));
        chips();
        rows();
    });
})();
