(() => {
    'use strict';
    const H = window.HappyPartner;

    // Settings: business info (+ logo preview) and company on/off switches
    H.registerPage(() => {
        const app = document.getElementById('settingsApp');
        if (!app) return;
        const form = document.getElementById('stInfo');
        const box = form.querySelector('.st-logo-box');
        const file = form.querySelector('input[name="logo"]');
        let removeLogo = false;

        file.addEventListener('change', () => {
            const f = file.files[0];
            if (!f) return;
            removeLogo = false;
            box.classList.add('has-img');
            box.querySelector('img, span')?.remove();
            const img = new Image();
            img.alt = 'লোগো';
            img.src = URL.createObjectURL(f);
            box.append(img);
        });

        form.querySelector('[data-remove-logo]')?.addEventListener('click', (e) => {
            removeLogo = true;
            file.value = '';
            box.classList.remove('has-img');
            box.querySelector('img')?.remove();
            box.insertAdjacentHTML('beforeend', '<span>লোগো<br>আপলোড</span>');
            e.currentTarget.remove();
        });

        form.addEventListener('submit', async (e) => {
            e.preventDefault();
            form.querySelectorAll('[data-error-for]').forEach((el) => { el.textContent = ''; });
            const fd = new FormData(form);
            if (!file.files[0]) fd.delete('logo');
            if (removeLogo) fd.append('remove_logo', '1');
            const btn = form.querySelector('[type="submit"]');
            try {
                const res = await H.withButtonLoading(btn, 'সেভ হচ্ছে…', () => H.api('POST', H.url('/partner/settings/info'), fd));
                H.showToast(res.message);
                setTimeout(() => window.location.reload(), 500);
            } catch (err) {
                Object.entries(err.errors || {}).forEach(([k, v]) => {
                    const el = form.querySelector(`[data-error-for="${k}"]`);
                    if (el) el.textContent = [].concat(v)[0];
                });
                H.showToast(err.message);
            }
        });

        app.addEventListener('click', async (e) => {
            const sw = e.target.closest('[data-co]');
            if (!sw || sw.disabled) return;
            sw.disabled = true;
            try {
                const res = await H.api('POST', H.url(`/partner/settings/companies/${sw.dataset.co}/toggle`), {});
                sw.setAttribute('aria-pressed', String(res.on));
                sw.closest('.st-co').classList.toggle('is-off', !res.on);
                const n = app.querySelectorAll('[data-co][aria-pressed="true"]').length;
                app.querySelector('[data-on-count]').textContent = `${H.bnDigits(n)}টি চালু`;
                H.showToast(res.message);
            } catch (err) {
                H.showToast(err.message);
            } finally {
                sw.disabled = false;
            }
        });
    });
})();
