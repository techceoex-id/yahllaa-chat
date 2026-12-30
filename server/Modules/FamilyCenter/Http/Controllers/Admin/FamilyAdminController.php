<?php

declare(strict_types=1);

namespace Modules\FamilyCenter\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use App\Models\User;
use Encore\Admin\Auth\Permission;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Modules\FamilyCenter\Entities\Family;
use Modules\FamilyCenter\Entities\FamilyLevel;
use Modules\FamilyCenter\Entities\FamilyMember;
use Modules\FamilyCenter\Services\FamilyCenterService;

class FamilyAdminController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'families';

    public function index(Content $content)
    {
        return $content->title(__('family_center::feature.families'))->body($this->grid());
    }

    public function create(Content $content)
    {
        return parent::create($content->title(__('family_center::feature.families'))->body($this->form()));
    }

    public function edit($id, Content $content)
    {
        return parent::edit($id, $content->title(__('family_center::feature.families'))->body($this->form()->edit($id)));
    }

    public function show($id, Content $content)
    {
        $family = Family::query()->with(['owner', 'level', 'members.user'])->withCount('members')->findOrFail($id);

        return $content
            ->title(__('family_center::feature.family_detail'))
            ->body(view('family_center::admin.family_show', ['family' => $family]));
    }

    protected function grid()
    {
        $grid = new Grid(new Family());

        $grid->id('ID');
        $grid->column('image', __('family_center::feature.picture'))->image('', 60);
        $grid->column('name', __('family_center::feature.name_label'));
        $grid->column('owner_id', __('family_center::feature.owner'))->display(function ($v) {
            $owner = User::query()->find($v);
            return $owner ? $owner->name . ' (UID: ' . $owner->uid . ')' : '#' . $v;
        });
        $grid->column('level_id', __('family_center::feature.level'))->display(function ($v) {
            $level = FamilyLevel::query()->find($v);
            return $level ? $level->name : __('family_center::feature.default_level');
        });
        $grid->column('experience', __('family_center::feature.experience'))->display(fn ($v) => number_format((int) $v));
        $grid->column('members_count', __('family_center::feature.members'))->display(fn ($v) => number_format((int) $v));
        $grid->column('created_at', __('Created at'));

        $grid->filter(function (Grid\Filter $filter): void {
            $filter->like('name', __('family_center::feature.name_label'));
            $filter->equal('owner_id', __('family_center::feature.owner'));
        });

        $grid->model()->with(['owner', 'level'])->withCount('members')->orderByDesc('id');
        $grid->disableExport();
        $grid->actions(function (Grid\Displayers\Actions $actions): void {
            $actions->disableDelete();
        });

        return $grid;
    }

    protected function form()
    {
        $form = new Form(new Family());

        $form->text('name', __('family_center::feature.name_label'))->required()->rules('required|max:100');
        $form->select('owner_id', __('family_center::feature.owner'))->options(function ($id) {
            $user = User::find($id);

            return $user ? [$user->id => $user->name . ' (UID: ' . $user->uid . ')'] : [];
        })->ajax('/api/search/users3', 'id', 'name')->rules('required|integer|exists:users,id');
        $form->textarea('intro', __('family_center::feature.intro'))->rules('max:500');
        $form->textarea('notice', __('family_center::feature.notice'))->rules('max:500');
        $form->image('image', __('family_center::feature.picture'))->uniqueName();
        $form->number('experience', __('family_center::feature.experience'))->default(0)->min(0);
        $form->select('level_id', __('family_center::feature.level'))->options(FamilyLevel::query()->orderBy('experience_required')->pluck('name', 'id'));

        return $form;
    }

    public function removeMember(Request $request, int $id, int $userId): RedirectResponse
    {
        Permission::check('kick-family-member');
        $target = FamilyMember::query()->where('family_id', $id)->where('user_id', $userId)->first();
        if (! $target) {
            return back()->with('error', __('family_center::feature.not_member'));
        }
        if ((int) $target->role === FamilyMember::ROLE_OWNER) {
            return back()->with('error', __('family_center::feature.owner_cannot_remove'));
        }
        DB::transaction(function () use ($target, $userId): void {
            $target->delete();
            DB::table('users')->where('id', $userId)->update(['family_id' => null]);
        });

        return back()->with('success', __('family_center::feature.member_removed'));
    }

    public function setRole(Request $request, int $id, int $userId): RedirectResponse
    {
        Permission::check('toggle-family-admin');
        $data = $request->validate(['role' => ['required', 'string', 'in:admin,member']]);
        $target = FamilyMember::query()->where('family_id', $id)->where('user_id', $userId)->first();
        if (! $target) {
            return back()->with('error', __('family_center::feature.not_member'));
        }
        if ((int) $target->role === FamilyMember::ROLE_OWNER) {
            return back()->with('error', __('family_center::feature.owner_role_fixed'));
        }
        $target->role = $data['role'] === 'admin' ? FamilyMember::ROLE_ADMIN : FamilyMember::ROLE_MEMBER;
        $target->save();

        return back()->with('success', __('family_center::feature.role_updated'));
    }
}
