<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

/**
 * #721 (docs/feature-contract/special-id-v1.md, 2 and 4): a special ID (wares.type = 25) is one kind
 * of thing - a value, drawn in a colour with an effect from the app's fixed library - and it sits in
 * a category.
 *
 * wares is the biggest shared table and carries the STORED generated column special_id_value, so this
 * never goes through Blueprint's ->change() and never takes a lock: the three columns are added with
 * ALGORITHM=INSTANT and the index with ALGORITHM=INPLACE, LOCK=NONE. If the server cannot do it that
 * way the statement FAILS (it does not fall back to a table copy), which is the guard.
 *
 * Existing special IDs (type 25) were sold as a picture: they become white + static, in the category
 * "Uncategorized" (the Arabic name below). Only rows still NULL are touched, so a second run changes nothing.
 */
return new class extends Migration
{
    private const INDEX = 'idx_wares_category_id';

    private const UNCATEGORIZED = 'غير مصنف';

    public function up(): void
    {
        if (! Schema::hasTable('wares') || ! Schema::hasTable('special_id_categories')) {
            return;
        }

        $add = [];
        if (! Schema::hasColumn('wares', 'category_id')) {
            $add[] = 'ADD COLUMN `category_id` INT UNSIGNED NULL';
        }
        if (! Schema::hasColumn('wares', 'id_color')) {
            $add[] = 'ADD COLUMN `id_color` VARCHAR(9) NULL';
        }
        if (! Schema::hasColumn('wares', 'id_animation')) {
            $add[] = 'ADD COLUMN `id_animation` VARCHAR(20) NULL';
        }
        if ($add) {
            DB::statement('ALTER TABLE `wares` ' . implode(', ', $add) . ', ALGORITHM=INSTANT');
        }

        if (! $this->indexExists('wares', self::INDEX)) {
            DB::statement('ALTER TABLE `wares` ADD INDEX `' . self::INDEX . '` (`category_id`), ALGORITHM=INPLACE, LOCK=NONE');
        }

        $this->backfillLegacySpecialIds();
    }

    /**
     * Rolling back is NOT online: DROP COLUMN rebuilds wares (a table copy that blocks writes), so it runs only in a
     * maintenance window. The columns hold nothing the old code reads, so there is never a reason to do it under load.
     */
    public function down(): void
    {
        if (! Schema::hasTable('wares')) {
            return;
        }

        if ($this->indexExists('wares', self::INDEX)) {
            DB::statement('ALTER TABLE `wares` DROP INDEX `' . self::INDEX . '`');
        }

        foreach (['id_animation', 'id_color', 'category_id'] as $column) {
            if (Schema::hasColumn('wares', $column)) {
                DB::statement('ALTER TABLE `wares` DROP COLUMN `' . $column . '`');
            }
        }
    }

    private function backfillLegacySpecialIds(): void
    {
        DB::table('wares')
            ->where('type', 25)
            ->whereNull('id_color')
            ->whereNull('id_animation')
            ->update(['id_color' => '#FFFFFF', 'id_animation' => 'static']);

        $unplaced = DB::table('wares')->where('type', 25)->whereNull('category_id');
        if (! (clone $unplaced)->exists()) {
            return;
        }

        $categoryId = DB::table('special_id_categories')->where('name', self::UNCATEGORIZED)->value('id');
        if (! $categoryId) {
            // name_en was dropped later (2026_11_13_100000): a re-run of this migration on today's schema must not name it
            $categoryId = DB::table('special_id_categories')->insertGetId([
                'name' => self::UNCATEGORIZED,
                'sort' => 9999,
                'enable' => 1,
                'created_at' => now(),
                'updated_at' => now(),
            ] + (\Illuminate\Support\Facades\Schema::hasColumn('special_id_categories', 'name_en') ? ['name_en' => 'Uncategorized'] : []));
        }

        $unplaced->update(['category_id' => $categoryId]);
    }

    private function indexExists(string $table, string $index): bool
    {
        $rows = DB::select(
            'SELECT 1 FROM information_schema.statistics '
                . 'WHERE table_schema = ? AND table_name = ? AND index_name = ? LIMIT 1',
            [DB::getDatabaseName(), $table, $index]
        );

        return ! empty($rows);
    }
};
