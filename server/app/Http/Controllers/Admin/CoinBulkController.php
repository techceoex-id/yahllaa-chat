<?php

namespace App\Http\Controllers\Admin;

use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * Aksi massal coin untuk panel: reset semua coin, atau kirim coin ke semua user.
 * Halaman ini bagian dari aplikasi (bukan modul rilis bertanda tangan), jadi
 * tidak perlu re-sign dan tidak perlu build APK.
 */
class CoinBulkController
{
    /** Kolom saldo koin user: coin_balance (nama baru), coins (nama lama). */
    private function coinColumn(): string
    {
        return Schema::hasColumn('users', 'coin_balance') ? 'coin_balance' : 'coins';
    }

    public function index(Request $request)
    {
        $col = $this->coinColumn();
        $users = (int) DB::table('users')->count();
        $sum = (int) DB::table('users')->sum($col);
        $msg = (string) $request->query('msg', '');
        $err = (string) $request->query('err', '');
        $csrf = csrf_token();
        $base = url(config('admin.route.prefix') . '/coin-bulk');

        $flash = '';
        if ($msg !== '') {
            $flash .= '<div class="ok">' . htmlspecialchars($msg) . '</div>';
        }
        if ($err !== '') {
            $flash .= '<div class="err">' . htmlspecialchars($err) . '</div>';
        }

        $html = <<<HTML
<!doctype html><html lang="id"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Coin Massal</title>
<style>
body{font:15px/1.5 system-ui,sans-serif;background:#f4f6fb;margin:0;padding:24px;color:#1d2433}
.card{max-width:640px;margin:0 auto 18px;background:#fff;border-radius:12px;padding:20px;box-shadow:0 1px 3px rgba(16,24,40,.08)}
h1{font-size:19px;margin:0 0 4px}h2{font-size:15px;margin:0 0 12px}
p.muted{color:#667085;margin:4px 0 14px}
table{width:100%;border-collapse:collapse;margin:0 0 14px}
td{padding:6px 0;border-bottom:1px solid #eef1f6}
td:last-child{text-align:right;font-weight:600}
input[type=number]{width:100%;padding:9px 11px;border:1px solid #d0d5dd;border-radius:8px;font-size:15px}
button{margin-top:12px;padding:10px 16px;border:0;border-radius:8px;font-size:15px;font-weight:600;cursor:pointer}
.danger{background:#d92d20;color:#fff}.primary{background:#175cd3;color:#fff}
.ok{background:#ecfdf3;border:1px solid #abefc6;color:#067647;padding:10px 12px;border-radius:8px;margin-bottom:14px}
.err{background:#fef3f2;border:1px solid #fecdca;color:#b42318;padding:10px 12px;border-radius:8px;margin-bottom:14px}
</style></head><body>
{$flash}
<div class="card">
<h1>Coin Massal</h1>
<p class="muted">Berlaku untuk semua akun user. Riwayat transaksi tidak dihapus.</p>
<table>
<tr><td>Jumlah akun</td><td>{$users}</td></tr>
<tr><td>Total coin saat ini</td><td>{$sum}</td></tr>
</table>
</div>
<div class="card">
<h2>Kirim coin ke semua user</h2>
<form method="post" action="{$base}/send">
<input type="hidden" name="_token" value="{$csrf}">
<input type="number" name="amount" min="1" step="1" placeholder="Jumlah coin per user" required>
<button class="primary" type="submit">Kirim ke semua</button>
</form>
</div>
<div class="card">
<h2>Reset semua coin</h2>
<p class="muted">Semua saldo user dijadikan 0. Tabel cadangan dibuat otomatis sebelum reset.</p>
<form method="post" action="{$base}/reset" onsubmit="return confirm('Reset coin SEMUA user ke 0? Cadangan tetap dibuat, tapi ini tidak bisa dibatalkan dari panel.')">
<input type="hidden" name="_token" value="{$csrf}">
<button class="danger" type="submit">Reset semua coin</button>
</form>
</div>
</body></html>
HTML;

        return response($html);
    }

    public function send(Request $request)
    {
        $amount = (int) $request->input('amount', 0);
        if ($amount <= 0) {
            return redirect(url(config('admin.route.prefix') . '/coin-bulk') . '?err=' . urlencode('Jumlah coin harus lebih dari 0'));
        }

        $col = $this->coinColumn();
        $affected = DB::table('users')->update([$col => DB::raw($col . ' + ' . $amount)]);

        return redirect(url(config('admin.route.prefix') . '/coin-bulk') . '?msg=' . urlencode('Dikirim ' . $amount . ' coin ke ' . $affected . ' akun'));
    }

    public function reset(Request $request)
    {
        $col = $this->coinColumn();
        $stamp = 'users_coin_backup_' . date('Ymd_His');

        DB::statement('CREATE TABLE ' . $stamp . ' AS SELECT id, ' . $col . ' AS coin FROM users');

        $affected = DB::table('users')->where($col, '<>', 0)->update([$col => 0]);

        return redirect(url(config('admin.route.prefix') . '/coin-bulk') . '?msg=' . urlencode('Reset ' . $affected . ' akun. Cadangan: ' . $stamp));
    }
}
