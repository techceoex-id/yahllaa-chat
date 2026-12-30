<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use App\Models\User;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\FamilyCenter\Entities\Family;
use Modules\FamilyCenter\Entities\FamilyReport;
use Modules\FamilyCenter\Services\FamilyCenterService;

class FamilyReportController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'family-reports';

    public function index(Content $content)
    {
        return $content->title(__('family_center::feature.family_reports'))->body($this->grid());
    }

    public function show($id, Content $content)
    {
        $report = FamilyReport::query()->with(['family', 'user'])->findOrFail($id);

        return $content
            ->title(__('family_center::feature.family_report_detail'))
            ->body(view('family_center::admin.family_report_show', ['report' => $report]));
    }

    protected function grid()
    {
        $grid = new Grid(new FamilyReport());

        $grid->id('ID');
        $grid->column('family_id', __('family_center::feature.family'))->display(function ($v) {
            $family = Family::query()->find($v);
            return $family ? $family->name : '#' . $v;
        });
        $grid->column('user_id', __('family_center::feature.reporter'))->display(function ($v) {
            $user = User::query()->find($v);
            return $user ? $user->name . ' (UID: ' . $user->uid . ')' : '#' . $v;
        });
        $grid->column('reason', __('family_center::feature.reason'))->display(fn ($v) => __('family_center::feature.reason_' . $v));
        $grid->column('details', __('family_center::feature.details'))->limit(60);
        $grid->column('created_at', __('Created at'));

        $grid->filter(function (Grid\Filter $filter): void {
            $filter->equal('reason', __('family_center::feature.reason'))->select(collect(FamilyCenterService::REPORT_REASONS)->mapWithKeys(fn ($r) => [$r => __('family_center::feature.reason_' . $r)])->all());
            $filter->equal('family_id', __('family_center::feature.family'));
        });

        $grid->model()->with(['family', 'user'])->orderByDesc('id');
        $grid->disableCreateButton();
        $grid->disableExport();
        $grid->actions(function (Grid\Displayers\Actions $actions): void {
            $actions->disableDelete();
            $actions->disableEdit();
        });

        return $grid;
    }
}
