(() => {
    'use strict';
    const H = window.HappyPartner;
    const esc = H.escapeHtml;
    const PALETTE = ['#1F5FD6', '#F57C00', '#0F8A5F', '#7A3FD1', '#C2325E', '#E59A12', '#1565C0'];
    const color = (s) => PALETTE[[...String(s || '')].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7) % PALETTE.length];
    const initial = (s) => esc([...String(s || '?').trim()][0] || '?');

    /** "5 কার্টন" / "5 কার্টন 3 পিস" / "12 পিস" for a product's pieces. */
    function qty(pcs, it) {
        const q = Math.max(1, Number(it.qty_per_unit || 1));
        if (q === 1) return `${H.bnNum(pcs)} পিস`;
        const u = Math.floor(Math.abs(pcs) / q);
        const r = Math.abs(pcs) % q;
        const parts = [u ? `${H.bnNum(u)} ${esc(H.bnUnit(it.unit_type))}` : '', r || !u ? `${H.bnNum(r)} পিস` : ''].filter(Boolean);
        return `${pcs < 0 ? '−' : ''}${parts.join(' ')}`;
    }

    const units = (t) => Math.round(t.items.reduce((a, i) => a + i.loaded_pcs / Math.max(1, i.qty_per_unit), 0) * 10) / 10;
    const stage = (t) => (t.status_key !== 'pending' ? 'gone' : (t.items.length && t.items.every((i) => i.checked) ? 'ready' : 'load'));

    H.registerPage(() => {
        const app = document.getElementById('tripsApp');
        if (!app) return;

        let trips = JSON.parse(app.dataset.trips || '[]');
        const products = JSON.parse(app.dataset.products || '[]');
        let active = null;
        let last = null;
        let editing = null;

        const grid = document.getElementById('tripsGrid');
        const srList = document.getElementById('srPickerList');
        const dsrList = document.getElementById('dsrPickerList');
        const orderDate = document.getElementById('tripOrderDate');
        const deliveryDate = document.getElementById('tripDeliveryDate');
        const newTripForm = document.getElementById('newTripForm');
        const newTripError = document.getElementById('newTripError');
        let planner = { srs: [], dsrs: [] };

        // ----------------------------------------------------------- header + cards
        function renderHead() {
            const st = trips.map(stage);
            const gone = st.filter((s) => s === 'gone').length;
            const cur = st.includes('ready') ? 3 : st.includes('load') ? 2 : 1;
            document.getElementById('ofdHelp').textContent = cur === 3 ? 'মাল তোলা শেষ — ট্রিপের সবুজ “ডিসপ্যাচ করুন” চাপুন'
                : cur === 2 ? 'যে ট্রিপের মাল তুলবেন, তার “মাল তুলুন” চাপুন'
                    : '“+ নতুন ট্রিপ” চেপে SR-দের ডেলিভারিম্যানের সাথে জুড়ুন';
            const sum = document.getElementById('ofdSum');
            sum.textContent = `${H.bnNum(gone)}/${H.bnNum(trips.length)} ট্রিপ রওনা`;
            sum.classList.toggle('is-done', trips.length > 0 && gone === trips.length);
        }

        function renderGrid() {
            renderHead();
            const LAB = { gone: ['রওনা হয়েছে', 'badge-success'], ready: ['মাল তোলা শেষ', 'badge-info'], load: ['মাল তোলা বাকি', 'badge-warning'] };
            grid.innerHTML = trips.map((t) => {
                const s = stage(t);
                const lab = s === 'gone' && t.status_key !== 'dispatched' ? [H.bnStatus(t.status_key), 'badge-success'] : LAB[s];
                const btn = s === 'gone' ? '✓ রওনা হয়েছে' : s === 'ready' ? 'ডিসপ্যাচ করুন' : 'মাল তুলুন';
                return `
                <article class="ofd-card ${s === 'gone' ? 'is-gone' : ''} ${last === t.id && s !== 'gone' ? 'is-last' : ''}" data-trip="${t.id}">
                    <div class="ofd-card-top"><b>${esc(H.bnDigits(t.code))}</b><span class="badge ${lab[1]}">${esc(lab[0])}</span></div>
                    <div class="ofd-dm"><span class="ofd-av">${initial(t.dsr)}</span><span><b>🚚 ${esc(t.dsr)}</b><span class="muted small">SR: ${t.srs.length ? t.srs.map((x) => esc(x.name)).join(', ') : 'বাছাই হয়নি'}</span></span></div>
                    <div class="ofd-meta"><span><small>দোকান</small><b>${H.bnNum(t.retailers)}</b></span><span><small>কার্টন</small><b>${esc(H.bnDigits(units(t)))}</b></span><span class="is-total"><small>মোট</small><b>${H.formatMoney(t.order_value)}</b></span></div>
                    <div class="ofd-actions">
                        ${t.status_key === 'pending' ? '<button type="button" class="btn btn-danger-soft" data-del title="ট্রিপ মুছুন">মুছুন</button>' : ''}
                        ${s === 'load' ? '<button type="button" class="btn btn-secondary" data-edit>বদলান</button>' : ''}
                        ${t.status_key === 'dispatched' ? '<button type="button" class="btn btn-danger-soft" data-undo>রওনা বাতিল</button>' : ''}
                        <button type="button" class="btn ofd-act is-${s}" data-act ${s === 'gone' ? 'disabled' : ''}>${btn}</button>
                    </div>
                </article>`;
            }).join('') || '<div class="empty-state"><p>এই তারিখে কোনো ট্রিপ নেই। “+ নতুন ট্রিপ” চাপুন।</p></div>';
        }

        function replaceTrip(t) {
            const idx = trips.findIndex((x) => x.id === t.id);
            if (t.date !== app.dataset.date) { if (idx >= 0) trips.splice(idx, 1); }
            else if (idx >= 0) trips[idx] = t;
            else trips.unshift(t);
            if (active && active.id === t.id) active = t;
        }

        grid.addEventListener('click', async (e) => {
            const card = e.target.closest('[data-trip]');
            if (!card) return;
            const t = trips.find((x) => x.id === Number(card.dataset.trip));
            if (e.target.closest('[data-edit]')) { openPicker(t); return; }
            if (e.target.closest('[data-del]')) { delTrip(t, e.target.closest('[data-del]')); return; }
            if (e.target.closest('[data-undo]')) { undoDispatch(t, e.target.closest('[data-undo]')); return; }
            if (!e.target.closest('[data-act]')) return;
            const s = stage(t);
            if (s === 'load') openLoad(t.id);
            else if (s === 'ready') dispatch(t, e.target.closest('[data-act]'));
        });

        async function delTrip(t, btn) {
            if (!window.confirm(`${H.bnDigits(t.code)} মুছে ফেলবেন? এর মেমোগুলো আবার বাকি তালিকায় ফিরে যাবে।`)) return;
            try {
                const res = await H.withButtonLoading(btn, 'মুছছে…', () => H.api('DELETE', H.url(`/partner/trips/${t.id}`)));
                trips = trips.filter((x) => x.id !== t.id);
                renderGrid();
                H.showToast(res.message);
            } catch (err) { H.showToast(err.message); }
        }

        async function dispatch(t, btn) {
            if (!window.confirm(`${H.bnDigits(t.code)} ডিসপ্যাচ করবেন? ভ্যানে তোলা মাল স্টক থেকে কমে যাবে এবং ট্রিপ লক হবে।`)) return;
            try {
                const res = await H.withButtonLoading(btn, 'ডিসপ্যাচ হচ্ছে…', () => H.api('POST', H.url(`/partner/trips/${t.id}/dispatch`)));
                replaceTrip(res.trip);
                renderGrid();
                H.showToast(res.message);
            } catch (err) { H.showToast(err.message); }
        }

        async function undoDispatch(t, btn) {
            if (!window.confirm(`${H.bnDigits(t.code)}-এর রওনা বাতিল করবেন? মাল আবার স্টকে ফিরবে এবং মাল তোলার টিক নতুন করে দিতে হবে।`)) return;
            try {
                const res = await H.withButtonLoading(btn, 'বাতিল হচ্ছে…', () => H.api('POST', H.url(`/partner/trips/${t.id}/undo-dispatch`)));
                replaceTrip(res.trip);
                renderGrid();
                H.showToast(res.message);
            } catch (err) { H.showToast(err.message); }
        }

        // ------------------------------------------------------------ load dialog
        const itemsBox = document.getElementById('loadItems');
        const extraSelect = document.getElementById('extraProductSelect');
        const extraQty = document.getElementById('extraProductQty');
        const goBtn = document.getElementById('loadGo');

        function renderLoad() {
            const t = active;
            const done = t.items.filter((i) => i.checked).length;
            const all = t.items.length > 0 && done === t.items.length;
            document.getElementById('loadTitle').textContent = `${H.bnDigits(t.code)} · ${t.dsr} · মাল তুলুন`;
            document.getElementById('loadProg').textContent = `${H.bnNum(done)}/${H.bnNum(t.items.length)} তোলা হয়েছে`;

            document.getElementById('loadSrs').innerHTML = t.srs.length ? t.srs.map((r) => `
                <div class="ofd-sr-row">
                    <span class="ofd-sr-name"><span class="ofd-av ofd-av-sm" style="background:${color(r.company)}">${initial(r.name)}</span><b>SR ${esc(r.name)}</b><span class="ofd-co" style="color:${color(r.company)}">${esc(r.company)}</span></span>
                    <span>${H.bnNum(r.retailers)}</span><span>${H.bnNum(r.orders)}</span><span>${esc(H.bnDigits(r.units))}</span><b>${H.formatMoney(r.value)}</b>
                    <button type="button" class="pill-x" data-remove-sr="${r.id}" title="ট্রিপ থেকে SR সরান" aria-label="SR সরান">×</button>
                </div>`).join('') : '<div class="ofd-empty">“বদলান” চেপে অন্তত একজন SR বাছুন</div>';

            itemsBox.innerHTML = t.items.length ? t.items.map((it) => {
                const d = it.loaded_pcs - it.ordered_pcs;
                const shortStock = it.loaded_pcs > it.stock_pcs;
                const tag = it.extra ? '<span class="ofd-tag is-more">অতিরিক্ত</span>'
                    : d < 0 ? `<span class="ofd-tag is-less">${qty(-d, it)} কম</span>`
                        : d > 0 ? `<span class="ofd-tag is-more">+${qty(d, it)} বেশি</span>` : '';
                return `
                <div class="ofd-item ${it.checked ? 'is-on' : ''}" data-product="${it.product_id}">
                    <span class="ofd-item-main">
                        <button type="button" class="ofd-tick" data-tick aria-pressed="${it.checked}" aria-label="তোলা হয়েছে">${it.checked ? '✓' : ''}</button>
                        <img class="ofd-pic" src="${H.productImg(it)}" alt="">
                        <span class="ofd-item-name"><b>${esc(it.name)}</b><span class="muted small">${esc(it.company || '')} ${tag}${shortStock ? ' <span class="ofd-tag is-less">গুদামে কম</span>' : ''}</span></span>
                    </span>
                    <span class="ofd-memo">${it.extra ? '—' : qty(it.ordered_pcs, it)}</span>
                    <span class="ofd-stepper">
                        <button type="button" data-dec aria-label="কমান">−</button>
                        <b class="${d < 0 && !it.extra ? 'is-less' : d > 0 ? 'is-more' : ''}">${qty(it.loaded_pcs, it)}</b>
                        <button type="button" data-inc aria-label="বাড়ান">+</button>
                        ${it.extra ? '<button type="button" class="pill-x" data-remove-extra title="সরান" aria-label="সরান">×</button>' : ''}
                    </span>
                </div>`;
            }).join('') : '<div class="ofd-empty">এই ট্রিপে কোনো পণ্য নেই।</div>';

            const onTrip = new Set(t.items.map((i) => i.product_id));
            extraSelect.innerHTML = '<option value="">অতিরিক্ত পণ্য বাছুন…</option>' + products.filter((p) => !onTrip.has(p.id))
                .map((p) => `<option value="${p.id}">${esc(p.name)} · গুদামে ${qty(p.stock_pcs, p)}</option>`).join('');

            const less = t.items.filter((i) => !i.extra && i.loaded_pcs < i.ordered_pcs);
            const more = t.items.filter((i) => i.extra || i.loaded_pcs > i.ordered_pcs);
            const diff = document.getElementById('loadDiff');
            diff.hidden = !less.length && !more.length;
            diff.textContent = (less.length ? `কম তোলা: ${less.map((i) => `${i.name} ${H.bnDigits(qty(i.ordered_pcs - i.loaded_pcs, i))}`).join(', ')} — এই দোকানগুলো কম পাবে। ` : '')
                + (more.length ? `বেশি দেওয়া: ${more.map((i) => `${i.name} +${H.bnDigits(qty(i.loaded_pcs - i.ordered_pcs, i))}`).join(', ')} — ডেলিভারিম্যানের ভ্যানে রেডি সেলের জন্য থাকবে।` : '');

            goBtn.textContent = !t.srs.length ? 'আগে SR বাছুন' : all ? '✓ মাল তোলা হয়েছে · সাবমিট' : 'সব পণ্যে টিক দিলে সাবমিট করা যাবে';
            goBtn.disabled = !all;
        }

        function openLoad(id) {
            active = trips.find((t) => t.id === id) || null;
            if (!active) return;
            renderLoad();
            H.openModal('loadModal');
        }

        async function patchItem(productId, body) {
            try {
                const res = await H.api('PATCH', H.url(`/partner/trips/${active.id}/items/${productId}`), body);
                replaceTrip(res.trip);
                renderLoad();
                renderGrid();
            } catch (err) { H.showToast(err.message); }
        }

        itemsBox.addEventListener('click', async (e) => {
            const row = e.target.closest('[data-product]');
            if (!row) return;
            const it = active.items.find((i) => String(i.product_id) === row.dataset.product);
            const q = Math.max(1, it.qty_per_unit);
            if (e.target.closest('[data-tick]')) await patchItem(it.product_id, { checked: !it.checked });
            else if (e.target.closest('[data-inc]')) await patchItem(it.product_id, { loaded_pcs: (Math.floor(it.loaded_pcs / q) + 1) * q });
            else if (e.target.closest('[data-dec]')) await patchItem(it.product_id, { loaded_pcs: Math.max(0, Math.ceil(it.loaded_pcs / q) - 1) * q });
            else if (e.target.closest('[data-remove-extra]')) {
                try {
                    const res = await H.api('DELETE', H.url(`/partner/trips/${active.id}/items/${it.product_id}`));
                    replaceTrip(res.trip);
                    renderLoad();
                    renderGrid();
                } catch (err) { H.showToast(err.message); }
            }
        });

        document.getElementById('loadTickAll')?.addEventListener('click', async (e) => {
            const todo = active.items.filter((i) => !i.checked);
            await H.withButtonLoading(e.currentTarget, 'হচ্ছে…', async () => {
                for (const it of todo) await patchItem(it.product_id, { checked: true }); // eslint-disable-line no-await-in-loop
            });
        });

        document.getElementById('loadSrs')?.addEventListener('click', async (e) => {
            const btn = e.target.closest('[data-remove-sr]');
            if (!btn || !window.confirm('এই SR ও তাঁর মেমোগুলো ট্রিপ থেকে সরাবেন? মেমোগুলো আবার আগের মতো বাকি থাকবে।')) return;
            try {
                const res = await H.api('DELETE', H.url(`/partner/trips/${active.id}/srs/${btn.dataset.removeSr}`));
                H.showToast(res.message);
                if (res.trip) { replaceTrip(res.trip); renderLoad(); }
                else { trips = trips.filter((t) => t.id !== active.id); H.closeAllModals(); }
                renderGrid();
            } catch (err) { H.showToast(err.message); }
        });

        document.getElementById('addExtraBtn')?.addEventListener('click', async (e) => {
            const pid = Number(extraSelect.value || 0);
            const n = Math.floor(Number(extraQty.value || 0));
            const p = products.find((x) => x.id === pid);
            if (!p || n < 1) { H.showToast('একটি পণ্য বাছুন আর কত কার্টন লিখুন।'); return; }
            try {
                const res = await H.withButtonLoading(e.currentTarget, 'যোগ হচ্ছে…', () => H.api('POST', H.url(`/partner/trips/${active.id}/items`), { product_id: pid, pcs: n * Math.max(1, p.qty_per_unit) }));
                extraQty.value = '';
                replaceTrip(res.trip);
                renderLoad();
                renderGrid();
            } catch (err) { H.showToast(err.message); }
        });

        goBtn?.addEventListener('click', () => {
            if (goBtn.disabled) return;
            last = active.id;
            H.closeAllModals();
            renderGrid();
            H.showToast('মাল তোলা শেষ। এখন “ডিসপ্যাচ করুন” চাপুন।');
        });

        // ------------------------------------------------------- new / edit trip
        const picked = () => Array.from(srList.querySelectorAll('input:checked')).map((i) => Number(i.value));
        const pickedDsr = () => Number(dsrList.querySelector('input:checked')?.value || 0);

        function renderPickSum() {
            const ids = picked();
            const srs = planner.srs.filter((s) => ids.includes(s.id));
            const dsr = planner.dsrs.find((d) => d.id === pickedDsr());
            document.getElementById('selectedSrCount').textContent = `${H.bnNum(ids.length)}টি নির্বাচিত`;
            document.getElementById('newTripSum').textContent = srs.length
                ? `${H.bnNum(srs.length)} SR · ${H.bnNum(srs.reduce((a, s) => a + s.retailers, 0))} দোকান · ${H.bnNum(srs.reduce((a, s) => a + s.orders, 0))} মেমো${dsr ? ` → ${dsr.name}` : ''}`
                : 'কোনো SR বাছাই হয়নি';
            const btn = document.getElementById('createTripSubmitBtn');
            btn.textContent = !srs.length ? 'SR বাছুন' : !dsr ? 'ডেলিভারিম্যান বাছুন'
                : `${editing ? 'ট্রিপ আপডেট করুন' : 'ট্রিপ তৈরি করুন'} · ${H.formatMoney(srs.reduce((a, s) => a + s.value, 0))}`;
            btn.disabled = !srs.length || !dsr;
        }

        async function loadPlanner() {
            newTripError.hidden = true;
            srList.innerHTML = dsrList.innerHTML = '<div class="muted small ofd-empty">লোড হচ্ছে…</div>';
            try {
                planner = await H.api('GET', H.url(`/partner/trips/planner?order_date=${orderDate.value}&delivery_date=${deliveryDate.value}`));
                srList.innerHTML = planner.srs.length ? planner.srs.map((sr) => `
                    <label class="ofd-pc ${sr.completed ? '' : 'is-off'}">
                        <input type="checkbox" value="${sr.id}" ${sr.completed ? '' : 'disabled'}>
                        <span class="ofd-av ofd-av-lg" style="background:${color(sr.company)}">${initial(sr.name)}</span>
                        <span class="ofd-pc-main">
                            <span><b>${esc(sr.name)}</b> <span class="ofd-co" style="color:${color(sr.company)};background:${color(sr.company)}1A">${esc(sr.company)}</span></span>
                            <span class="muted small">${H.bnNum(sr.orders)} মেমো · ${H.bnNum(sr.retailers)} দোকান · ${H.bnNum(sr.products)} পণ্য</span>
                            ${sr.completed ? '' : '<span class="ofd-tag is-less">SR এখনো অর্ডার সম্পন্ন করেননি</span>'}
                        </span>
                        <span class="ofd-pc-side"><b>${H.formatMoney(sr.value)}</b><span class="ofd-box">✓</span></span>
                    </label>`).join('') : '<div class="muted small ofd-empty">এই তারিখে ট্রিপে দেওয়ার মতো কোনো মেমো নেই।</div>';

                dsrList.innerHTML = planner.dsrs.length ? planner.dsrs.map((d) => {
                    const unsettled = d.open_trip && d.open_trip !== d.trip;
                    const locked = (d.trip && d.trip_status !== 'pending') || unsettled;
                    const tag = unsettled ? `বাকি ট্রিপ ${H.bnDigits(d.open_trip)}` : d.trip ? (locked ? 'রওনা দিয়েছে' : `${H.bnDigits(d.trip)}-এ আছে`) : '';
                    return `
                    <label class="ofd-pc ${locked ? 'is-off' : ''}">
                        <input type="radio" name="dsr_id" value="${d.id}" ${locked ? 'disabled' : ''} ${editing && editing.dsr_id === d.id ? 'checked' : ''}>
                        <span class="ofd-av ofd-av-lg" style="background:${color(d.name)}">${initial(d.name)}</span>
                        <span class="ofd-pc-main"><b>${esc(d.name)}</b><span class="muted small">${esc(H.bnDigits(d.phone))}</span></span>
                        ${tag ? `<span class="ofd-tag ${unsettled ? 'is-warn' : ''}">${esc(tag)}</span>` : ''}
                        <span class="ofd-radio"></span>
                    </label>`;
                }).join('') : '<div class="muted small ofd-empty">কোনো সক্রিয় ডেলিভারিম্যান নেই। আগে যোগ করুন।</div>';
            } catch (err) {
                newTripError.textContent = err.message;
                newTripError.hidden = false;
            }
            renderPickSum();
        }

        function openPicker(trip) {
            editing = trip || null;
            document.getElementById('newTripModalTitle').textContent = trip ? `🚚 ${H.bnDigits(trip.code)} · SR যোগ করুন` : '🚚 নতুন ট্রিপ তৈরি করুন';
            if (trip) { deliveryDate.value = trip.date; if (orderDate.value > trip.date) orderDate.value = trip.date; }
            H.openModal('newTripModal');
            loadPlanner();
        }

        srList?.addEventListener('change', renderPickSum);
        dsrList?.addEventListener('change', renderPickSum);
        document.getElementById('srPickAll')?.addEventListener('click', () => {
            srList.querySelectorAll('input:not(:disabled)').forEach((i) => { i.checked = true; });
            renderPickSum();
        });
        orderDate?.addEventListener('change', () => {
            if (deliveryDate.value < orderDate.value) deliveryDate.value = orderDate.value;
            loadPlanner();
        });
        deliveryDate?.addEventListener('change', loadPlanner);
        document.querySelectorAll('[data-new-trip]').forEach((b) => b.addEventListener('click', () => openPicker(null)));

        newTripForm?.addEventListener('submit', async (e) => {
            e.preventDefault();
            const srIds = picked();
            const dsrId = pickedDsr();
            if (!srIds.length || !dsrId) return;
            newTripError.hidden = true;
            try {
                const res = await H.withButtonLoading(document.getElementById('createTripSubmitBtn'), 'হচ্ছে…', () => H.api('POST', H.url('/partner/trips'), {
                    sr_ids: srIds, dsr_id: dsrId, order_date: orderDate.value, delivery_date: deliveryDate.value,
                }));
                H.closeAllModals();
                H.showToast(res.message);
                if (res.trip.date !== app.dataset.date) {
                    window.location.href = H.url(`/partner/trips?date=${res.trip.date}`);
                    return;
                }
                replaceTrip(res.trip);
                last = res.trip.id;
                renderGrid();
                openLoad(res.trip.id);
            } catch (err) {
                newTripError.textContent = err.message;
                newTripError.hidden = false;
            }
        });

        renderGrid();
    });
})();
