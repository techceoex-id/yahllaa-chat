<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/** Diagnostik read-only: dari mana status Kick protection dibaca untuk user tertentu. */
class VipKickDiag extends Command
{
    protected $signature = 'vip:kick-diag {ids=1}';

    protected $description = 'Tampilkan tabel dan nilai yang menentukan kick protection (read-only)';

    public function handle(): int
    {
        $ids = array_map('intval', explode(',', (string) $this->argument('ids')));

        foreach (['vips', 'user_vips', 'vip_privileges', 'vip_levels'] as $table) {
            if (! Schema::hasTable($table)) {
                $this->line("tabel {$table}: TIDAK ADA");
                continue;
            }
            $cols = array_column(DB::select("SHOW COLUMNS FROM {$table}"), 'Field');
            $this->line("tabel {$table}: " . implode(',', $cols));
        }

        if (Schema::hasTable('vip_privileges')) {
            $rows = DB::table('vip_privileges')->where('kind', 9)->get();
            $this->line('vip_privileges kind=9: ' . $rows->toJson());
        }

        foreach ($ids as $id) {
            foreach (['vips' => 'uid', 'user_vips' => 'user_id'] as $table => $col) {
                if (! Schema::hasTable($table)) {
                    continue;
                }
                $q = DB::table($table);
                $has = Schema::hasColumn($table, $col);
                if ($has) {
                    $q->where($col, $id);
                }
                $this->line("{$table} uid={$id}: " . $q->limit(5)->get()->toJson());
            }

            $has = \App\Support\FeatureCalls::has('vip.privilege_has')
                ? \App\Support\FeatureCalls::call('vip.privilege_has', null, $id, 9)
                : 'call tidak terdaftar';
            $this->line("vip.privilege_has({$id},9) = " . var_export($has, true));
            $this->line("kickProtected({$id}) = " . var_export(\Modules\VoiceRooms\Support\VipRoomPrivileges::kickProtected($id), true));
        }

        $slot = class_exists(\App\Admin\Support\PanelSlots::class) ? \App\Admin\Support\PanelSlots::get('vip.privileges', 9) : null;
        $this->line('slot vip.privileges#9: ' . json_encode($slot));

        return self::SUCCESS;
    }
}
