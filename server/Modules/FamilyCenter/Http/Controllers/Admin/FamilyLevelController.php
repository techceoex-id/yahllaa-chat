<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\FamilyCenter\Entities\FamilyLevel;

class FamilyLevelController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'family-levels';

    public function index(Content $content)
    {
        return $content->title(__('family_center::feature.family_levels'))->body($this->grid());
    }

    public function create(Content $content)
    {
        return parent::create($content->title(__('family_center::feature.family_levels'))->body($this->form()));
    }

    public function edit($id, Content $content)
    {
        return parent::edit($id, $content->title(__('family_center::feature.family_levels'))->body($this->form()->edit($id)));
    }

    protected function grid()
    {
        $grid = new Grid(new FamilyLevel());

        $grid->id('ID');
        $grid->column('icon', __('family_center::feature.icon'))->image('', 50);
        $grid->column('background', __('family_center::feature.background'))->image('', 80);
        $grid->column('name', __('family_center::feature.level_name'));
        $grid->column('experience_required', __('family_center::feature.experience_required'))->display(fn ($v) => number_format((int) $v));
        $grid->column('max_members', __('family_center::feature.max_members'));
        $grid->column('max_admins', __('family_center::feature.max_admins'));
        $grid->column('sort', __('family_center::feature.sort'))->sortable();
        $grid->model()->orderBy('experience_required')->orderBy('sort')->orderBy('id');
        $grid->disableExport();

        return $grid;
    }

    protected function form()
    {
        $form = new Form(new FamilyLevel());

        $form->text('name', __('family_center::feature.level_name'))->required()->rules('required|max:100');
        $form->image('icon', __('family_center::feature.icon'))->uniqueName()->help(__('family_center::feature.icon_help'));
        $form->image('background', __('family_center::feature.background'))->uniqueName()->help(__('family_center::feature.background_help'));
        $form->number('experience_required', __('family_center::feature.experience_required'))->default(0)->min(0)->required();
        $form->number('max_members', __('family_center::feature.max_members'))->default(20)->min(1)->required();
        $form->number('max_admins', __('family_center::feature.max_admins'))->default(2)->min(0)->required();
        $form->number('sort', __('family_center::feature.sort'))->default(0)->min(0);

        return $form;
    }
}
