<div class="box box-default">
    <div class="box-header with-border">
        <h3 class="box-title">Ringkasan</h3>
    </div>
    <div class="box-body">
        <p class="text-muted">Berlaku untuk semua akun user. Riwayat transaksi tidak dihapus.</p>
        <table class="table table-condensed">
            <tr><td>Jumlah akun</td><td><b>{{ $users }}</b></td></tr>
            <tr><td>Total coin saat ini</td><td><b>{{ $total }}</b></td></tr>
        </table>
    </div>
</div>

<div class="box box-primary">
    <div class="box-header with-border">
        <h3 class="box-title">Kirim coin ke semua user</h3>
    </div>
    <form method="post" action="{{ url(config('admin.route.prefix').'/coin-bulk/send') }}">
        @csrf
        <div class="box-body">
            <div class="form-group">
                <label>Jumlah coin per user</label>
                <input type="number" name="amount" min="1" step="1" class="form-control" placeholder="Contoh: 1000" required>
            </div>
        </div>
        <div class="box-footer">
            <button type="submit" class="btn btn-primary">Kirim ke semua</button>
        </div>
    </form>
</div>

<div class="box box-danger">
    <div class="box-header with-border">
        <h3 class="box-title">Reset semua coin</h3>
    </div>
    <form method="post" action="{{ url(config('admin.route.prefix').'/coin-bulk/reset') }}"
          onsubmit="return confirm('Reset coin SEMUA user ke 0? Cadangan dibuat otomatis, tapi ini tidak bisa dibatalkan dari panel.')">
        @csrf
        <div class="box-body">
            <p class="text-muted">Semua saldo user dijadikan 0. Tabel cadangan dibuat otomatis sebelum reset.</p>
        </div>
        <div class="box-footer">
            <button type="submit" class="btn btn-danger">Reset semua coin</button>
        </div>
    </form>
</div>
