(() => {
    'use strict';
    const H = window.HappyPartner;
    const esc = H.escapeHtml;
    const REASONS = ['সীমা পার হয়ে যাবে', 'আগের বাকি শোধ হয়নি', 'এই দোকানকে বাকি দেওয়া যাবে না', 'পুরো টাকা নিতে হবে'];

    // Due asked by a DSR from the road: approve, or refuse → the delivery is cancelled and the goods come back
    H.registerPage(() => {
        const box = document.getElementById('requests');
        if (!box) return;
        if (window.location.hash === '#requests') box.scrollIntoView({ behavior: 'smooth', block: 'start' });

        const send = async (btn, id, action, body) => H.submitAction(btn, null, action === 'approve' ? 'অনুমোদন হচ্ছে…' : 'বাতিল হচ্ছে…',
            () => H.api('POST', H.url(`/partner/due-requests/${id}/${action}`), body || {}));

        function refuse(card) {
            const paid = Number(card.dataset.paid) || 0;
            document.querySelector('.dr-modal')?.remove();
            document.body.insertAdjacentHTML('beforeend', `
                <div class="stl-drawer bk-modal dr-modal">
                    <button type="button" class="stl-scrim" data-dr-close aria-label="বন্ধ"></button>
                    <form class="bk-dialog" role="dialog" aria-label="বাকি দেবেন না" novalidate>
                        <div class="pd-dhead"><span><b>বাকি দেবেন না?</b><small>${esc(card.dataset.shop)}</small></span><button type="button" data-dr-close aria-label="বন্ধ">✕</button></div>
                        <div class="pd-dbody">
                            <p class="dr-alert">এই দোকানের <b>পুরো অর্ডার বাতিল</b> হবে। DSR-কে দোকান থেকে <b>সব মাল ভ্যানে ফেরত আনতে</b> বলা হবে${paid > 0 ? `, আর দোকানকে <b>${H.formatMoney(paid)}</b> ফেরত দিতে হবে` : ''}।</p>
                            <div class="dr-reasons">${REASONS.map((r, i) => `<button type="button" class="rs-chip" data-dr-reason aria-pressed="${i === 0}">${esc(r)}</button>`).join('')}</div>
                            <label class="st-f"><span>নোট (ঐচ্ছিক)</span><input name="note" maxlength="150" placeholder="DSR দেখতে পাবে"></label>
                        </div>
                        <div class="pd-dfoot"><button type="submit" class="pd-save dr-danger">✕ বাতিল করুন · মাল ফেরত</button></div>
                    </form>
                </div>`);
            const modal = document.querySelector('.dr-modal');
            const close = () => modal.remove();
            modal.addEventListener('click', (e) => {
                if (e.target.closest('[data-dr-close]')) close();
                const r = e.target.closest('[data-dr-reason]');
                if (r) modal.querySelectorAll('[data-dr-reason]').forEach((b) => b.setAttribute('aria-pressed', String(b === r)));
            });
            modal.querySelector('form').addEventListener('submit', async (e) => {
                e.preventDefault();
                const reason = modal.querySelector('[data-dr-reason][aria-pressed="true"]')?.textContent || '';
                const note = modal.querySelector('input[name="note"]').value.trim();
                const res = await send(e.submitter || modal.querySelector('.pd-save'), card.dataset.dreq, 'reject', { note: note ? `${reason} · ${note}` : reason });
                if (res) close();
            });
        }

        box.addEventListener('click', async (e) => {
            const card = e.target.closest('[data-dreq]');
            if (!card) return;
            const ok = e.target.closest('[data-dreq-approve]');
            if (ok) {
                await send(ok, card.dataset.dreq, 'approve');
                return;
            }
            if (e.target.closest('[data-dreq-reject]')) refuse(card);
        });
    });
})();
