<?php

declare(strict_types=1);

namespace Modules\SpecialId\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\SpecialId\Entities\SpecialIdLog;
use Modules\SpecialId\Entities\SpecialIdWare;
use Modules\SpecialId\Services\SpecialIds;

/** Beri ID ke user dari panel. ID yang sudah ada pemiliknya ditolak. */
class DedicateController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'special-id-dedicate';

    public function index(Content $content)
    {
        return $content->title('Beri ID Khusus')->body($this->form());
    }

    protected function form()
    {
        $form = new Form(new SpecialIdLog());
        $form->setAction(admin_url('special-id-dedicate'));
        $form->number('user_id', 'ID user atau UID app')->required()->min(1)->help('Boleh ID kecil dari panel (contoh 1000) atau UID panjang yang tampil di app (contoh 4912176).');
        $form->select('ware_id', 'ID yang diberikan')->options(
            SpecialIdWare::query()->orderBy('value')->pluck('value', 'id')
        )->required();
        $form->number('days', 'Durasi (hari, kosongkan untuk ikut pengaturan ID)')->min(0);

        $form->saving(function (Form $form): void {
            $targetUserId = (int) $form->user_id;
            if (!\App\Models\User::query()->whereKey($targetUserId)->exists()
                && \Illuminate\Support\Facades\Schema::hasColumn('users', 'uid')) {
                $byUid = \App\Models\User::query()->where('uid', (string) $targetUserId)->value('id');
                if ($byUid !== null) {
                    $targetUserId = (int) $byUid;
                }
            }

            $ok = self::giveWithRetry(
                $targetUserId,
                (int) $form->ware_id,
                $form->days === null || $form->days === '' ? null : (int) $form->days,
                'admin',
                (int) (\Encore\Admin\Facades\Admin::user()?->id ?? 0)
            );

            admin_toastr($ok ? 'ID diberikan' : 'Gagal: ID sudah ada pemiliknya atau data tidak valid', $ok ? 'success' : 'error');

            // form ini tidak menyimpan baris sendiri; datanya ditulis SpecialIds::give
            $form->model()->action = 'give';
            $form->model()->id = null;
        });

        $form->saved(function (Form $form): void {
            $row = $form->model();
            if ($row !== null && $row->exists) {
                $row->delete();
            }
        });

        $form->tools(function (Form\Tools $tools): void {
            $tools->disableDelete();
            $tools->disableView();
            $tools->disableList();
        });
        $form->footer(function ($footer): void {
            $footer->disableReset();
        });

        return $form;
    }

    private static function giveWithRetry(int $userId, int $wareId, ?int $days, string $source, int $adminId): bool
    {
        $ok = false;
        for ($i = 0; $i < 3; $i++) {
            try {
                $ok = SpecialIds::give($userId, $wareId, $days, $source, $adminId);
                break;
            } catch (\Throwable $e) {
                if ($i === 2) {
                    throw $e;
                }
                usleep(250000);
            }
        }
        if ($ok && $days !== null && $days > 0) {
            \Illuminate\Support\Facades\DB::table('special_id_logs')
                ->where('user_id', $userId)
                ->where('ware_id', $wareId)
                ->orderByDesc('id')
                ->limit(1)
                ->update(['days' => (int) $days]);
        }
        return $ok;
    }
}
