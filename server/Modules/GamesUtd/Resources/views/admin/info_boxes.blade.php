<x-panel.stat-grid size="sm">
    {!! new \App\Admin\Widgets\InfoBox(__('Total Played'), 'gamepad', 'aqua', null, number_format($totals->total_played ?? 0, 2)) !!}
    {!! new \App\Admin\Widgets\InfoBox(__('Total Loss'), 'times-circle', 'red', null, number_format($totals->total_loss ?? 0, 2)) !!}
    {!! new \App\Admin\Widgets\InfoBox(__('Total Win'), 'trophy', 'orange', null, number_format($totals->total_win ?? 0, 2)) !!}
    {!! new \App\Admin\Widgets\InfoBox(__('App Profit'), 'dollar', 'green', null, number_format($totals->app_profit ?? 0, 2)) !!}
</x-panel.stat-grid>
