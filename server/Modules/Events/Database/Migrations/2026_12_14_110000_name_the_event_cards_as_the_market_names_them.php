<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * App Features named the events by their keys ("events", "game_welfare") or by older names, some with no Arabic. Each card gets the name the
 * market gives it. Only a name that was written by an install is changed; a name somebody chose stays, and the switch itself is never touched.
 */
return new class extends Migration
{
    /** switch => [name, Arabic name, the names an install wrote before] */
    private const NAMES = [
        'events' => ['Events', 'الفعاليات', ['events', 'Events Feature']],
        'weekly_star' => ['Weekly Star', 'نجم الأسبوع', ['weekly_star', 'Weekly Star Feature']],
        'pk_event' => ['Official PK Event', 'PK الرسمي', ['pk_event', 'Pk Event Feature']],
        'charge_king' => ['Charge King', 'ملك الشحن', ['charge_king', 'Charge King Feature']],
        'event_weekly_cp' => ['Weekly CP', 'CP الأسبوعي', ['event_weekly_cp', 'Weekly CP']],
        'game_welfare' => ['Game Welfare', 'رفاهية الألعاب', ['game_welfare']],
    ];

    public function up(): void
    {
        if (! Schema::hasTable('app_features')) {
            return;
        }

        foreach (self::NAMES as $slug => [$name, $nameAr, $before]) {
            DB::table('app_features')->where('slug', $slug)->whereIn(DB::raw('BINARY name'), $before)->update(['name' => $name, 'name_ar' => $nameAr]);
        }
    }

    public function down(): void
    {
        // The old names are not brought back: they say nothing a reader needs.
    }
};
