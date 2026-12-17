<?php

declare(strict_types=1);

namespace Modules\SpecialId\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Facades\Admin;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Illuminate\Http\RedirectResponse;
use Modules\SpecialId\Entities\SpecialIdLog;
use Modules\SpecialId\Entities\SpecialIdOwner;
use Modules\SpecialId\Entities\SpecialIdWare;

/** Riwayat: siapa memakai ID apa dan kapan, lengkap dengan aksi cabut. */
class HistoryController extends MainController
{
    public $permission_name = 'special-id-history';

    private const ACTIONS = [
        'give' => 'Diberikan',
        'wear' => 'Dipakai',
        'take_off' => 'Dilepas',
        'send' => 'Dikirim',
        'revoke' => 'Dicabut',
    ];

    public function index(Content $content)
    {
        $logId = (int) request()->query('revoke_log');
        if ($logId > 0) {
            return $this->revoke($logId);
        }

        $grid = new Grid(new SpecialIdLog());
        $grid->id('ID');
        $grid->column('user_id', 'User');
        $grid->column('ware_id', 'ID')->display(fn ($v) => optional(SpecialIdWare::query()->find($v))->value ?? '-');
        $grid->column('action', 'Aksi')->using(self::ACTIONS);
        $grid->column('admin_id', 'Admin');
        $grid->column('note', 'Catatan');
        $grid->column('created_at', 'Waktu');
        $grid->column('revoke_btn', 'Aksi')->display(function () { return '<a class="btn btn-sm btn-danger" href="' . request()->url() . '?revoke_log=' . $this->id . '">Cabut</a>'; });
        $grid->model()->orderByDesc('id');
        $grid->disableCreateButton();
        $grid->disableExport();
        $grid->actions(function (Grid\Displayers\Actions $actions): void {
            $actions->disableEdit();
            $actions->disableDelete();
            $actions->disableView();
            $url = request()->url() . '?revoke_log=' . $actions->row->id;
            $actions->append(
                '<a class="btn btn-sm btn-danger" href="' . $url . '"'
                . ' onclick="return confirm(\'Cabut ID special ini dari user?\')">Cabut</a>'
            );
        });
        $grid->filter(function (Grid\Filter $filter): void {
            $filter->equal('user_id', 'User');
            $filter->equal('action', 'Aksi')->select(self::ACTIONS);
        });
        $this->extendGrid($grid);

        return $content->title('Riwayat ID Khusus')->body($grid);
    }

    private function revoke(int $logId): RedirectResponse
    {
        $log = SpecialIdLog::query()->find($logId);
        if ($log === null) {
            admin_toastr('Baris riwayat tidak ditemukan', 'error');

            return redirect(request()->url());
        }

        $ware = SpecialIdWare::query()->find($log->ware_id);
        $released = SpecialIdOwner::query()
            ->where('ware_id', $log->ware_id)
            ->where('user_id', $log->user_id)
            ->delete();

        SpecialIdLog::query()->create([
            'user_id' => $log->user_id,
            'ware_id' => $log->ware_id,
            'days' => (int) ($ware->days ?? 0),
            'action' => 'revoke',
            'admin_id' => optional(Admin::user())->id,
            'note' => 'dicabut dari riwayat',
        ]);

        admin_toastr('ID ' . ($ware->value ?? '-') . ' dicabut, ' . $released . ' kepemilikan dilepas');

        return redirect(request()->url());
    }
}
