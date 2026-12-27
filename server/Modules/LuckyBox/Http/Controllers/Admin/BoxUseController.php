<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\LuckyBox\Entities\BoxUse;

/** Layar kotak yang sudah dilempar: pemilik, koin, penangkap, status dan waktu. Hanya baca. */
class BoxUseController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'lucky-box-uses';

    public function index(Content $content)
    {
        return $content->title(__('luckybox::feature.boxes'))->body($this->grid());
    }

    public function show($id, Content $content)
    {
        $use = BoxUse::query()
            ->with(['user', 'box', 'picks.user'])
            ->findOrFail($id);

        return $content
            ->title(__('luckybox::feature.box_detail'))
            ->body(view('luckybox::admin.box_use_show', ['use' => $use]));
    }

    protected function grid()
    {
        $grid = new Grid(new BoxUse());

        $grid->id('ID');
        $grid->column('type', __('luckybox::feature.box_type'))->display(fn ($v) => (int) $v === 0 ? __('luckybox::feature.type_normal') : __('luckybox::feature.type_super'));
        $grid->column('user_id', __('luckybox::feature.owner'))->display(fn ($v, $row) => optional($row->user)->name ? $row->user->name . ' (UID: ' . $row->user->uid . ')' : '#' . $v);
        $grid->column('venue_id', __('luckybox::feature.venue'))->display(fn ($v) => $v ? '#' . $v : __('luckybox::feature.arena'));
        $grid->column('coins', __('luckybox::feature.coins'))->display(fn ($v, $row) => number_format((int) $v) . ' (' . __('luckybox::feature.used') . ': ' . number_format((int) $row->used_coins) . ')');
        $grid->column('picks_count', __('luckybox::feature.catchers'))->display(fn ($v, $row) => (int) $row->used_num . '/' . (int) $row->users_num);
        $grid->column('is_closed', __('luckybox::feature.status'))->display(fn ($v, $row) => (int) $row->is_closed === 1
            ? __('luckybox::feature.status_closed')
            : ((int) $row->end_at < now()->timestamp ? __('luckybox::feature.status_expired') : __('luckybox::feature.status_active')));
        $grid->column('start_at', __('luckybox::feature.start_at'))->display(fn ($v) => $v ? date('Y-m-d H:i:s', (int) $v) : '-');
        $grid->column('end_at', __('luckybox::feature.end_at'))->display(fn ($v) => $v ? date('Y-m-d H:i:s', (int) $v) : '-');

        $grid->filter(function (Grid\Filter $filter): void {
            $filter->equal('type', __('luckybox::feature.box_type'))->select([
                0 => __('luckybox::feature.type_normal'),
                1 => __('luckybox::feature.type_super'),
            ]);
            $filter->equal('is_closed', __('luckybox::feature.status'))->select([
                0 => __('luckybox::feature.status_active'),
                1 => __('luckybox::feature.status_closed'),
            ]);
            $filter->equal('venue_id', __('luckybox::feature.venue'));
        });

        $grid->model()->with(['user', 'box'])->withCount('picks')->orderByDesc('id');
        $grid->disableCreateButton();
        $grid->disableExport();
        $grid->actions(function (Grid\Displayers\Actions $actions): void {
            $actions->disableDelete();
            $actions->disableEdit();
        });

        return $grid;
    }
}
