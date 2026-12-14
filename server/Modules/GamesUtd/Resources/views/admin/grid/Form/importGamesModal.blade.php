<x-panel.modal id="importJsonModal" :title="__('Import Games from JSON')" size="lg">
    <form id="importJsonForm" method="POST" action="{{ $importUrl }}">
        @csrf
        <x-panel.field :label="__('Import from URL')" for="json_url" :hint="__('Enter the URL that returns a JSON array of game objects')">
            <input type="url" id="json_url" name="json_url" class="pnl-input" dir="ltr" value="" placeholder="https://example.com/games.json">
        </x-panel.field>

        <p class="pnl-subhead">OR</p>

        <x-panel.field :label="__('Paste JSON Data')" for="jsonDataInput">
            <textarea name="json_data" id="jsonDataInput" class="pnl-textarea" rows="10" dir="ltr"
                      placeholder='[
  {
    "gameId": "101",
    "name": "Roulette",
    "title": "转盘2",
    "ver": 12,
    "full_url": "https://...",
    "hd_url": "https://...",
    "half_url": "https://..."
  }
]'></textarea>
            <div id="jsonValidationMsg" hidden></div>
        </x-panel.field>

        <x-panel.field :label="__('Game Provider Type')" for="game_type" :hint="__('Select which game provider these games belong to')">
            <div class="pnl-selectwrap">
                <select name="game_type" id="game_type" class="pnl-select">
                    <option value="{{ \Modules\GamesUtd\Entities\AllGame::TYPE_UTD_GAMES }}">UTD Games</option>
                </select>
            </div>
        </x-panel.field>
    </form>
    <x-slot:foot>
        <x-panel.button variant="secondary" icon="fa fa-times" data-modal-close>{{ __('Cancel') }}</x-panel.button>
        <x-panel.button variant="primary" type="submit" icon="fa fa-cloud-download" form="importJsonForm" id="importJsonSubmitBtn">{{ __('Import Games') }}</x-panel.button>
    </x-slot:foot>
</x-panel.modal>

<script>
panelReady(function() {
    var textarea = document.getElementById('jsonDataInput');
    var msgDiv = document.getElementById('jsonValidationMsg');

    if (textarea) {
        textarea.addEventListener('input', function() {
            var val = this.value.trim();
            if (!val) {
                msgDiv.hidden = true;
                msgDiv.className = 'pnl-hint';
                return;
            }
            try {
                var parsed = JSON.parse(val);
                if (!Array.isArray(parsed)) {
                    showMsg('error', '<i class="fa fa-times-circle"></i> JSON must be an array of objects');
                    return;
                }
                if (parsed.length === 0) {
                    showMsg('warning', '<i class="fa fa-exclamation-triangle"></i> Array is empty — nothing to import');
                    return;
                }
                var requiredFields = ['gameId', 'name', 'full_url'];
                var missing = [];
                requiredFields.forEach(function(f) {
                    if (!(f in parsed[0])) missing.push(f);
                });
                if (missing.length > 0) {
                    showMsg('error', '<i class="fa fa-times-circle"></i> Missing required fields in first object: <strong>' + missing.join(', ') + '</strong>');
                    return;
                }
                showMsg('success', '<i class="fa fa-check-circle"></i> Valid JSON — <strong>' + parsed.length + ' games</strong> ready to import');
            } catch (e) {
                showMsg('error', '<i class="fa fa-times-circle"></i> Invalid JSON: ' + e.message);
            }
        });
    }

    function showMsg(type, html) {
        msgDiv.innerHTML = html;
        msgDiv.className = 'pnl-alert pnl-alert--' + (type === 'error' ? 'danger' : type);
        msgDiv.hidden = false;
    }

    var form = document.getElementById('importJsonForm');
    if (form) {
        form.addEventListener('submit', function() {
            var btn = document.getElementById('importJsonSubmitBtn');
            btn.disabled = true;
            btn.innerHTML = '<i class="fa fa-spinner fa-spin"></i> Importing...';
        });
    }
});
</script>
