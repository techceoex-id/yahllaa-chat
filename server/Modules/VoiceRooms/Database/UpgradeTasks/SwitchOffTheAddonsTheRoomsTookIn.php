<?php

declare(strict_types=1);

namespace Modules\VoiceRooms\Database\UpgradeTasks;

use App\Contracts\FeatureUpgradeTask;
use App\Features\ModuleStatuses;
use App\Features\PanelMenuGate;
use Illuminate\Support\Facades\DB;
use Modules\VoiceRooms\Charisma\CharismaRegistrar;
use Modules\VoiceRooms\SpecialMessage\SpecialMessageRegistrar;

/**
 * The charisma and the special message are parts of the rooms from 1.5.245, not add-ons. A server that had the two modules keeps
 * them on in modules_statuses.json: the rooms would go on registering nothing of either, the server would keep the old behaviour, and the panel screen
 * of the charisma levels would be declared twice (feature:validate refuses it). Their entries are switched off here, once, in the upgrade that brings
 * them in, and the rooms answer from the next boot on. Their records in feature_panel_rows become the rooms': the panel hides a page that a feature
 * which is off recorded, even when the rooms recorded the same page, so the charisma levels would be gone from the menu. Nothing else is touched: the old folders, the table `charisma_levels`, the rooms' columns, the
 * price row, the switch rows `charizma` and `special_message` (legacy switches of the rooms, open or closed as they are), the menu row and its permissions.
 */
final class SwitchOffTheAddonsTheRoomsTookIn implements FeatureUpgradeTask
{
    private const OLD_SLUGS = ['charizma', 'special_message'];

    /** @return int how many of the two were on */
    public function run(): int
    {
        $this->takeTheirPanelRecords();

        $file = (string) config('modules.activators.file.statuses-file', base_path('modules_statuses.json'));
        if (! is_file($file)) {
            return 0;
        }

        $statuses = new ModuleStatuses($file, base_path('Modules'));
        $on = array_filter([CharismaRegistrar::OLD_MODULE, SpecialMessageRegistrar::OLD_MODULE], fn (string $module): bool => ($statuses->all()[$module] ?? false) === true);
        foreach ($on as $module) {
            $statuses->disable($module);
        }

        return count($on);
    }

    /** a record only: no menu row, permission or role link is created, changed or removed. The section it recorded ("Other") is the base's: that record goes */
    private function takeTheirPanelRecords(): void
    {
        DB::transaction(function (): void {
            foreach (DB::table('feature_panel_rows')->whereIn('feature_slug', self::OLD_SLUGS)->get(['id', 'kind', 'ref_key']) as $row) {
                $drop = str_starts_with((string) $row->ref_key, 'section:')
                    || DB::table('feature_panel_rows')->where(['feature_slug' => 'voice_rooms', 'kind' => $row->kind, 'ref_key' => $row->ref_key])->exists();
                $drop
                    ? DB::table('feature_panel_rows')->where('id', $row->id)->delete()
                    : DB::table('feature_panel_rows')->where('id', $row->id)->update(['feature_slug' => 'voice_rooms']);
            }
        });
        PanelMenuGate::forget();
    }
}
