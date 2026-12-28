<x-panel.page-head :title="__('family_center::feature.family_report_detail')" />

<div class="pnl-card">
    <table class="pnl-table">
        <tbody>
        <tr><th>{{ __('family_center::feature.family') }}</th><td>{{ optional($report->family)->name ?: '-' }} (#{{ $report->family_id }})</td></tr>
        <tr><th>{{ __('family_center::feature.reporter') }}</th><td>{{ optional($report->user)->name }} (UID: {{ optional($report->user)->uid }})</td></tr>
        <tr><th>{{ __('family_center::feature.reason') }}</th><td>{{ __('family_center::feature.reason_' . $report->reason) }}</td></tr>
        <tr><th>{{ __('family_center::feature.details') }}</th><td>{{ $report->details ?: '-' }}</td></tr>
        <tr><th>{{ __('Created at') }}</th><td>{{ $report->created_at }}</td></tr>
        </tbody>
    </table>
</div>
<div>
    <a class="pnl-btn" href="{{ route('admin.family-reports.index') }}">{{ __('family_center::feature.back') }}</a>
</div>
