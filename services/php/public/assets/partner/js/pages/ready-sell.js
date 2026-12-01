(() => {
    'use strict';
    const H = window.HappyPartner;
    const esc = H.escapeHtml;
    const tk = (n) => `৳${H.bnNum(Math.round(n))}`;

    // Ready sale: customer (shop / home / new shop) → cartons + pieces + price per product → paid → sell → invoice
    H.registerPage(() => {
        const app = document.getElementById('rsApp');
        if (!app) return;
        const $ = (s) => app.querySelector(s);
        const products = JSON.parse(app.dataset.products || '[]');
        const companies = JSON.parse(app.dataset.companies || '[]');
        const markets = JSON.parse(app.dataset.markets || '[]');
        let shops = JSON.parse(app.dataset.shops || '[]');
        const st = { co: 'all', qty: {}, rate: {}, cust: null, paid: 0, paidTouched: false, done: false };
        const byId = Object.fromEntries(products.map((p) => [p.id, p]));

        const pcsOf = (p) => { const q = st.qty[p.id]; return q ? q.c * p.qty_per_unit + q.p : 0; };
        const rateOf = (p) => (st.rate[p.id] ?? p.rate);
        const lines = () => products.filter((p) => pcsOf(p) > 0);
        const total = () => Math.round(lines().reduce((a, p) => a + pcsOf(p) * rateOf(p), 0) * 100) / 100;

        // ---- products ----
        function chips() {
            const count = (cid) => products.filter((p) => cid === 'all' || p.company_id === cid).filter((p) => pcsOf(p) > 0).length;
            $('[data-chips]').innerHTML = [{ id: 'all', name: 'সব' }, ...companies].map((c) => {
                const n = count(c.id);
                return `<button type="button" class="rs-chip" data-co="${c.id}" aria-pressed="${String(st.co === c.id)}">${esc(c.name)}${n ? ` <small>· ${H.bnDigits(n)}</small>` : ''}</button>`;
            }).join('');
        }

        function rowHtml(p) {
            const q = st.qty[p.id] || { c: 0, p: 0 };
            const pcs = pcsOf(p);
            const unit = H.bnUnit(p.unit_type);
            const box = p.qty_per_unit > 1;
            const left = p.available - pcs;
            const rate = rateOf(p);
            return `<div class="rs-row${pcs ? ' is-on' : ''}" data-pid="${p.id}">
                <span class="rs-p"><span class="rs-img" style="background:${esc(p.tint || '#f1f5f9')}">${p.image ? `<img src="${esc(p.image)}" alt="">` : esc(p.code || '')}</span>
                    <span><b>${esc(p.name)}</b><small class="${left < p.qty_per_unit ? 'is-low' : ''}">${esc(p.company)}${box ? ` · ১ ${unit} = ${H.bnDigits(p.qty_per_unit)} পিস` : ''} · গুদামে ${H.bnDigits(left)} পিস</small></span></span>
                <span class="rs-step">${box ? `<button type="button" data-step="c" data-d="-1" ${q.c ? '' : 'disabled'} aria-label="কমান">−</button><b>${H.bnDigits(q.c)}</b><button type="button" data-step="c" data-d="1" ${left >= p.qty_per_unit ? '' : 'disabled'} aria-label="বাড়ান">+</button>` : '<b>—</b>'}</span>
                <span class="rs-step"><button type="button" data-step="p" data-d="-1" ${q.p ? '' : 'disabled'} aria-label="কমান">−</button><b>${H.bnDigits(q.p)}</b><button type="button" data-step="p" data-d="1" ${left > 0 ? '' : 'disabled'} aria-label="বাড়ান">+</button></span>
                <span><input class="rs-rate${Math.abs(rate - p.rate) > 0.0001 ? ' is-changed' : ''}" type="number" min="0" step="0.01" value="${rate}" data-rate aria-label="দাম/পিস"></span>
                <b class="rs-tot${pcs ? '' : ' is-zero'}">${pcs ? tk(pcs * rate) : '৳০'}</b>
            </div>`;
        }

        function rows() {
            const list = products.filter((p) => st.co === 'all' || p.company_id === st.co);
            $('[data-rows]').innerHTML = list.length ? list.map(rowHtml).join('')
                : `<p class="rs-empty">${products.length ? 'এই কোম্পানির বিক্রিযোগ্য পণ্য নেই' : 'গুদামে বিক্রিযোগ্য পণ্য নেই — আগে লট যোগ করুন'}</p>`;
        }

        function bar() {
            const t = total();
            if (!st.paidTouched) st.paid = t;
            const paid = Math.min(st.paid, t);
            const due = Math.round((t - paid) * 100) / 100;
            $('[data-cnt]').textContent = `${H.bnDigits(lines().length)}টি পণ্য · মোট`;
            $('[data-total]').textContent = tk(t);
            const inp = $('[data-paid]');
            if (document.activeElement !== inp) inp.value = String(st.paid);
            const d = $('[data-due]').parentElement;
            d.classList.toggle('is-due', due > 0);
            d.classList.toggle('is-ok', t > 0 && due <= 0);
            $('[data-due-l]').textContent = due > 0 ? 'বাকি থাকবে' : 'বাকি';
            $('[data-due]').textContent = due > 0 ? tk(due) : (t > 0 ? 'পুরো জমা ✓' : '৳০');
            const btn = $('[data-sell-btn]');
            const homeDue = st.cust?.type === 'home' && due > 0;
            btn.disabled = st.done || !st.cust || t <= 0 || st.paid > t || homeDue;
            btn.textContent = !st.cust ? 'আগে কাস্টমার বাছুন' : t <= 0 ? 'পণ্য যোগ করুন' : st.paid > t ? 'জমা মোটের বেশি' : homeDue ? 'বাসার জন্য বাকি হয় না' : `✓ বিক্রি করুন · ${tk(t)}`;
        }

        const draw = () => { chips(); rows(); bar(); };

        function redrawRow(pid) {
            const el = $(`[data-pid="${pid}"]`);
            if (el) el.outerHTML = rowHtml(byId[pid]);
            chips();
            bar();
        }

        app.addEventListener('click', (e) => {
            const chip = e.target.closest('[data-co]');
            if (chip && chip.closest('[data-chips]')) {
                st.co = chip.dataset.co === 'all' ? 'all' : Number(chip.dataset.co);
                chips(); rows();
                return;
            }
            const step = e.target.closest('[data-step]');
            if (step) {
                const pid = Number(step.closest('[data-pid]').dataset.pid);
                const p = byId[pid];
                const q = st.qty[pid] || (st.qty[pid] = { c: 0, p: 0 });
                const k = step.dataset.step;
                q[k] = Math.max(0, q[k] + Number(step.dataset.d));
                if (pcsOf(p) > p.available) q[k] -= Number(step.dataset.d);
                redrawRow(pid);
            }
        });

        app.addEventListener('input', (e) => {
            if (e.target.matches('[data-rate]')) {
                const pid = Number(e.target.closest('[data-pid]').dataset.pid);
                const v = parseFloat(e.target.value);
                st.rate[pid] = Number.isFinite(v) && v >= 0 ? v : 0;
                e.target.classList.toggle('is-changed', Math.abs(st.rate[pid] - byId[pid].rate) > 0.0001);
                const pcs = pcsOf(byId[pid]);
                const tot = e.target.closest('[data-pid]').querySelector('.rs-tot');
                tot.textContent = pcs ? tk(pcs * st.rate[pid]) : '৳০';
                bar();
            } else if (e.target.matches('[data-paid]')) {
                const v = parseFloat(e.target.value);
                st.paid = Number.isFinite(v) && v >= 0 ? v : 0;
                st.paidTouched = true;
                bar();
            }
        });

        // ---- customer ----
        function setCust(c) {
            st.cust = c;
            const btn = $('[data-open-shop]');
            btn.classList.toggle('is-empty', !c);
            $('[data-cu-ic]').textContent = c?.type === 'home' ? '🏠' : '🏪';
            $('[data-cu-name]').textContent = c ? c.name : 'কাস্টমার বাছুন';
            $('[data-cu-sub]').textContent = !c ? 'দোকান বা বাসার জন্য'
                : c.type === 'home' ? 'নিজের/বাসার জন্য · পুরো টাকা নগদ'
                    : [c.owner, c.phone && H.bnDigits(c.phone), c.due > 0 ? `আগের বাকি ${tk(c.due)}` : 'আগের বাকি নেই'].filter(Boolean).join(' · ');
            closePop();
            bar();
        }

        const pop = $('[data-pop]');
        const view = (v) => {
            pop.querySelector('[data-view="list"]').hidden = v !== 'list';
            pop.querySelector('[data-view="new"]').hidden = v !== 'new';
            $('[data-pop-ic]').textContent = v === 'new' ? '＋' : '🏪';
            $('[data-pop-t]').textContent = v === 'new' ? 'নতুন দোকান' : 'কাস্টমার বাছুন';
            $('[data-pop-sub]').textContent = v === 'new' ? 'একবার যোগ করলে পরে খুঁজে পাবেন' : 'কার কাছে বিক্রি হচ্ছে';
        };
        function openPop() { pop.hidden = false; view('list'); shopList(); setTimeout(() => $('[data-q]').focus(), 30); }
        function closePop() { pop.hidden = true; }

        function shopList() {
            const q = $('[data-q]').value.trim();
            $('[data-shop-cnt]').textContent = q ? `"${q}" খুঁজে ${H.bnDigits(shops.length)}টি দোকান` : `সাম্প্রতিক ${H.bnDigits(shops.length)}টি দোকান`;
            $('[data-shops]').innerHTML = shops.length ? shops.map((s, i) => `<button type="button" class="rs-shop" data-shop="${i}">
                    <span class="rs-av">${esc((s.name || '?').slice(0, 1))}</span>
                    <span><b>${esc(s.name)}</b><small>${s.owner ? `👤 ${esc(s.owner)} · ` : ''}${s.phone ? `📞 ${esc(H.bnDigits(s.phone))}` : 'ফোন নেই'}</small><small>📍 ${esc(s.address || '—')}</small></span>
                    <span class="rs-shop-due${s.due > 0 ? '' : ' is-zero'}">${s.due > 0 ? `বাকি ${tk(s.due)}` : 'বাকি নেই'}</span>
                </button>`).join('')
                : `<div class="rs-none"><span>🔎</span><b>${q ? `“${esc(q)}” পাওয়া যায়নি` : 'কোনো দোকান নেই'}</b><button type="button" class="rs-btn" data-new-shop>＋ নতুন দোকান হিসেবে যোগ করুন</button></div>`;
        }

        let timer = null;
        $('[data-q]').addEventListener('input', () => {
            clearTimeout(timer);
            timer = setTimeout(async () => {
                try {
                    const res = await H.api('GET', H.url(`/partner/ready-sell/shops?q=${encodeURIComponent($('[data-q]').value.trim())}`));
                    shops = res.shops || [];
                    shopList();
                } catch (err) { H.showToast(err.message); }
            }, 250);
        });

        const form = pop.querySelector('[data-view="new"]');
        function nfPreview() {
            const f = new FormData(form);
            const n = String(f.get('name') || '').trim();
            $('[data-nf-ini]').textContent = n ? n.slice(0, 1) : '?';
            $('[data-nf-n]').textContent = n || 'নতুন দোকান';
            $('[data-nf-sub]').textContent = [f.get('owner'), f.get('address')].map((v) => String(v || '').trim()).filter(Boolean).join(' · ') || 'নাম আর মার্কেট দিন';
        }
        form.addEventListener('input', nfPreview);
        $('[data-mkts]').innerHTML = markets.map((m) => `<button type="button" class="rs-chip" data-mkt="${esc(m)}">${esc(m)}</button>`).join('');

        pop.addEventListener('click', (e) => {
            if (e.target.closest('[data-close-pop]')) { closePop(); return; }
            if (e.target.closest('[data-home]')) { setCust({ type: 'home', id: null, name: 'বাসার জন্য', due: 0 }); return; }
            if (e.target.closest('[data-new-shop]')) {
                view('new');
                const q = $('[data-q]').value.trim();
                if (q && !/^\d/.test(q)) form.elements.name.value = q; else if (/^\d/.test(q)) form.elements.phone.value = q;
                nfPreview();
                form.elements.name.focus();
                return;
            }
            if (e.target.closest('[data-back]')) { view('list'); return; }
            const m = e.target.closest('[data-mkt]');
            if (m) {
                form.elements.address.value = m.dataset.mkt;
                form.querySelectorAll('[data-mkt]').forEach((b) => b.setAttribute('aria-pressed', String(b === m)));
                nfPreview();
                return;
            }
            const s = e.target.closest('[data-shop]');
            if (s) setCust({ type: 'shop', ...shops[Number(s.dataset.shop)] });
        });

        form.addEventListener('submit', async (e) => {
            e.preventDefault();
            const btn = form.querySelector('[type="submit"]');
            try {
                const res = await H.withButtonLoading(btn, 'যোগ হচ্ছে…', () => H.api('POST', H.url('/partner/ready-sell/shops'), Object.fromEntries(new FormData(form))));
                H.showToast(res.message);
                form.reset();
                setCust({ type: 'shop', ...res.shop });
            } catch (err) { H.showToast(err.message); }
        });

        $('[data-open-shop]').addEventListener('click', openPop);
        document.addEventListener('keydown', (e) => { if (e.key === 'Escape' && !pop.hidden) closePop(); });

        // ---- sell ----
        $('[data-sell-btn]').addEventListener('click', async (e) => {
            const btn = e.currentTarget;
            const t = total();
            const items = {};
            lines().forEach((p) => { items[p.id] = { pcs: pcsOf(p), rate: rateOf(p) }; });
            const body = { retailer_id: st.cust.type === 'shop' ? st.cust.id : null, customer_name: st.cust.name, items, paid: Math.min(st.paid, t) };
            try {
                const res = await H.withButtonLoading(btn, 'বিক্রি হচ্ছে…', () => H.api('POST', H.url('/partner/ready-sell'), body));
                const s = res.sale;
                st.done = true;
                $('[data-done-amt]').textContent = `বিক্রি হয়েছে · ${tk(s.total)}`;
                $('[data-done-sub]').textContent = `${H.bnDigits(s.code)} · ${st.cust.name} · জমা ${tk(s.paid)} · স্টক থেকে কমেছে`;
                $('[data-done-due]').textContent = s.due > 0 ? `বাকি ${tk(s.due)} · বাকি খাতায় উঠেছে` : '';
                $('[data-done-inv]').href = s.invoice;
                $('[data-done]').hidden = false;
                $('[data-sell]').classList.add('is-locked');
                $('[data-bar]').hidden = true;
                $('[data-open-shop]').disabled = true;
                window.scrollTo({ top: 0, behavior: 'smooth' });
            } catch (err) { H.showToast(err.message); bar(); }
        });
        $('[data-again]').addEventListener('click', () => window.location.reload());

        setCust(null);
        draw();
    });
})();
