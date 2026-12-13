<?php

namespace App\Console\Commands;

use App\Http\Controllers\Api\AiContextController;
use Illuminate\Console\Command;

/**
 * Writes what the AI assistant may say about this app into a public JSON file, so the assistant
 * answers with the prices and features the panel really holds instead of guessing.
 */
class AiContextCommand extends Command
{
    protected $signature = 'ai:context';

    protected $description = 'Tulis data aplikasi (harga VIP, fitur, room, user) ke public/ai-context.json untuk asisten AI';

    public function handle(): int
    {
        $data = (new AiContextController)->build();
        $path = public_path('ai-context.json');
        file_put_contents($path, json_encode($data, JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT));

        $this->info('ai-context.json ditulis: ' . count($data['vip'] ?? []) . ' level VIP, ' . count($data['modules'] ?? []) . ' fitur');

        return self::SUCCESS;
    }
}
