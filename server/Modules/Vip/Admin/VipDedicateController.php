<?php

namespace Modules\Vip\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Illuminate\Support\Carbon;
use Modules\Vip\Models\VipBagItem;
use Modules\Vip\Services\VipService;

/** Giving a VIP to a user without a payment: the level, the days, and the row lands in the bag. */
class VipDedicateController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'vip-dedicate';

    public function index(Content $content)
    {
        return $content->title('VIP Dedicate')->body($this->grid());
    }

    public function create(Content $content)
    {
        return parent::create($content->title('VIP Dedicate')->body($this->form()));
    }

    public function edit($id, Content $content)
    {
        return parent::edit($id, $content->title('VIP Dedicate')->body($this->form()->edit($id)));
    }

    /**
     * Saving goes through the service, never a raw insert: the bag holds one row per (user, level), so sending a level the user already
     * holds must add days to that row instead of failing on the unique key ("Duplicate entry 1-7").
     */
    public function store()
    {
        return $this->saveDedicated();
    }

    public function update($id)
    {
        return $this->saveDedicated((int) $id);
    }

    protected function saveDedicated(?int $id = null)
    {
        $userId = (int) request('user_id');
        $level = (int) request('level');
        $days = (int) (request('days') ?: 30);
        $worn = (bool) request('is_worn');

        if ($id) {
            $row = VipBagItem::find($id);
            if ($row) {
                $userId = $userId ?: (int) $row->user_id;
                $level = $level ?: (int) $row->level;
            }
        }

        if ($userId < 1 || $level < 1) {
            admin_toastr('User id dan level wajib diisi', 'error');

            return back();
        }

        $row = VipService::grant($userId, $level, max(1, $days), 'admin');
        if ($worn) {
            VipService::wear($userId, $level);
        }
        if ($id && (int) $row->id !== $id) {
            // the row the panel edited was another level of the same user: the grant wrote the (user, level) row, this one goes
            VipBagItem::where('id', $id)->delete();
        }

        admin_toastr('VIP '.$level.' disimpan untuk user '.$userId.', aktif sampai '.$row->expires_at);

        return redirect(admin_url('vip-dedicate'));
    }

    protected function grid()
    {
        $grid = new Grid(new VipBagItem());
        $grid->model()->orderByDesc('id');

        $grid->column('user_id', 'User');
        $grid->column('level', 'Level');
        $grid->column('expires_at', 'Expires');
        $grid->column('is_worn', 'Worn')->switch();
        $grid->column('source', 'Source');

        $grid->filter(function ($filter): void {
            $filter->equal('user_id', 'User id');
            $filter->equal('level', 'Level');
        });
        $grid->disableExport();

        return $grid;
    }

    protected function form()
    {
        $form = new Form(new VipBagItem());

        $form->number('user_id', 'User id')->required()->min(1);
        $form->number('level', 'Level')->required()->min(1)->max(99);
        $form->number('days', 'Days')->required()->min(1)->default(30);
        $form->hidden('source')->default('admin');
        $form->switch('is_worn', 'Worn at once')->default(0);

        $form->saving(function (Form $form): void {
            $days = (int) ($form->days ?? 30);
            $form->expires_at = Carbon::now()->addDays($days);
            $form->activated_at = Carbon::now();
            $form->ignore(['days']);
        });

        return $form;
    }
}
