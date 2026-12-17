(() => {
    'use strict';

    const qs = (sel, root = document) => root.querySelector(sel);
    const qsa = (sel, root = document) => Array.from(root.querySelectorAll(sel));

    function esc(s) {
        return String(s ?? '').replace(/[&<>"']/g, (c) => ({
            '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
        }[c]));
    }

    function isBotName(name) {
        return /^yapb[_.]/i.test(name) || /\[BOT\]/i.test(name);
    }

    function renderPlayers(list) {
        const humans = (list || []).filter((p) => p && String(p.name || '').trim() !== '' && !isBotName(p.name));
        if (!humans.length) {
            return '<div class="live-empty">Trenutno nema ljudi na serveru (samo botovi ili je server prazan).</div>';
        }
        let html = '<ul class="live-player-list">';
        for (const p of humans) {
            html += '<li><span class="live-player-name">' + esc(p.name) + '</span>'
                + '<span class="live-player-meta">' + esc(p.time_fmt || '') + ' | ' + esc(p.score ?? 0) + ' fragova</span></li>';
        }
        html += '</ul>';
        return html;
    }

    function applyLive(d) {
        const badge = qs('[data-live="badge"]');
        if (badge) {
            badge.textContent = d.online ? 'ONLINE' : 'OFFLINE';
            badge.classList.toggle('status-online', !!d.online);
            badge.classList.toggle('status-offline', !d.online);
        }
        const map = qs('[data-live="map"]');
        if (map) map.textContent = d.online ? (d.map || '-') : '-';
        const players = qs('[data-live="players"]');
        if (players) players.textContent = d.online ? `${d.players}/${d.maxplayers}` : '0/0';
        const humans = qs('[data-live="humans"]');
        if (humans) humans.textContent = d.online ? String(d.humans) : '0';
        const bots = qs('[data-live="bots"]');
        if (bots) {
            bots.textContent = d.online && d.bots > 0 ? `+ ${d.bots} botova` : '';
        }
        const name = qs('[data-live="name"]');
        if (name && d.online && d.name) name.textContent = d.name;
        const updated = qs('[data-live="updated"]');
        if (updated) {
            const now = new Date();
            updated.textContent = 'Osvezeno: ' + now.toLocaleTimeString('sr-RS');
        }
        const card = qs('[data-live-card]');
        if (card) card.classList.toggle('is-offline', !d.online);
        const list = qs('[data-live="players-list"]');
        if (list) list.innerHTML = d.online ? renderPlayers(d.player_list) : '<div class="live-empty">Server je trenutno offline.</div>';
        const address = qs('[data-live="address"]');
        if (address && d.online && d.address) {
            address.textContent = d.address;
            qsa('[data-copy]').forEach((btn) => { btn.dataset.copy = d.address; });
        }
    }

    async function refreshLive() {
        try {
            const res = await fetch('api.php', { cache: 'no-store' });
            if (!res.ok) throw new Error('HTTP ' + res.status);
            const data = await res.json();
            applyLive(data);
        } catch (e) {
            const card = qs('[data-live-card]');
            if (card) card.classList.add('is-offline');
            const badge = qs('[data-live="badge"]');
            if (badge) { badge.textContent = 'OFFLINE'; badge.classList.add('status-offline'); badge.classList.remove('status-online'); }
        }
    }

    function initCopy() {
        qsa('[data-copy]').forEach((btn) => {
            btn.addEventListener('click', async () => {
                const text = btn.dataset.copy || '';
                if (!text) return;
                try {
                    await navigator.clipboard.writeText(text);
                    const old = btn.textContent;
                    btn.textContent = 'Kopirano!';
                    setTimeout(() => { btn.textContent = old; }, 1200);
                } catch (e) {
                    window.prompt('Kopiraj adresu:', text);
                }
            });
        });
    }

    function initAdminAutoRefresh() {
        const tbody = qs('#admin-player-rows');
        if (!tbody) return;
        let busy = false;
        async function refreshAdminPlayers() {
            if (busy || document.hidden) return;
            const active = document.activeElement;
            if (active && active.closest && active.closest('#admin-players')) return;
            busy = true;
            try {
                const res = await fetch('admin.php?ajax=players&t=' + Date.now(), {
                    cache: 'no-store',
                    headers: { 'X-Requested-With': 'fetch' }
                });
                if (res.ok) {
                    const html = await res.text();
                    if (html.trim() !== '') tbody.innerHTML = html;
                    const note = qs('[data-live="updated"]');
                    if (note) note.textContent = 'Osvezeno: ' + new Date().toLocaleTimeString('sr-RS');
                }
            } catch (e) { /* ignore */ }
            busy = false;
        }
        setInterval(refreshAdminPlayers, 8000);
    }

    function initAutoSubmit() {
        qsa('[data-autosubmit]').forEach((el) => {
            el.addEventListener('change', () => {
                if (el.form) el.form.submit();
            });
        });
    }

    document.addEventListener('DOMContentLoaded', () => {
        initCopy();
        if (qs('[data-live-card]')) {
            refreshLive();
            setInterval(refreshLive, 15000);
        }
        initAdminAutoRefresh();
        initAutoSubmit();
    });
})();
