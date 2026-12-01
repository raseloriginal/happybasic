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
                return `
                <div class="pd-row ${off ? 'is-off' : ''}" data-id="${p.id}">
                    <img class="pd-pic" src="${H.productImg(p)}" alt="">
                    <span class="pd-name"><b>${esc(p.name)}</b>
                        <span><b style="color:${color(p.company)}">${esc(p.company || '')}</b> · ${H.bnNum(p.qty_per_unit)} পিস/${esc(H.bnUnit(p.unit_type))}${p.sku ? ` · ${esc(p.sku)}` : ''}</span></span>
                    <span class="num">${p.company_price_pc > 0 ? tk(p.company_price_pc) : '—'}</span>
                    <span class="num">${p.dealer_price_pc > 0 ? tk(p.dealer_price_pc) : '—'}</span>
                    <span class="num muted">${p.mrp ? tk(p.mrp) : '—'}</span>
                    <span class="num pd-profit">${p.dealer_price_pc > 0 ? `+${tk(profit)}` : '—'}</span>
                    <span class="pd-act">
                        <button type="button" class="pd-tog ${off ? '' : 'is-on'}" data-tog>${off ? 'বন্ধ' : 'চালু'}</button>
                        <button type="button" class="pd-edit" data-edit aria-label="পণ্য বদলান" title="বদলান">✏️</button>
                        <a class="pd-more" href="${H.url(`/partner/stock?product=${p.id}`)}">স্টক খাতা ›</a>
                    </span>
                </div>`;
            }).join('') || '<div class="empty-state"><p>কোনো পণ্য পাওয়া যায়নি।</p></div>';
        }

        // ------------------------------------------------------------- drawer
        function open(p) {
            f = p ? {
                id: p.id, name: p.name, co: p.company_id, cat: p.category_id, unit: p.unit_type, per: String(p.qty_per_unit),
                buy: p.company_price_pc ? String(p.company_price_pc) : '', sell: p.dealer_price_pc ? String(p.dealer_price_pc) : '',
                mrp: p.mrp ? String(p.mrp) : '', sku: p.sku || '', locked: p.has_lots, status: p.status_key === 'inactive' ? 'inactive' : 'active',
            } : { id: 0, name: '', co: companies[0]?.id, cat: categories[0]?.id, unit: 'Carton', per: '12', buy: '', sell: '', mrp: '', sku: '', locked: false, status: 'active' };
            drawer();
            app.querySelector('[data-f="name"]')?.focus();
        }

        function profitText() {
            const b = Number(f.buy); const s = Number(f.sell);
            if (!(b > 0 && s > 0)) return ['কেনা আর বিক্রি দর দিলে লাভ দেখাবে', 'neutral'];
            if (s < b) return ['বিক্রি দর কেনা দরের কম', 'danger'];
            return [`প্রতি পিসে লাভ ${tk(s - b)} · প্রতি ${H.bnUnit(f.unit)}-এ ${tk((s - b) * (Number(f.per) || 0))}`, 'ok'];
        }
        const ready = () => f.name.trim() && Number(f.buy) > 0 && Number(f.sell) > 0;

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
                            <label class="pd-lb">কেনা দর (পিস)<input class="pd-in" type="number" min="0" step="0.01" data-f="buy" value="${esc(f.buy)}" placeholder="৳" ${f.locked ? 'disabled' : ''}>${f.locked ? '<small class="muted">শেষ লট থেকে আসে</small>' : ''}</label>
                            <label class="pd-lb">বিক্রি দর (দোকানে)<input class="pd-in" type="number" min="0" step="0.01" data-f="sell" value="${esc(f.sell)}" placeholder="৳"></label>
                            <label class="pd-lb">MRP<input class="pd-in" type="number" min="0" step="0.01" data-f="mrp" value="${esc(f.mrp)}" placeholder="৳"></label>
                            <label class="pd-lb">বারকোড<input class="pd-in" data-f="sku" value="${esc(f.sku)}" placeholder="স্ক্যান বা লিখুন" maxlength="50"></label>
                            <label class="pd-lb">ক্যাটাগরি<select class="pd-in" data-f="cat">${categories.map((c) => `<option value="${c.id}" ${String(c.id) === String(f.cat) ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select></label>
                            <label class="pd-lb">ছবি (ঐচ্ছিক)<input class="pd-in pd-file" type="file" accept="image/jpeg,image/png,image/webp" name="image"></label>
                        </div>
                        <div class="pd-profit-box tone-box-${tone}" data-profit>${esc(pt)}</div>
                        <div class="modal-error" data-form-error hidden></div>
                        ${f.id ? '<button type="button" class="pd-del" data-del>এই পণ্য মুছুন</button>' : ''}
                    </div>
                    <div class="pd-dfoot"><button type="submit" class="pd-save" data-save ${ready() ? '' : 'disabled'}>${ready() ? 'পণ্য সেভ করুন' : 'নাম, কেনা দর আর বিক্রি দর লিখুন'}</button></div>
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
            save.textContent = ready() ? 'পণ্য সেভ করুন' : 'নাম, কেনা দর আর বিক্রি দর লিখুন';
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
            if (k === 'unit') { drawer(); return; }
            refreshForm();
        });
        app.addEventListener('change', (e) => {
            const k = e.target.dataset.f;
            if (f && k === 'unit') { f.unit = e.target.value; drawer(); }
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
            fd.append('buy_price', f.buy);
            fd.append('sell_price', f.sell);
            fd.append('mrp', f.mrp);
            fd.append('sku', f.sku.trim());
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

        document.querySelectorAll('[data-prod-new]').forEach((b) => b.addEventListener('click', () => open(null)));
        chips();
        rows();
    });
})();
