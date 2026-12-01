(() => {
    'use strict';
    const H = window.HappyPartner;

    // Stock page: search + company / low / expiry filters
    H.registerPage(() => {
        const app = document.getElementById('stockApp');
        if (!app) return;
        const search = app.querySelector('[data-stock-search]');
        let filter = 'all';
        const apply = () => {
            const q = search.value.trim().toLowerCase();
            let shown = 0;
            app.querySelectorAll('[data-stock-row]').forEach((tr) => {
                const ok = (!q || tr.dataset.name.includes(q)) && (filter === 'all' || tr.dataset.tags.split(' ').includes(filter));
                tr.hidden = !ok;
                if (ok) shown += 1;
            });
            app.querySelector('[data-stock-empty]').hidden = shown > 0 || !app.querySelector('[data-stock-row]');
        };
        search.addEventListener('input', apply);
        app.querySelectorAll('[data-stock-filter]').forEach((b) => b.addEventListener('click', () => {
            filter = b.dataset.stockFilter;
            app.querySelectorAll('[data-stock-filter]').forEach((x) => x.classList.toggle('is-active', x === b));
            apply();
        }));
    });
})();
