<!-- Main Footer -->
<div class="pnl-modals">
    {{-- the full text of a long description (opened by .view-description; the text is put in #modalDescriptionContent) --}}
    <x-panel.modal id="descriptionModal" :title="__('Full Description')">
        <p id="modalDescriptionContent" class="pnl-prewrap"></p>
        <x-slot:foot>
            <x-panel.button variant="secondary" data-modal-close>{{ __('Close') }}</x-panel.button>
        </x-slot:foot>
    </x-panel.modal>
    {{-- one picture, full size (opened by .view-image; the address is put in #modalImageContent) --}}
    <x-panel.modal id="imageModal" variant="image" :title="__('Image')">
        <img id="modalImageContent" src="" alt="">
    </x-panel.modal>
</div>

@if (request()->is('admin/gift-settings'))
<div id="gift-log-cleanup-card" class="box box-danger" style="display:none">
    <div class="box-header"><h3 class="box-title">Gift Log History</h3></div>
    <div class="box-body">
        <p>Hapus baris <code>gift_logs</code> yang lebih tua dari jumlah hari yang dipilih. Baris yang lebih baru tetap disimpan.</p>
        <form method="POST" action="{{ admin_url('gift-log-cleanup') }}" onsubmit="return confirm('Hapus log gift lama? Tindakan ini permanen.');">
            @csrf
            <div class="form-group">
                <label for="gift_log_days">Keep logs for (days)</label>
                <input type="number" id="gift_log_days" name="days" min="1" max="3650" value="30" class="form-control" style="max-width:200px" required>
            </div>
            <button type="submit" class="btn btn-danger"><i class="fas fa-trash"></i> Delete old gift logs</button>
        </form>
    </div>
</div>
<script>
document.addEventListener('DOMContentLoaded', function () {
    var card = document.getElementById('gift-log-cleanup-card');
    var host = document.querySelector('.content');
    if (card && host) {
        card.style.display = '';
        host.insertBefore(card, host.firstChild);
    }
});
</script>
@endif
