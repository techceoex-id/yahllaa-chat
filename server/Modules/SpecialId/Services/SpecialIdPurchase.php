<?php

declare(strict_types=1);

namespace Modules\SpecialId\Services;

use App\Models\User;
use Illuminate\Support\Facades\DB;
use Modules\Mall\Support\StorePayment;
use Modules\SpecialId\Entities\SpecialIdCategory;
use Modules\SpecialId\Entities\SpecialIdWare;

/**
 * Membeli ID khusus dengan koin dari toko. Potongannya lewat pintu pembayaran Mall (satu baris ledger, tahan
 * ketuk ganda lewat kunci), dan ID diberikan di transaksi yang sama: penolakan tidak memotong koin sama sekali.
 *
 * Penolakan sebelum koin bergerak: ID tidak dijual, kategorinya ditutup, ID sudah ada pemiliknya, atau toko
 * sedang tutup. Durasi tidak dihitung di sini: seperti UTD, durasi mulai berjalan saat ID pertama kali dipakai.
 */
class SpecialIdPurchase
{
    /** @return array{ok:bool,message:string} */
    public function buy(User $user, int $wareId): array
    {
        $ware = SpecialIdWare::query()->find($wareId);
        if ($ware === null || (int) $ware->status !== 1 || (int) $ware->for_sale !== 1) {
            return ['ok' => false, 'message' => 'ID ini tidak dijual'];
        }
        if ((int) $ware->price <= 0) {
            return ['ok' => false, 'message' => 'ID ini belum punya harga'];
        }

        $categoryId = (int) ($ware->category_id ?? 0);
        if ($categoryId > 0) {
            $category = SpecialIdCategory::query()->find($categoryId);
            if ($category === null || (int) $category->status !== 1) {
                return ['ok' => false, 'message' => 'Kategori ID ini sedang ditutup'];
            }
        }

        if (SpecialIds::currentOwner((int) $ware->id) !== null) {
            return ['ok' => false, 'message' => 'ID ini sudah ada pemiliknya'];
        }

        if (! class_exists(StorePayment::class) || ! StorePayment::open()) {
            return ['ok' => false, 'message' => 'Pembayaran toko sedang ditutup'];
        }

        $days = (int) ($ware->days ?? 0);
        $total = (int) $ware->price;
        $value = (string) $ware->value;

        return DB::transaction(function () use ($user, $ware, $days, $total, $value): array {
            $key = 'special-id-' . $ware->id . '-' . $user->id . '-' . now()->format('YmdHis');
            $charge = StorePayment::charge($user, $total, 'ID ' . $value, $key);
            if ($charge === null) {
                return ['ok' => false, 'message' => 'Koin tidak cukup'];
            }

            $given = SpecialIds::give((int) $user->id, (int) $ware->id, $days > 0 ? $days : null, 'store');
            if (! $given) {
                // kalah balapan dengan pembeli lain: transaksi dibatalkan, koin tidak jadi dipotong
                throw new \RuntimeException('ID ini baru saja diambil orang lain');
            }

            return ['ok' => true, 'message' => 'ID dibeli, durasi mulai saat dipakai pertama kali'];
        });
    }
}
