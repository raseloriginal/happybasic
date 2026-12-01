(() => {
    'use strict';
    const H = window.HappyPartner;

    // Bank page: new deposit (company → lot → method → amount), ledger filter, delete
    H.registerPage(() => {
        const form = document.getElementById('bankForm');
        if (!form) return;
        const cos = JSON.parse(form.dataset.companies);
        const st = { co: Number(form.dataset.selected), lot: null, method: 'bank' };
        const money = (n) => H.formatMoney(Math.abs(n));
        const company = () => cos.find((c) => c.id === st.co) || cos[0];
        const lot = () => company().lots.find((l) => l.id === st.lot) || null;
        // Oldest lot still owed; if all are paid, the newest lot (extra money stays as advance on it).
        const firstOpen = () => [...company().lots].reverse().find((l) => l.due > 0)?.id ?? company().lots[0]?.id ?? null;

        const result = () => {
            const amt = Number(form.elements.amount.value) || 0;
            const l = lot();
            const due = l ? l.due : null;
            let tone = 'neutral';
            let ic;
            let t;
            let sub = '';
            if (!amt) { ic = '✏️'; t = 'টাকার অঙ্ক লিখুন'; sub = due !== null ? `এই লটে এখনো দিতে হবে ${money(due)}` : ''; }
            else if (due === null) { tone = 'ok'; ic = '✓'; t = `${money(amt)} জমা হবে`; sub = 'পুরনো বাকি লট থেকে আগে কাটবে'; }
            else if (Math.abs(amt - due) < 0.005) { tone = 'ok'; ic = '✓'; t = 'ঠিক ঠিক! লট পুরো শোধ হবে'; sub = `দিতে হবে ${money(due)} · দিলেন ${money(amt)}`; }
            else if (amt > due) { tone = 'info'; ic = '⬆'; t = `${money(amt - due)} বেশি দিচ্ছেন — অগ্রিম থাকবে`; sub = `দিতে হবে ${money(due)} · দিলেন ${money(amt)} · পরের লটে কাটা যাবে`; }
            else { tone = 'warn'; ic = '⏳'; t = `${money(due - amt)} কম — এটা বাকি থাকবে`; sub = `দিতে হবে ${money(due)} · দিলেন ${money(amt)}`; }
            const box = form.querySelector('[data-bank-result]');
            box.className = `bank-result tone-box-${tone}`;
            box.innerHTML = `<span class="bank-result-ic">${ic}</span><span><b>${t}</b>${sub ? `<span>${sub}</span>` : ''}</span>`;
            form.querySelector('[data-bank-save]').textContent = amt ? `জমা সেভ করুন · ${money(amt)}` : 'জমা সেভ করুন';
        };

        const render = () => {
            form.querySelector('[data-bank-cos]').innerHTML = cos.map((c) => `<button type="button" class="chip ${c.id === st.co ? 'is-active' : ''}" data-co="${c.id}">${H.escapeHtml(c.name)}</button>`).join('');
            const opt = (id, main, sub, right) => `<button type="button" class="bank-lot-opt ${id === st.lot ? 'is-active' : ''}" data-lot="${id ?? ''}">
                <span class="bank-radio"></span><span class="bank-lot-opt-main"><b>${main}</b><span class="muted small">${sub}</span></span>${right}</button>`;
            form.querySelector('[data-bank-lots]').innerHTML = company().lots.map((l) => opt(l.id, H.escapeHtml(H.bnDigits(l.code)),
                `${H.escapeHtml(l.date)} · দাম ${money(l.price)}`,
                `<span class="bank-lot-opt-due"><span class="muted small">এখনো দিতে হবে</span><b>${money(l.due)}</b></span>`)).join('')
                + (company().lots.length ? '' : opt(null, 'এখনো কোনো লট নেই', 'জমাটা অগ্রিম হিসেবে থাকবে, পরের লটে কাটবে', ''));
            form.querySelectorAll('[data-bank-method]').forEach((b) => b.classList.toggle('is-active', b.dataset.bankMethod === st.method));
            result();
        };

        form.addEventListener('click', (e) => {
            const co = e.target.closest('[data-co]');
            const lb = e.target.closest('[data-lot]');
            const mb = e.target.closest('[data-bank-method]');
            if (co) { st.co = Number(co.dataset.co); st.lot = firstOpen(); }
            else if (lb) st.lot = lb.dataset.lot ? Number(lb.dataset.lot) : null;
            else if (mb) st.method = mb.dataset.bankMethod;
            else return;
            render();
        });
        form.elements.amount.addEventListener('input', result);

        document.querySelector('[data-bank-open]')?.addEventListener('click', () => {
            st.co = Number(form.dataset.selected);
            st.lot = firstOpen();
            form.elements.amount.value = '';
            render();
            H.openModal('bankModal');
        });

        form.addEventListener('submit', (e) => {
            e.preventDefault();
            const f = form.elements;
            H.submitAction(form.querySelector('[data-bank-save]'), form, 'সেভ হচ্ছে…', () => H.api('POST', H.url('/partner/company-ledger'), {
                company_id: st.co, type: 'payment', lot_id: st.lot, method: st.method,
                amount: f.amount.value, date: f.date.value, note: f.note.value,
            }));
        });

        const ledger = document.getElementById('bankLedger');
        ledger?.addEventListener('click', async (e) => {
            const fb = e.target.closest('[data-bank-filter]');
            if (fb) {
                ledger.querySelectorAll('[data-bank-filter]').forEach((b) => b.classList.toggle('is-active', b === fb));
                ledger.querySelectorAll('tbody tr').forEach((tr) => { tr.hidden = fb.dataset.bankFilter !== 'all' && tr.dataset.kind !== fb.dataset.bankFilter; });
                return;
            }
            const del = e.target.closest('[data-delete-ledger]');
            if (!del || !window.confirm('এই এন্ট্রি মুছবেন?')) return;
            await H.submitAction(del, null, 'মুছে ফেলা হচ্ছে…', () => H.api('DELETE', H.url(`/partner/company-ledger/${del.dataset.deleteLedger}`)));
        });
    });
})();
