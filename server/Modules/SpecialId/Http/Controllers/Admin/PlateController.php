<?php

declare(strict_types=1);

namespace Modules\SpecialId\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\SpecialId\Entities\SpecialIdPlate;

/**
 * Piringan (ikon) per level: SVGA/WebP/GIF/PNG yang digambar DI SAMPING angka ID di app, seperti ikon lalu angkanya
 * (mis. [ikon] 1000). Satu baris per level, jadi level 1 sampai 8 punya ikon sendiri dan level 9 dan seterusnya tinggal
 * ditambah barisnya tanpa build ulang.
 */
class PlateController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'special-id-plates';

    public function index(Content $content)
    {
        return $content->title('Piringan ID per Level')->body($this->grid());
    }

    public function create(Content $content)
    {
        return parent::create($content->title('Piringan ID per Level')->body($this->form()));
    }

    public function edit($id, Content $content)
    {
        return parent::edit($id, $content->title('Piringan ID per Level')->body($this->form()->edit($id)));
    }

    protected function grid()
    {
        $grid = new Grid(new SpecialIdPlate());
        $grid->id('ID');
        $grid->column('level', 'Level')->sortable();
        $grid->column('image', 'Berkas')->display(function ($v) {
            if (! is_string($v) || trim($v) === '') {
                return '<span style="color:#c00">belum ada</span>';
            }
            $url = function_exists('getImagePath') ? getImagePath($v) : asset('storage/' . ltrim($v, '/'));

            return '<a href="' . e($url) . '" target="_blank">' . e(basename($v)) . '</a>';
        });
        $grid->column('image_type', 'Jenis');
        $grid->model()->orderBy('level');
        $grid->disableExport();
        $grid->disableFilter();
        $this->extendGrid($grid);

        return $grid;
    }

    protected function form()
    {
        $form = new Form(new SpecialIdPlate());
        $form->number('level', 'Level')->required()->min(1)->rules('required|min:1|unique:special_id_plates,level,{{id}}');
        $form->file('image', 'Berkas piringan')->uniqueName()
            ->help('SVGA, WebP, GIF, PNG atau JPG. Ikon ini tampil di samping angka ID.');
        $form->select('image_type', 'Jenis berkas')->options([
            'svga' => 'SVGA',
            'webp' => 'WebP',
            'gif' => 'GIF',
            'png' => 'PNG',
            'jpg' => 'JPG',
        ])->default('svga');
        $form->tools(function (Form\Tools $tools): void {
            $tools->disableView();
        });

        return $form;
    }
}
