<?php

namespace App\Http\Controllers\Admin;

use Encore\Admin\Layout\Content;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Aksi massal coin di dalam layout panel (bar admin tetap ada).
 */
class CoinBulkController
{
    private function coinColumn(): string
    {
        return Schema::hasColumn('users', 'coin_balance') ? 'coin_balance' : 'coins';
    }

    public function index(Content $content)
    {
        $col = $this->coinColumn();

        return $content->title('Coin Massal')->body(view('admin.coin-bulk', [
            'users' => (int) DB::table('users')->count(),
            'total' => (int) DB::table('users')->sum($col),
        ]));
    }

    public function send(Request $request)
    {
        $amount = (int) $request->input('amount', 0);
        if ($amount <= 0) {
            admin_toastr('Jumlah coin harus lebih dari 0', 'error');

            return back();
        }

        $col = $this->coinColumn();
        $affected = DB::table('users')->update([$col => DB::raw($col . ' + ' . $amount)]);
        admin_toastr('Dikirim ' . $amount . ' coin ke ' . $affected . ' akun', 'success');

        return back();
    }

    public function reset(Request $request)
    {
        $col = $this->coinColumn();
        $stamp = 'users_coin_backup_' . date('Ymd_His');

        DB::statement('CREATE TABLE ' . $stamp . ' AS SELECT id, ' . $col . ' AS coin FROM users');
        $affected = DB::table('users')->where($col, '<>', 0)->update([$col => 0]);

        admin_toastr('Reset ' . $affected . ' akun. Cadangan: ' . $stamp, 'success');

        return back();
    }
}
