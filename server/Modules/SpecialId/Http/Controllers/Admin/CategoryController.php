<?php

declare(strict_types=1);

namespace Modules\SpecialId\Http\Controllers\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\SpecialId\Entities\SpecialIdCategory;

/** Kategori ID: tab yang dilihat user di store. */
class CategoryController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'special-id-categories';

    public function index(Content $content)
    {
        return $content->title('Kategori ID')->body($this->grid());
    }

    public function create(Content $content)
    {
        return parent::create($content->title('Kategori ID')->body($this->form()));
    }

    public function edit($id, Content $content)
    {
        return parent::edit($id, $content->title('Kategori ID')->body($this->form()->edit($id)));
    }

    protected function grid()
    {
        $grid = new Grid(new SpecialIdCategory());
        $grid->id('ID');
        $grid->column('name', 'Nama');
        $grid->column('sort', 'Urutan')->sortable();
        $grid->column('status', 'Aktif')->using([0 => 'Tidak', 1 => 'Ya']);
        $grid->column('created_at', 'Dibuat');
        $grid->model()->orderBy('sort')->orderBy('id');
        $grid->disableExport();
        $this->extendGrid($grid);

        return $grid;
    }

    protected function form()
    {
        $form = new Form(new SpecialIdCategory());
        $form->text('name', 'Nama kategori')->required()->rules('required|max:100');
        $form->number('sort', 'Urutan')->default(0)->min(0);
        $form->switch('status', 'Aktif')->default(1);
        $form->tools(function (Form\Tools $tools): void {
            $tools->disableView();
        });

        return $form;
    }
}
