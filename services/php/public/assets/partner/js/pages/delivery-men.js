(() => {
    'use strict';
    const H = window.HappyPartner;
    const esc = H.escapeHtml;
    const tk = (n) => H.formatMoney(Math.round(Math.abs(Number(n) || 0)));
    const sg = (n) => `${n >= 0 ? '+' : '−'}${tk(n)}`;
    const TYPES = [
        ['advance', 'অ্যাডভান্স দিলাম', 'বেতন থেকে কাটবে', -1],
        ['short', 'শর্ট (−)', 'টাকা কম জমা দিয়েছে · কাটবে', -1],
        ['over', 'বাড়তি (+)', 'টাকা বেশি জমা দিয়েছে · পাবে', 1],
        ['payment', 'বেতন দিলাম', 'পাওনা থেকে পরিশোধ', -1],
    ];
    const NEXT_DAY = { present: 'half', half: 'absent', absent: 'holiday', holiday: 'present', pending: 'present' };
    const DAY_BN = { present: 'উপস্থিত', half: 'হাফ ডে', absent: 'অনুপস্থিত', holiday: 'ছুটি' };

    H.registerPage(() => {
        const app = document.getElementById('dmApp');
        if (!app) return;
        const sel = JSON.parse(app.dataset.sel || 'null');
        const person = JSON.parse(app.dataset.person || 'null');
        const box = document.getElementById('dmModal');
        let m = null; // open modal state

        const shell = (title, body, foot, cls = '') => `
            <div class="stl-drawer bk-modal">
                <button type="button" class="stl-scrim" data-x aria-label="বন্ধ করুন"></button>
                <form class="bk-dialog ${cls}" role="dialog" aria-label="${esc(title)}" novalidate>
                    <div class="pd-dhead"><b>${title}</b><button type="button" class="icon-btn" data-x aria-label="বন্ধ করুন">×</button></div>
                    <div class="pd-dbody">${body}<div class="modal-error" data-form-error hidden></div></div>
                    <div class="pd-dfoot dm-foot">${foot}</div>
                </form>
            </div>`;

        function render() {
            if (!m) { box.innerHTML = ''; return; }
            if (m.kind === 'entry') {
                const t = TYPES.find((x) => x[0] === m.type);
                const after = sel.net + t[3] * m.amt;
                box.innerHTML = shell(`${esc(sel.name)} · নতুন এন্ট্রি`, `
                    <div class="dm-types">${TYPES.map(([k, l, s]) => `<button type="button" class="dm-type ${m.type === k ? 'is-on' : ''}" data-type="${k}"><b>${l}</b><small>${s}</small></button>`).join('')}</div>
                    <div class="dm-amt"><button type="button" data-step="-500">−500</button><input type="number" inputmode="numeric" min="1" value="${m.amt}" data-amt aria-label="টাকা"><button type="button" data-step="500">+500</button></div>
                    <label class="pd-lb">তারিখ<input class="pd-in" type="date" value="${m.date}" max="${new Date().toISOString().slice(0, 10)}" data-date></label>
                    <label class="pd-lb">নোট (ঐচ্ছিক)<input class="pd-in" maxlength="200" value="${esc(m.note)}" placeholder="যেমন নগদ / বিকাশ / ট্রিপ 2 · খুচরা কম" data-note></label>
                    <div class="bk-after ${after >= 0 ? 'tone-box-ok' : 'tone-box-danger'}" data-hint>এখন ${sg(sel.net)} → এন্ট্রির পর ${sg(after)}</div>`,
                `<button type="submit" class="pd-save" data-save ${m.amt > 0 ? '' : 'disabled'}>সেভ করুন · ${tk(m.amt)}</button>`);
                return;
            }
            const p = m.p;
            const edit = !!p.id;
            box.innerHTML = shell(edit ? `🚚 ${esc(p.name)} · তথ্য বদলান` : '🚚 নতুন ডেলিভারি ম্যান', `
                <label class="dm-photo">
                    <span class="dm-av dm-av-lg" style="background:#1F5FD6" data-photo-prev>${p.photo ? `<img src="${esc(p.photo)}" alt="">` : esc((p.name || '📷').slice(0, 1))}</span>
                    <span><b>${p.photo ? 'ছবি বদলান' : 'ছবি যোগ করুন'}</b><small>JPG / PNG / WebP · ৩ MB পর্যন্ত</small></span>
                    <input type="file" name="photo" accept="image/jpeg,image/png,image/webp" hidden>
                </label>
                <label class="pd-lb">নাম *<input class="pd-in" name="name" maxlength="120" value="${esc(p.name || '')}" placeholder="যেমন Salman khan" required></label>
                <label class="pd-lb">ফোন *<input class="pd-in" name="number" inputmode="tel" maxlength="30" value="${esc(p.number || '')}" placeholder="01XXX-XXXXXX" required></label>
                <div class="pd-grid">
                    <label class="pd-lb">দৈনিক মজুরি (৳) *<input class="pd-in" name="daily_wage" type="number" min="0" value="${esc(String(p.daily_wage ?? 500))}" required></label>
                    <label class="pd-lb">মাসিক বেতন (৳)<input class="pd-in" name="salary" type="number" min="0" value="${esc(String(p.salary ?? 0))}"></label>
                </div>
                ${edit ? `<label class="dm-check"><input type="checkbox" name="active" ${p.status_key !== 'inactive' ? 'checked' : ''}> চালু আছে (বন্ধ করলে অ্যাপে লগইন হবে না)</label>
                    <label class="pd-lb">নতুন পাসওয়ার্ড (বদলাতে চাইলে)<input class="pd-in" name="password" minlength="6" placeholder="খালি রাখলে আগেরটাই থাকবে"></label>`
                    : '<label class="pd-lb">পাসওয়ার্ড *<input class="pd-in" name="password" minlength="6" required placeholder="অন্তত 6 অক্ষর"></label>'}
                <label class="pd-lb">অ্যাপ PIN (4 ডিজিট, ঐচ্ছিক)<input class="pd-in" name="pin" inputmode="numeric" pattern="\d{4}" maxlength="4" autocomplete="off" placeholder="দিলে ডিফল্ট 1234 বন্ধ হবে"></label>
                <div class="lt-hint">${edit ? 'ফোন বদলালে নতুন নম্বরে অ্যাপে লগইন করতে হবে।' : 'সেভ করলে এই ফোন নম্বর আর পাসওয়ার্ডে ডেলিভারি অ্যাপে লগইন করা যাবে। আজ থেকে হাজিরা গোনা শুরু হবে।'}</div>`,
            `<button type="button" class="bk-sec" data-x>বাতিল</button><button type="submit" class="pd-save" data-save>${edit ? 'সেভ করুন' : 'ডেলিভারি ম্যান যোগ করুন'}</button>`);
        }

        // Header buttons live in the topbar (outside #dmApp)
        const onTop = (e) => {
            if (!document.body.contains(app)) { document.removeEventListener('click', onTop); return; }
            const b = e.target.closest('[data-dm-entry]');
            if (!b || !sel) return;
            m = { kind: 'entry', type: b.dataset.dmEntry, amt: 1000, date: new Date().toISOString().slice(0, 10), note: '' };
            render();
        };
        document.addEventListener('click', onTop);

        app.addEventListener('click', async (e) => {
            if (e.target.closest('[data-dm-add]')) { m = { kind: 'person', p: {} }; render(); return; }
            if (e.target.closest('[data-dm-edit]') && person) { m = { kind: 'person', p: { ...person } }; render(); return; }
            if (e.target.closest('[data-x]')) { m = null; render(); return; }
            const t = e.target.closest('[data-type]');
            if (t) { m.type = t.dataset.type; render(); return; }
            const s = e.target.closest('[data-step]');
            if (s) { m.amt = Math.max(0, m.amt + Number(s.dataset.step)); render(); return; }
            const d = e.target.closest('[data-day]');
            if (d) {
                const next = NEXT_DAY[d.dataset.st] || 'present';
                if (!window.confirm(`${H.bnDigits(d.dataset.day)}: ${DAY_BN[next]} করবেন?`)) return;
                await H.submitAction(d, null, '…', () => H.api('POST', H.url(`/partner/dsr-monitor/${sel.id}/days`), { date: d.dataset.day, status: next }));
                return;
            }
            const del = e.target.closest('[data-del-id]');
            if (del) {
                if (!window.confirm('এই এন্ট্রি মুছবেন?')) return;
                await H.submitAction(del, null, '…', () => H.api('DELETE', H.url(`/partner/dsr-monitor/entries/${del.dataset.delKind}/${del.dataset.delId}`)));
            }
        });

        app.addEventListener('change', (e) => {
            if (!e.target.matches('input[name="photo"]')) return;
            const file = e.target.files[0];
            const prev = app.querySelector('[data-photo-prev]');
            if (file && prev) prev.innerHTML = `<img src="${URL.createObjectURL(file)}" alt="">`;
        });

        const uploadPhoto = async (id, input) => {
            if (!input.files[0]) return null;
            const fd = new FormData();
            fd.append('photo', input.files[0]);
            return H.api('POST', H.url(`/partner/delivery-men/${id}/photo`), fd);
        };

        app.addEventListener('input', (e) => {
            if (!m || m.kind !== 'entry') return;
            if (e.target.matches('[data-note]')) { m.note = e.target.value; return; }
            if (e.target.matches('[data-date]')) { m.date = e.target.value; return; }
            if (!e.target.matches('[data-amt]')) return;
            m.amt = Math.max(0, Math.floor(Number(e.target.value) || 0));
            const t = TYPES.find((x) => x[0] === m.type);
            const after = sel.net + t[3] * m.amt;
            const h = app.querySelector('[data-hint]');
            h.className = `bk-after ${after >= 0 ? 'tone-box-ok' : 'tone-box-danger'}`;
            h.textContent = `এখন ${sg(sel.net)} → এন্ট্রির পর ${sg(after)}`;
            const b = app.querySelector('[data-save]');
            b.disabled = m.amt <= 0;
            b.textContent = `সেভ করুন · ${tk(m.amt)}`;
        });

        app.addEventListener('submit', async (e) => {
            const f = e.target.closest('.bk-dialog');
            if (!f || !m) return;
            e.preventDefault();
            const btn = f.querySelector('[data-save]');
            if (m.kind === 'entry') {
                await H.submitAction(btn, f, 'সেভ হচ্ছে…', () => H.api('POST', H.url(`/partner/dsr-monitor/${sel.id}/entries`), { type: m.type, amount: m.amt, date: m.date, note: m.note }));
                return;
            }
            const v = f.elements;
            const body = { name: v.name.value.trim(), number: v.number.value.trim(), daily_wage: v.daily_wage.value, salary: v.salary.value || 0 };
            if (!m.p.id) {
                await H.submitAction(btn, f, 'যোগ হচ্ছে…', async () => {
                    const res = await H.api('POST', H.url('/partner/delivery-men'), { ...body, password: v.password.value, pin: v.pin.value });
                    if (res?.dsr?.id) await uploadPhoto(res.dsr.id, v.photo);
                    return res;
                });
                return;
            }
            await H.submitAction(btn, f, 'সেভ হচ্ছে…', async () => {
                const res = await H.api('PUT', H.url(`/partner/delivery-men/${m.p.id}`), { ...body, status: v.active.checked ? 'active' : 'inactive' });
                await uploadPhoto(m.p.id, v.photo);
                if (v.password.value || v.pin.value) await H.api('POST', H.url(`/partner/delivery-men/${m.p.id}/password`), { password: v.password.value, pin: v.pin.value });
                return res;
            });
        });
    });
})();
