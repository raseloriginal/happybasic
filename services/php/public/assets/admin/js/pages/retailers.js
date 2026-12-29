(() => {
    'use strict';

    let map = null;

    const load = (tag, attrs) => new Promise((resolve, reject) => {
        const url = attrs.src || attrs.href;
        if (document.querySelector(`[data-rp-asset="${url}"]`)) return resolve();
        const el = Object.assign(document.createElement(tag), attrs, { onload: resolve, onerror: reject });
        el.dataset.rpAsset = url;
        document.head.appendChild(el);
    });

    async function drawMap(el) {
        const d = el.dataset;
        await load('link', { rel: 'stylesheet', href: d.leafletCss });
        if (!window.L) await load('script', { src: d.leafletJs });
        if (!window.HbMapTiles) await load('script', { src: d.tilesJs });
        if (!el.isConnected || !window.L) return;
        const at = [Number(d.lat), Number(d.lng)];
        map = window.L.map(el, { scrollWheelZoom: false }).setView(at, 17);
        window.HbMapTiles.attach(map, el);
        window.L.circleMarker(at, { radius: 9, weight: 3, color: '#4f46e5', fillOpacity: 0.6 }).addTo(map);
    }

    const { api, openDrawer, showToast, showFormErrors, clearFormErrors, withButtonLoading } = window.HappyAdmin;
    const base = () => document.getElementById('rpForm').dataset.base;

    async function run(btn, method, url, body) {
        await withButtonLoading(btn, 'Saving…', () => api(method, url, body));
        window.location.reload();
    }

    document.addEventListener('click', (e) => {
        const btn = e.target.closest('[data-rp-edit], [data-rp-delete], [data-rp-restore]');
        if (!btn) return;
        const shop = JSON.parse(btn.dataset.shop);
        if (btn.hasAttribute('data-rp-edit')) {
            const form = document.getElementById('rpForm');
            clearFormErrors(form);
            Object.entries(shop).forEach(([key, value]) => { if (form.elements[key]) form.elements[key].value = value ?? ''; });
            openDrawer('rpDrawer');
            return;
        }
        const del = btn.hasAttribute('data-rp-delete');
        if (del && !window.confirm(`"${shop.name}" ডিলিট করবেন? পরে ফিরিয়ে আনা যাবে।`)) return;
        run(btn, del ? 'DELETE' : 'PATCH', `${base()}/${shop.id}${del ? '' : '/restore'}`).catch((err) => window.alert(err.message));
    });

    document.addEventListener('submit', (e) => {
        const form = e.target;
        if (form.id !== 'rpForm') return;
        e.preventDefault();
        const body = window.HappyAdmin.formPayload(form);
        run(form.querySelector('[type="submit"]'), 'PUT', `${base()}/${form.elements.id.value}`, body).catch((err) => {
            showFormErrors(form, err.errors);
            showToast(err.message);
        });
    });

    window.HappyAdmin.registerPage(() => {
        if (map) {
            map.remove();
            map = null;
        }
        const root = document.getElementById('rpProfile');
        if (!root) return;

        root.querySelectorAll('[data-rp-tab]').forEach((btn) => btn.addEventListener('click', () => {
            root.querySelectorAll('[data-rp-tab]').forEach((b) => b.classList.toggle('is-active', b === btn));
            root.querySelectorAll('[data-rp-panel]').forEach((p) => { p.hidden = p.dataset.rpPanel !== btn.dataset.rpTab; });
            map?.invalidateSize();
        }));
        root.querySelector('[data-rp-print]')?.addEventListener('click', () => window.print());

        const el = document.getElementById('rpMap');
        if (el) drawMap(el).catch((err) => console.error(err));
    });
})();
