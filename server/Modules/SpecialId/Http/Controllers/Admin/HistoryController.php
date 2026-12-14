<?php

declare(strict_types=1);

namespace Modules\SpecialId\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\SpecialId\Entities\SpecialIdLog;
use Modules\SpecialId\Entities\SpecialIdWare;

/** Riwayat: siapa memakai ID apa dan kapan. */
class HistoryController extends MainController
{
    public $permission_name = 'special-id-history';

    public function index(Content $content)
    {
        $grid = new Grid(new SpecialIdLog());
        $grid->id('ID');
        $grid->column('user_id', 'User');
        $grid->column('ware_id', 'ID')->display(fn ($v) => optional(SpecialIdWare::query()->find($v))->value ?? '-');
        $grid->column('action', 'Aksi')->using([
            'give' => 'Diberikan',
            'wear' => 'Dipakai',
            'take_off' => 'Dilepas',
            'send' => 'Dikirim',
        ]);
        $grid->column('admin_id', 'Admin');
        $grid->column('note', 'Catatan');
        $grid->column('created_at', 'Waktu');
        $grid->model()->orderByDesc('id');
        $grid->disableCreateButton();
        $grid->disableActions();
        $grid->disableExport();
        $grid->filter(function (Grid\Filter $filter): void {
            $filter->equal('user_id', 'User');
            $filter->equal('action', 'Aksi')->select(['give' => 'Diberikan', 'wear' => 'Dipakai', 'take_off' => 'Dilepas', 'send' => 'Dikirim']);
        });
        $this->extendGrid($grid);

        return $content->title('Riwayat ID Khusus')->body($grid);
    }
}
