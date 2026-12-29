<?php

namespace App\Admin\Controllers;

use App\Http\Controllers\Controller;
use Encore\Admin\Auth\Permission;
use Encore\Admin\Facades\Admin;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

/**
 * Panel action: delete gift_logs rows older than the chosen number of days in
 * bounded batches, keeping recent gift history while freeing disk space.
 */
class GiftLogCleanupController extends Controller
{
    public function cleanup(Request $request): RedirectResponse
    {
        if (! Admin::user()->can('*')) {
            Permission::check('edit-settings');
        }

        $data = $request->validate([
            'days' => ['nullable', 'integer', 'min:1', 'max:3650'],
        ]);

        $days = (int) ($data['days'] ?? 30);
        $cutoff = now()->subDays($days);
        $total = 0;

        do {
            $deleted = DB::table('gift_logs')
                ->where('created_at', '<', $cutoff)
                ->orderBy('id')
                ->limit(5000)
                ->delete();

            $total += $deleted;

            if ($deleted > 0) {
                usleep(200000);
            }
        } while ($deleted > 0);

        admin_toastr("Dihapus {$total} baris log gift lebih dari {$days} hari.", 'success');

        return redirect(admin_url('gift-settings'));
    }
}
