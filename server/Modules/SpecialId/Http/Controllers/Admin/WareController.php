<?php

declare(strict_types=1);

namespace Modules\SpecialId\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\SpecialId\Entities\SpecialIdCategory;
use Modules\SpecialId\Entities\SpecialIdPlate;
use Modules\SpecialId\Entities\SpecialIdWare;
use Modules\SpecialId\Services\SpecialIds;
use Modules\SpecialId\Support\Effects;

/** Daftar ID yang dijual atau dibagikan: nilai, kategori, harga, durasi, warna 1-4, efek, dan piringan per level. */
class WareController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'special-ids';

    public function index(Content $content)
    {
        return $content->title('ID Khusus')->body($this->grid());
    }

    public function create(Content $content)
    {
        return parent::create($content->title('ID Khusus')->body($this->form()));
    }

    public function edit($id, Content $content)
    {
        return parent::edit($id, $content->title('ID Khusus')->body($this->form()->edit($id)));
    }

    protected function grid()
    {
        $grid = new Grid(new SpecialIdWare());
        $grid->id('ID');
        $grid->column('value', 'ID')->display(fn ($v) => '<b style="font-size:16px">' . e((string) $v) . '</b>');
        $grid->column('category_id', 'Kategori')->display(fn ($v) => optional(SpecialIdCategory::query()->find($v))->name ?? '-');
        $grid->column('price', 'Harga (koin)')->display(fn ($v) => number_format((int) $v));
        $grid->column('days', 'Hari')->display(fn ($v) => (int) $v === 0 ? 'Selamanya' : (int) $v . ' hari');
        $grid->column('plate_level', 'Piringan level');
        $grid->column('effect', 'Efek')->display(fn ($v) => Effects::options()[$v] ?? $v);
        $grid->column('warna', 'Warna')->display(function () {
            $out = '';
            foreach ([$this->color, $this->color2, $this->color3, $this->color4] as $c) {
                if (is_string($c) && trim($c) !== '') {
                    $out .= '<span style="display:inline-block;width:16px;height:16px;border-radius:4px;margin-right:3px;background:' . e($c) . '"></span>';
                }
            }

            return $out ?: '-';
        });
        $grid->column('capsule_radius', 'Radius');
        $grid->column('capsule_height', 'Tinggi');
        $grid->column('number_size', 'Angka');
        $grid->column('status', 'Aktif')->using([0 => 'Tidak', 1 => 'Ya']);
        $grid->column('for_sale', 'Dijual')->using([0 => 'Tidak', 1 => 'Ya']);
        $grid->column('pemilik', 'Pemilik')->display(function () {
            $owner = SpecialIds::currentOwner((int) $this->id);

            return $owner === null ? '<span style="color:#0a0">Bebas</span>' : 'User ' . (int) $owner->user_id;
        });
        $grid->model()->orderBy('value');
        $grid->disableExport();
        $grid->filter(function (Grid\Filter $filter): void {
            $filter->equal('category_id', 'Kategori')->select(SpecialIdCategory::query()->pluck('name', 'id'));
            $filter->like('value', 'ID');
            $filter->equal('status', 'Aktif')->select([0 => 'Tidak', 1 => 'Ya']);
        });
        $this->extendGrid($grid);

        return $grid;
    }

    protected function form()
    {
        $form = new Form(new SpecialIdWare());

        $form->text('value', 'ID (2-10 huruf/angka)')->required()->rules('required|min:2|max:10|regex:/^[A-Za-z0-9]+$/|unique:special_id_wares,value,{{id}}')
            ->help('Selalu ditampilkan kapital. Contoh 77 atau AAA.');
        $form->select('category_id', 'Kategori')->options(SpecialIdCategory::query()->orderBy('sort')->pluck('name', 'id'));
        $form->number('price', 'Harga (koin)')->default(0)->min(0);
        $form->number('days', 'Durasi (hari, 0 = selamanya)')->default(30)->min(0)->help('Durasi mulai berjalan saat ID dipakai pertama kali.');
        $form->number('vip_level', 'Level VIP minimal (0 = semua)')->default(0)->min(0)->max(7);

        $form->color('color', 'Warna 1')->default('#FFD700');
        $form->color('color2', 'Warna 2 (opsional)');
        $form->color('color3', 'Warna 3 (opsional)');
        $form->color('color4', 'Warna 4 (opsional)');
        $form->html('<div style="color:#888;margin:-8px 0 12px">Isi 1 warna untuk warna tetap, atau 2-4 warna untuk gradasi berjalan.</div>')->plain();

        $form->color('capsule_color', 'Warna kapsul (latar angka)')->default('#6B4BC8')
            ->help('Latar bulat di belakang angka, seperti kapsul ungu di profil.');
        $form->color('capsule_color2', 'Warna kapsul 2 (opsional, gradasi)');
        $form->number('capsule_radius', 'Radius kapsul')->default(20)->min(0)->max(40)
            ->help('Kelengkungan sudut kapsul. 0 = kotak, 20 = bulat, 40 = bulat penuh.');
        $form->number('capsule_height', 'Tinggi kapsul (px)')->default(22)->min(14)->max(44)
            ->help('Tinggi kolom angka di belakang ID. 22 = pendek (bawaan), 26 = setinggi piringan SVGA.');
        $form->number('number_size', 'Ukuran angka (px)')->default(15)->min(10)->max(28)
            ->help('Besar angka ID di dalam kapsul. Makin besar makin menonjol.');
        $form->select('shine_style', 'Gaya kilau')->options([
            'sweep' => 'Lewat (garis cahaya melintas angka)',
            'orbit' => 'Mengelilingi (cahaya berputar di tepi angka)',
        ])->default('sweep');
        $form->color('shine_color', 'Warna kilau')->default('#FFFFFF')
            ->help('Warna garis cahaya yang lewat di atas angka. Dipakai kalau efek = Kilau (mengkilap).');
        $form->number('shine_speed', 'Kecepatan kilau (detik per putaran)')->default(3)->min(1)->max(10)
            ->help('Makin kecil makin cepat.');
        $form->select('effect', 'Efek')->options(Effects::options())->default('static');
        $form->select('plate_level', 'Piringan (level)')->options(
            SpecialIdPlate::query()->orderBy('level')->pluck('level', 'level')->map(fn ($l) => 'Level ' . $l)
        )->help('Piringan SVGA yang tampil di samping angka ID.');

        $form->switch('status', 'Aktif')->default(1);
        $form->switch('for_sale', 'Dijual di store')->default(1);

        $form->tools(function (Form\Tools $tools): void {
            $tools->disableView();
        });

        return $form;
    }
}
