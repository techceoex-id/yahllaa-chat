<?php

declare(strict_types=1);

namespace Modules\LuckyBox\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Encore\Admin\Show;
use Modules\LuckyBox\Entities\Box;

/** Layar jenis kotak Lucky Box: nama, tipe Normal/Super, koin, jumlah penangkap, gambar dan durasi. */
class BoxTypeController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'lucky-boxes';

    public function index(Content $content)
    {
        return $content->title(__('luckybox::feature.box_types'))->body($this->grid());
    }

    public function create(Content $content)
    {
        return parent::create($content->title(__('luckybox::feature.box_types'))->body($this->form()));
    }

    public function edit($id, Content $content)
    {
        return parent::edit($id, $content->title(__('luckybox::feature.box_types'))->body($this->form()->edit($id)));
    }

    public function show($id, Content $content)
    {
        return parent::show($id, $content->title(__('luckybox::feature.box_types'))->body($this->detail($id)));
    }

    protected function grid()
    {
        $grid = new Grid(new Box());

        $grid->id('ID');
        $grid->column('image', __('luckybox::feature.picture'))->image('', 60);
        $grid->column('name', __('luckybox::feature.name_label'));
        $grid->column('type', __('luckybox::feature.box_type'))->display(fn ($v) => (int) $v === 0 ? __('luckybox::feature.type_normal') : __('luckybox::feature.type_super'));
        $grid->column('coins', __('luckybox::feature.coins'))->display(fn ($v) => number_format((int) $v));
        $grid->column('users_num', __('luckybox::feature.catchers'))->display(fn ($v) => number_format((int) $v));
        $grid->column('duration_minutes_text', __('luckybox::feature.duration_minutes'));
        $grid->column('quantities_text', __('luckybox::feature.users_list'));
        $grid->column('enabled', __('luckybox::feature.enabled'))->display(fn ($v) => $v ? __('luckybox::feature.yes') : __('luckybox::feature.no'));
        $grid->column('sort', __('luckybox::feature.sort'))->sortable();
        $grid->column('created_at', __('Created at'));

        $grid->filter(function (Grid\Filter $filter): void {
            $filter->equal('type', __('luckybox::feature.box_type'))->select([
                0 => __('luckybox::feature.type_normal'),
                1 => __('luckybox::feature.type_super'),
            ]);
            $filter->equal('enabled', __('luckybox::feature.enabled'))->select([
                1 => __('luckybox::feature.yes'),
                0 => __('luckybox::feature.no'),
            ]);
        });

        $grid->model()->with('quantities')->orderBy('sort')->orderBy('id');
        $grid->disableExport();

        return $grid;
    }

    protected function detail($id)
    {
        $show = new Show(Box::query()->findOrFail($id));

        $show->field('id', 'ID');
        $show->field('image', __('luckybox::feature.picture'))->image('', 200);
        $show->field('name', __('luckybox::feature.name_label'));
        $show->field('type', __('luckybox::feature.box_type'))->as(fn ($v) => (int) $v === 0 ? __('luckybox::feature.type_normal') : __('luckybox::feature.type_super'));
        $show->field('coins', __('luckybox::feature.coins'));
        $show->field('users_num', __('luckybox::feature.catchers'));
        $show->field('duration_minutes_text', __('luckybox::feature.duration_minutes'));
        $show->field('quantities_text', __('luckybox::feature.users_list'));
        $show->field('enabled', __('luckybox::feature.enabled'))->as(fn ($v) => $v ? __('luckybox::feature.yes') : __('luckybox::feature.no'));
        $show->field('sort', __('luckybox::feature.sort'));
        $show->field('created_at', __('Created at'));

        return $show;
    }

    protected function form()
    {
        $form = new Form(new Box());

        $form->text('name', __('luckybox::feature.name_label'))->required()->rules('required|max:100');
        $form->select('type', __('luckybox::feature.box_type'))->options([
            0 => __('luckybox::feature.type_normal'),
            1 => __('luckybox::feature.type_super'),
        ])->default(0)->required()->help(__('luckybox::feature.type_help'));
        $form->number('coins', __('luckybox::feature.coins'))->default(10000)->min(1)->required();
        $form->number('users_num', __('luckybox::feature.catchers'))->default(10)->min(1)->required()->help(__('luckybox::feature.catchers_help'));
        $form->number('duration_minutes', __('luckybox::feature.duration_minutes'))->default(1440)->min(1)->max(43200)->required()->help(__('luckybox::feature.duration_minutes_help'));
        $form->hasMany('quantities', __('luckybox::feature.users_list'), function (Form\NestedForm $form): void {
            $form->number('users_num', __('luckybox::feature.quantity_value'))->min(1)->required()->help(__('luckybox::feature.users_list_help'));
        });
        $form->image('image', __('luckybox::feature.picture'))->uniqueName()->help(__('luckybox::feature.picture_help'));
        $form->switch('enabled', __('luckybox::feature.enabled'))->default(1);
        $form->number('sort', __('luckybox::feature.sort'))->default(0)->min(0);

        return $form;
    }
}
