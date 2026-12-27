(() => {
    'use strict';
    const H = window.HappyPartner;

    const load = (src, ready) => new Promise((ok, fail) => {
        if (ready()) { ok(); return; }
        const s = document.createElement('script');
        s.src = src;
        s.onload = ok;
        s.onerror = () => { s.remove(); fail(new Error(src)); };
        document.head.appendChild(s);
    });

    async function shopMap(el) {
        if (!document.querySelector('link[data-leaflet]')) {
            const l = document.createElement('link');
            l.rel = 'stylesheet';
            l.href = el.dataset.leafletCss;
            l.dataset.leaflet = '1';
            document.head.appendChild(l);
            await new Promise((ok) => { l.onload = l.onerror = ok; });
        }
        await load(el.dataset.leafletJs, () => !!window.L);
        await load(el.dataset.tilesJs, () => !!window.HbMapTiles);
        if (!el.isConnected) return;
        const points = JSON.parse(el.dataset.points);
        const max = Math.max(1, ...points.map((p) => p.v));
        const map = window.L.map(el);
        map.fitBounds(points.map((p) => [p.lat, p.lng]), { padding: [30, 30], maxZoom: 16 });
        points.forEach((p) => {
            window.L.circleMarker([p.lat, p.lng], { radius: 6 + 16 * Math.sqrt(p.v / max), color: '#1F5FD6', weight: 1, fillOpacity: 0.4 })
                .bindPopup(`<b>${H.escapeHtml(p.n)}</b><br>${H.escapeHtml(p.t)}`)
                .addTo(map);
        });
        window.HbMapTiles.attach(map, el);
    }

    // Analytics page: table search + click-to-sort, shop map
    H.registerPage(() => {
        document.querySelectorAll('[data-an-table]').forEach((box) => {
            const body = box.querySelector('tbody');
            box.querySelector('[data-an-search]').addEventListener('input', (e) => {
                const q = e.target.value.trim().toLowerCase();
                [...body.rows].forEach((tr) => { tr.hidden = !!q && !tr.cells[0].textContent.toLowerCase().includes(q); });
            });
            box.querySelectorAll('th').forEach((th, i) => th.addEventListener('click', () => {
                // first click: names A-Z, numbers biggest first
                const dir = th.dataset.dir ? -th.dataset.dir : (i ? -1 : 1);
                box.querySelectorAll('th').forEach((h) => delete h.dataset.dir);
                th.dataset.dir = dir;
                [...body.rows]
                    .sort((a, b) => dir * a.cells[i].dataset.v.localeCompare(b.cells[i].dataset.v, 'bn', { numeric: true }))
                    .forEach((tr) => body.appendChild(tr));
            }));
        });

        const el = document.getElementById('anMap');
        if (el) shopMap(el).catch(() => H.showToast('ম্যাপ লোড হয়নি। পেজ রিলোড করুন।'));
    });
})();
