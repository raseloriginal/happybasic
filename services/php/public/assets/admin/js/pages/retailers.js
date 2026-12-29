(() => {
    'use strict';

    let map = null;
    let popMap = null;

    const load = (tag, attrs) => new Promise((resolve, reject) => {
        const url = attrs.src || attrs.href;
        if (document.querySelector(`[data-rp-asset="${url}"]`)) return resolve();
        const el = Object.assign(document.createElement(tag), attrs, { onload: resolve, onerror: reject });
        el.dataset.rpAsset = url;
        document.head.appendChild(el);
    });

    async function loadLeaflet(d) {
        await load('link', { rel: 'stylesheet', href: d.leafletCss });
        if (!window.L) await load('script', { src: d.leafletJs });
        if (!window.HbMapTiles) await load('script', { src: d.tilesJs });
    }

    // Instant map: one pin per shop, without leaving the page
    async function popup(points) {
        const el = document.getElementById('rpPopMap');
        openDrawer('rpMapDrawer');
        document.getElementById('rpMapTitle').textContent = points.length > 1 ? `${points.length} টি দোকান` : points[0].name;
        document.getElementById('rpMapGoogle').hidden = points.length > 1;
        document.getElementById('rpMapGoogle').href = `https://www.google.com/maps/search/?api=1&query=${points[0].lat},${points[0].lng}`;
        await loadLeaflet(el.dataset);
        if (!el.isConnected) return;
        if (popMap) popMap.remove();
        popMap = window.L.map(el);
        const bounds = window.L.latLngBounds(points.map((p) => [p.lat, p.lng]));
        popMap.fitBounds(bounds, { maxZoom: 18, padding: [50, 50] });
        window.HbMapTiles.attach(popMap, el);
        points.forEach((p) => window.L.circleMarker([p.lat, p.lng], { radius: 9, weight: 3, color: '#4f46e5', fillOpacity: 0.6 })
            .bindTooltip(window.HappyAdmin.escapeHtml(p.name), { permanent: points.length <= 12, direction: 'top' })
            .addTo(popMap));
        setTimeout(() => popMap?.invalidateSize(), 300); // the drawer slides in
    }

    async function drawMap(el) {
        const d = el.dataset;
        await loadLeaflet(d);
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
        const pin = e.target.closest('[data-rp-map]');
        if (pin) {
            popup(JSON.parse(pin.dataset.rpMap)).catch((err) => console.error(err));
            return;
        }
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

    // Tick several shops and see them on one map
    const picked = () => [...document.querySelectorAll('[data-rp-pick]:checked')];
    function refreshPickBar() {
        const bar = document.getElementById('rpPickBar');
        if (!bar) return;
        const n = picked().length;
        bar.hidden = n === 0;
        bar.querySelector('span').textContent = `${n} টি দোকান বাছাই`;
    }

    document.addEventListener('change', (e) => {
        if (e.target.matches('[data-rp-pick-all]')) {
            document.querySelectorAll('[data-rp-pick]').forEach((box) => { box.checked = e.target.checked; });
        }
        if (e.target.matches('[data-rp-pick], [data-rp-pick-all]')) refreshPickBar();
    });

    document.addEventListener('click', (e) => {
        if (e.target.closest('[data-rp-pick-map]')) {
            popup(picked().map((box) => JSON.parse(box.dataset.rpPick))).catch((err) => console.error(err));
        } else if (e.target.closest('[data-rp-pick-clear]')) {
            document.querySelectorAll('[data-rp-pick], [data-rp-pick-all]').forEach((box) => { box.checked = false; });
            refreshPickBar();
        }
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
        if (popMap) {
            popMap.remove();
            popMap = null;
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
