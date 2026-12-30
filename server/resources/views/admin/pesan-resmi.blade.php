<div class="box box-primary">
    <div class="box-header with-border">
        <h3 class="box-title">Tulis pengumuman</h3>
    </div>
    <form method="post" action="{{ url(config('admin.route.prefix').'/pesan-resmi/send') }}">
        @csrf
        <div class="box-body">
            <p class="text-muted">Pengumuman muncul di kotak notifikasi aplikasi. Isi 0 untuk semua user, atau ID user untuk satu orang.</p>
            <div class="form-group">
                <label>Judul</label>
                <input type="text" name="title" maxlength="180" class="form-control" placeholder="Contoh: Pemeliharaan server malam ini" required>
            </div>
            <div class="form-group">
                <label>Isi pengumuman</label>
                <textarea name="body" class="form-control" rows="5" placeholder="Tulis isi pengumuman di sini" required></textarea>
            </div>
            <div class="form-group">
                <label>Gambar / ikon (URL, kosongkan untuk ikon Yahllaa Chat)</label>
                <input type="text" name="image" class="form-control" placeholder="https://api.yahllaachat.my.id/unduh/logo.png">
                <p class="help-block">Default memakai ikon aplikasi Yahllaa Chat: <code>https://api.yahllaachat.my.id/unduh/logo.png</code></p>
            </div>
            <div class="form-group">
                <label>Link tombol (opsional)</label>
                <input type="text" name="url" class="form-control" placeholder="https://api.yahllaachat.my.id/unduh/yahllaa-chat-universal.apk">
            </div>
            <div class="form-group">
                <label>Label tombol (opsional, default Update bila link diisi)</label>
                <input type="text" name="button_label" maxlength="40" class="form-control" placeholder="Update">
            </div>
            <div class="form-group">
                <label>Kirim ke (0 = semua user)</label>
                <input type="number" name="user_id" value="0" min="0" step="1" class="form-control">
            </div>
        </div>
        <div class="box-footer">
            <button type="submit" class="btn btn-primary">Kirim pengumuman</button>
        </div>
    </form>
</div>

<div class="box box-default">
    <div class="box-header with-border">
        <h3 class="box-title">Pengumuman terakhir</h3>
    </div>
    <div class="box-body table-responsive">
        <table class="table table-striped">
            <thead><tr><th>ID</th><th>Judul</th><th>Tujuan</th><th>Pembaca</th><th>Dikirim</th></tr></thead>
            <tbody>
            @forelse ($rows as $r)
                <tr>
                    <td>{{ $r->id }}</td>
                    <td>{{ $r->title }}</td>
                    <td>{{ ((int) $r->user_id) === 0 ? 'Semua user' : 'User #'.$r->user_id }}</td>
                    <td>{{ (int) $r->pembaca }}</td>
                    <td>{{ $r->created_at }}</td>
                </tr>
            @empty
                <tr><td colspan="5" class="text-muted">Belum ada pengumuman.</td></tr>
            @endforelse
            </tbody>
        </table>
    </div>
</div>
