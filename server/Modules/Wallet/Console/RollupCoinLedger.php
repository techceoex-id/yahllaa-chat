<?php

declare(strict_types=1);

namespace Modules\Wallet\Console;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

/**
 * Keeps a small monthly rollup of the coin ledger (f_wallet__coin_ledger_rollup) up to date, so the App Earnings report
 * does not have to group millions of ledger rows on every page load (the ledger passed 5M rows and the report's
 * per-month GROUP BY scans took longer than the 30s statement limit, so the page failed).
 *
 * Incremental: only rows with id > the last processed id are read (the ledger is append-only), in id chunks.
 * The rollup holds only sums per (month, leg_no, unit, account_kind, class, account_ref, feature, legacy_type).
 */
class RollupCoinLedger extends Command
{
    protected $signature = 'wallet-ledger:rollup {--chunk=100000 : ledger rows per statement} {--all : rebuild the rollup from id 0}';

    protected $description = 'Update the monthly rollup of the coin ledger that the App Earnings report reads (incremental by id)';

    public const TABLE = 'f_wallet__coin_ledger_rollup';
    public const STATE = 'f_wallet__coin_ledger_rollup_state';
    public const GIFT_TABLE = 'f_wallet__gift_profit_rollup';
    private const LEDGER = 'f_wallet__coin_ledger';
    private const GIFTS = 'gift_logs';

    public function handle(): int
    {
        $this->ensureSchema();

        $chunk = max(1000, (int) $this->option('chunk'));
        $lastId = (int) (DB::table(self::STATE)->where('id', 1)->value('last_id') ?? 0);
        if ($this->option('all')) {
            DB::table(self::TABLE)->truncate();
            DB::table(self::STATE)->updateOrInsert(['id' => 1], ['last_id' => 0, 'updated_at' => now()]);
            $lastId = 0;
        }

        $maxId = (int) (DB::table(self::LEDGER)->max('id') ?? 0);
        if ($maxId <= $lastId) {
            $this->info("rollup up to date (last_id={$lastId})");

            return self::SUCCESS;
        }

        $done = 0;
        while ($lastId < $maxId) {
            $next = min($lastId + $chunk, $maxId);

            DB::statement(
                'INSERT INTO ' . self::TABLE . ' (month, leg_no, unit, account_kind, class, account_ref, feature, legacy_type, pos, neg, usd_sum, rows_count)
                 SELECT DATE_FORMAT(created_at, \'%Y-%m\') m, leg_no, unit, account_kind, class, COALESCE(account_ref, \'\'), feature, COALESCE(legacy_type, \'\'),
                        COALESCE(SUM(CASE WHEN amount > 0 THEN amount ELSE 0 END), 0),
                        COALESCE(SUM(CASE WHEN amount < 0 THEN -amount ELSE 0 END), 0),
                        COALESCE(SUM(usd_value), 0), COUNT(*)
                 FROM ' . self::LEDGER . ' WHERE id > ? AND id <= ?
                 GROUP BY m, leg_no, unit, account_kind, class, COALESCE(account_ref, \'\'), feature, COALESCE(legacy_type, \'\')
                 ON DUPLICATE KEY UPDATE pos = pos + VALUES(pos), neg = neg + VALUES(neg), usd_sum = usd_sum + VALUES(usd_sum), rows_count = rows_count + VALUES(rows_count)',
                [$lastId, $next]
            );

            $lastId = $next;
            $done += $chunk;
            DB::table(self::STATE)->updateOrInsert(['id' => 1], ['last_id' => $lastId, 'updated_at' => now()]);
        }

        $this->info("rollup updated to id={$lastId} (rows scanned ~{$done})");

        $this->rollupGiftLogs($chunk);

        return self::SUCCESS;
    }

    /** the app's gift share (SUM(gift_logs.app_profit_coins)) by month, so the report never scans the 1.5M-row gift log */
    private function rollupGiftLogs(int $chunk): void
    {
        if (! DB::getSchemaBuilder()->hasTable(self::GIFTS)) {
            return;
        }
        $last = (int) (DB::table(self::STATE)->where('id', 1)->value('gift_last_id') ?? 0);
        if ($this->option('all')) {
            DB::table(self::GIFT_TABLE)->truncate();
            $last = 0;
        }
        $max = (int) (DB::table(self::GIFTS)->max('id') ?? 0);
        if ($max <= $last) {
            return;
        }
        while ($last < $max) {
            $next = min($last + $chunk, $max);
            DB::statement(
                'INSERT INTO ' . self::GIFT_TABLE . ' (month, coins, rows_count)
                 SELECT DATE_FORMAT(created_at, \'%Y-%m\') m, COALESCE(SUM(app_profit_coins), 0), COUNT(*)
                 FROM ' . self::GIFTS . ' WHERE id > ? AND id <= ? GROUP BY m
                 ON DUPLICATE KEY UPDATE coins = coins + VALUES(coins), rows_count = rows_count + VALUES(rows_count)',
                [$last, $next]
            );
            $last = $next;
            DB::table(self::STATE)->where('id', 1)->update(['gift_last_id' => $last, 'updated_at' => now()]);
        }
    }

    public function ensureSchema(): void
    {
        DB::statement('CREATE TABLE IF NOT EXISTS ' . self::TABLE . ' (
            id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            month CHAR(7) NOT NULL,
            leg_no TINYINT UNSIGNED NOT NULL,
            unit VARCHAR(6) NOT NULL,
            account_kind VARCHAR(12) NOT NULL,
            class VARCHAR(24) NOT NULL,
            account_ref VARCHAR(64) NOT NULL DEFAULT \'\',
            feature VARCHAR(48) NOT NULL DEFAULT \'\',
            legacy_type VARCHAR(64) NOT NULL DEFAULT \'\',
            pos BIGINT NOT NULL DEFAULT 0,
            neg BIGINT NOT NULL DEFAULT 0,
            usd_sum BIGINT NOT NULL DEFAULT 0,
            rows_count INT UNSIGNED NOT NULL DEFAULT 0,
            PRIMARY KEY (id),
            UNIQUE KEY rollup_key (month, leg_no, unit, account_kind, class, account_ref, feature, legacy_type)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');

        DB::statement('CREATE TABLE IF NOT EXISTS ' . self::STATE . ' (
            id TINYINT UNSIGNED NOT NULL,
            last_id BIGINT UNSIGNED NOT NULL DEFAULT 0,
            updated_at DATETIME NULL,
            PRIMARY KEY (id)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');

        DB::table(self::STATE)->insertOrIgnore(['id' => 1, 'last_id' => 0, 'updated_at' => now()]);

        DB::statement('CREATE TABLE IF NOT EXISTS ' . self::GIFT_TABLE . ' (
            month CHAR(7) NOT NULL,
            coins BIGINT NOT NULL DEFAULT 0,
            rows_count INT UNSIGNED NOT NULL DEFAULT 0,
            PRIMARY KEY (month)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci');

        if (! DB::getSchemaBuilder()->hasColumn(self::STATE, 'gift_last_id')) {
            DB::statement('ALTER TABLE ' . self::STATE . ' ADD COLUMN gift_last_id BIGINT UNSIGNED NOT NULL DEFAULT 0');
        }
    }
}
