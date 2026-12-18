<div class="box box-primary">
    <div class="box-header with-border">
        <h3 class="box-title">Kredensial Agora</h3>
    </div>
    <form method="post" action="{{ url(config('admin.route.prefix').'/agora/save') }}">
        @csrf
        <div class="box-body">
            <p class="text-muted">Salin dari dasbor Agora (Project Management, bagian App ID dan App Certificate). Nilai ini dipakai server untuk membuat token RTC.</p>
            <div class="form-group">
                <label>App ID</label>
                <input type="text" name="app_id" class="form-control" maxlength="128"
                       value="{{ old('app_id', $row->app_id ?? '') }}" placeholder="Contoh: 8f2a1c9d4b7e4a5f9c1d2e3b4a5c6d7e" required>
            </div>
            <div class="form-group">
                <label>App Certificate</label>
                <textarea name="certificate" class="form-control" rows="3" placeholder="Tempel App Certificate di sini">{{ old('certificate', $row->certificate ?? '') }}</textarea>
                <p class="help-block">Disimpan di server. Jangan dibagikan ke user.</p>
            </div>
            <div class="checkbox">
                <label>
                    <input type="checkbox" name="enabled" value="1" {{ (($row->enabled ?? 0) == 1) ? 'checked' : '' }}> Aktifkan Agora untuk audio room
                </label>
            </div>
        </div>
        <div class="box-footer">
            <button type="submit" class="btn btn-primary">Simpan</button>
        </div>
    </form>
</div>

<div class="box box-default">
    <div class="box-header with-border">
        <h3 class="box-title">Status</h3>
    </div>
    <div class="box-body">
        <table class="table table-condensed">
            <tr><td>App ID</td><td><b>{{ $row->app_id ?? 'belum diisi' }}</b></td></tr>
            <tr><td>Sertifikat</td><td><b>{{ !empty($row->certificate) ? 'tersimpan ('.strlen($row->certificate).' karakter)' : 'belum diisi' }}</b></td></tr>
            <tr><td>Saklar</td><td><b>{{ (($row->enabled ?? 0) == 1) ? 'aktif' : 'nonaktif' }}</b></td></tr>
            <tr><td>Terakhir diubah</td><td><b>{{ $row->updated_at ?? '-' }}</b></td></tr>
        </table>
        <p class="text-muted">Catatan: menyimpan kredensial di sini belum mengubah audio di app. Audio room baru memakai Agora setelah SDK Agora dipasang di app lewat satu build.</p>
    </div>
</div>
