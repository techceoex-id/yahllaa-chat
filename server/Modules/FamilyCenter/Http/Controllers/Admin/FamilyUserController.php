<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use App\Models\User;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\FamilyCenter\Entities\Family;
use Modules\FamilyCenter\Entities\FamilyMember;
use Modules\FamilyCenter\Services\FamilyCenterService;

class FamilyUserController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'family-users';

    public function index(Content $content)
    {
        return $content->title(__('family_center::feature.family_users'))->body($this->grid());
    }

    public function show($id, Content $content)
    {
        $member = FamilyMember::query()->with(['user', 'family.level'])->findOrFail($id);

        return $content
            ->title(__('family_center::feature.family_user_detail'))
            ->body(view('family_center::admin.family_user_show', ['member' => $member]));
    }

    protected function grid()
    {
        $grid = new Grid(new FamilyMember());

        $grid->id('ID');
        $grid->column('user_id', __('family_center::feature.user'))->display(function ($v) {
            $user = User::query()->find($v);
            return $user ? $user->name . ' (UID: ' . $user->uid . ')' : '#' . $v;
        });
        $grid->column('family_id', __('family_center::feature.family'))->display(function ($v) {
            $family = Family::query()->find($v);
            return $family ? $family->name : '#' . $v;
        });
        $grid->column('role', __('family_center::feature.role'))->display(fn ($v) => __('family_center::feature.role_' . FamilyCenterService::roleName((int) $v)));
        $grid->column('joined_at', __('family_center::feature.joined_at'));
        $grid->column('created_at', __('Created at'));

        $grid->filter(function (Grid\Filter $filter): void {
            $filter->equal('family_id', __('family_center::feature.family'));
            $filter->equal('role', __('family_center::feature.role'))->select([
                FamilyMember::ROLE_OWNER => __('family_center::feature.role_owner'),
                FamilyMember::ROLE_ADMIN => __('family_center::feature.role_admin'),
                FamilyMember::ROLE_MEMBER => __('family_center::feature.role_member'),
            ]);
        });

        $grid->model()->with(['user', 'family'])->orderByDesc('id');
        $grid->disableCreateButton();
        $grid->disableExport();
        $grid->actions(function (Grid\Displayers\Actions $actions): void {
            $actions->disableDelete();
            $actions->disableEdit();
        });

        return $grid;
    }
}
