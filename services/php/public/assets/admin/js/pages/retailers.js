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
