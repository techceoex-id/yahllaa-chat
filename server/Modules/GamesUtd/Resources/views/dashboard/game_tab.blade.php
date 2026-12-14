<x-panel.stat-grid size="sm">
    <x-panel.stat-card :label="__('Active Players Today')" value="0" icon="fa-solid fa-users" :value-attrs="['data-gamestat' => 'today.active_players']" />
    <x-panel.stat-card :label="__('Total Played Today')" value="0" icon="fa-solid fa-coins" :value-attrs="['data-gamestat' => 'today.total_played']" />
    <x-panel.stat-card :label="__('Total Loss Today')" value="0" icon="fa-solid fa-arrow-trend-down" :value-attrs="['data-gamestat' => 'today.total_loss']" />
    <x-panel.stat-card :label="__('Total Win Today')" value="0" icon="fa-solid fa-arrow-trend-up" :value-attrs="['data-gamestat' => 'today.total_win']" />
    
</x-panel.stat-grid>

<x-panel.stat-grid size="sm">
    <x-panel.stat-card :label="__('App Profit')" value="0" icon="fa-solid fa-gamepad" id="app_profit" :value-attrs="['id' => 'appProfit']" />
    <x-panel.stat-card :label="__('Total Played')" value="0" icon="fa-solid fa-layer-group" :value-attrs="['data-gamestat' => 'total.total_played']" />
    <x-panel.stat-card :label="__('Total Loss')" value="0" icon="fa-solid fa-arrow-trend-down" :value-attrs="['data-gamestat' => 'total.total_loss']" />
    <x-panel.stat-card :label="__('Total Win')" value="0" icon="fa-solid fa-arrow-trend-up" :value-attrs="['data-gamestat' => 'total.total_win']" />
    
</x-panel.stat-grid>

<div class="pnl-cardgrid">
    @foreach ([
        ['top-games-today-body', 'fa fa-gamepad', 'Top Games Today', 'Game'],
        ['top-games-total-body', 'fa fa-trophy', 'Top Games All Time', 'Game'],
        ['top-players-today-body', 'fa fa-user', 'Top Players Today', 'User'],
    ] as [$bodyId, $icon, $title, $who])
        <x-panel.table :title="__($title)">
            <table class="pnl-table">
                <thead>
                    <tr>
                        <th>#</th>
                        <th>{{ __($who) }}</th>
                        <th>{{ __('Total Played') }}</th>
                    </tr>
                </thead>
                <tbody id="{{ $bodyId }}"></tbody>
            </table>
        </x-panel.table>
    @endforeach
</div>

<script>
    (function () {
        const prefix = @json($statsBase);
        const emptyRow = (cols) =>
            `<tr><td colspan="${cols}" class="pnl-t-muted">{{ __('No data') }}</td></tr>`;

        const escapeHtml = (text) => {
            const div = document.createElement('div');
            div.textContent = text == null ? '' : String(text);
            return div.innerHTML;
        };

        const getJson = (path) => fetch(prefix + path, { headers: { 'X-Requested-With': 'XMLHttpRequest', 'Accept': 'application/json' }, credentials: 'same-origin' })
            .then((response) => {
                if (!response.ok) throw new Error(String(response.status));
                return response.json();
            });

        function setStat(path, value) {
            const el = document.querySelector('[data-gamestat="' + path + '"]');
            if (el) el.textContent = Number(value || 0).toLocaleString();
        }

        function gameEntityRow(index, name, image, played) {
            return `
                <tr>
                    <td>${index + 1}</td>
                    <td>
                        <span class="pnl-ucell"><img class="pnl-ucell__av" src="${image}" alt=""><span><bdi class="pnl-ucell__name">${escapeHtml(name)}</bdi></span></span>
                    </td>
                    <td><span class="pnl-badge pnl-badge--accent">${Number(played).toLocaleString()}</span></td>
                </tr>`;
        }

        function renderList(bodyId, rows, isUser) {
            const tbody = document.getElementById(bodyId);
            if (!tbody) return;
            if (!rows || rows.length === 0) {
                tbody.innerHTML = emptyRow(3);
                return;
            }
            tbody.innerHTML = rows.map((r, i) =>
                gameEntityRow(i, isUser ? r.name : r.game_name, isUser ? r.avatar_url : r.game_image, r.total_played)
            ).join('');
        }

        // Runs only when the Game tab is opened. The in-flight guard keeps repeated clicks from sending duplicate
        // requests.
        let gameStatsInFlight = false;

        window.updateGameStats = function () {
            if (gameStatsInFlight) return;
            gameStatsInFlight = true;

            const summary = getJson('/statistics/game-summary').then((data) => {
                document.getElementById('appProfit').textContent = Number((data.total && data.total.app_profit) || 0).toLocaleString();
                if (data.today) {
                    setStat('today.active_players', data.today.active_players);
                    setStat('today.total_played', data.today.total_played);
                    setStat('today.total_loss', data.today.total_loss);
                    setStat('today.total_win', data.today.total_win);
                }
                if (data.total) {
                    setStat('total.total_played', data.total.total_played);
                    setStat('total.total_loss', data.total.total_loss);
                    setStat('total.total_win', data.total.total_win);
                }
            }).catch(() => {
                document.getElementById('appProfit').textContent = @json(__('Error'));
            });

            const topGames = getJson('/statistics/game-top-games').then((data) => {
                renderList('top-games-today-body', data.today, false);
                renderList('top-games-total-body', data.total, false);
            }).catch(() => {
                renderList('top-games-today-body', [], false);
                renderList('top-games-total-body', [], false);
            });

            const topUsers = getJson('/statistics/game-top-users').then((data) => {
                renderList('top-players-today-body', data, true);
            }).catch(() => {
                renderList('top-players-today-body', [], true);
            });

            Promise.all([summary, topGames, topUsers]).finally(() => {
                gameStatsInFlight = false;
            });
        };

        // Called by the dashboard's tab switcher.
        window.dashboardTabInit = window.dashboardTabInit || {};
        window.dashboardTabInit.game = function () {
            if (typeof window.updateGameStats === 'function') window.updateGameStats();
        };
    })();
</script>

