<?php

namespace Modules\Vip\Admin;

use App\Admin\Controllers\MainController;
use Encore\Admin\Controllers\HasResourceActions;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Modules\Vip\Models\VipWare;

/** The wares a level hands out: the identity row and the assets grid of each VIP level. */
class VipWareController extends MainController
{
    use HasResourceActions;

    public $permission_name = 'vip-wares';

    public function index(Content $content)
    {
        return $content->title('VIP Wares')->body($this->grid());
    }

    public function create(Content $content)
    {
        return parent::create($content->title('VIP Wares')->body($this->form()));
    }

    public function edit($id, Content $content)
    {
        return parent::edit($id, $content->title('VIP Wares')->body($this->form()->edit($id)));
    }

    /**
     * One row per level and item: the seed already made them, so saving a frame for VIP 1 updates that row
     * instead of inserting a second one (the table refuses a duplicate level + item).
     */
    public function store()
    {
        $level = (int) request('level');
        $item = trim((string) request('item'));
        $existing = $level > 0 && $item !== ''
            ? VipWare::query()->where('level', $level)->where('item', $item)->first()
            : null;

        return $existing ? $this->form()->update($existing->id) : $this->form()->store();
    }

    protected function grid()
    {
        $grid = new Grid(new VipWare());
        $grid->model()->orderBy('level')->orderBy('sort');

        $grid->column('level', 'Level')->sortable();
        $grid->filter(function ($filter): void {
            $filter->equal('level', 'Level');
            $filter->equal('section', 'Section')->select(['identity' => 'Identity', 'assets' => 'Assets']);
        });
        $grid->column('section', 'Section');
        $grid->column('item', 'Item');
        $grid->column('title', 'Title');
        $grid->column('media_url', 'File')->downloadable();
        $grid->column('value', 'Value');
        $grid->column('sort', 'Order')->sortable();

        $grid->disableExport();

        return $grid;
    }

    protected function form()
    {
        $form = new Form(new VipWare());

        $form->number('level', 'Level')->required()->min(1)->max(99);
        $form->select('section', 'Section')->options(['identity' => 'Identity', 'assets' => 'Assets'])->default('identity');
        $form->select('item', 'Item')->options([
            'frame' => 'Identity: Frame', 'title' => 'Identity: Title', 'name' => 'Identity: Name (warna nama user)', 'badge' => 'Identity: Badge',
            'entry_banner' => 'Identity: Entry Banner', 'profile_card' => 'Identity: Profile Card',
            'chat_bubble' => 'Identity: Chat Bubble',
            'entrance' => 'Assets: Entrance', 'gif_avatar' => 'Assets: GIF Avatar', 'room_theme' => 'Assets: Room Theme',
        ])->required();
        $form->text('title', 'Title')->help('Boleh kosong: diisi dari nama item.');
        $form->number('type', 'Ware type')->default(0)->help('Biarkan 0. Warna nama memakai 18 dan diisi otomatis saat Item = Name / Chat Color; jenis lain ditentukan oleh Item.');
        // The Store item this row points to: a frame, a bubble or an entrance already sold in the Store. Buying the VIP puts it in the
        // user's bag as an item of that VIP, and the Store's own equip screen wears it and takes it off.
        $form->select('ware_id', 'Store item')->options(function () {
            // one list with the kind in front of each name: the form is built before an Item is picked, so it cannot wait for one
            $kinds = [4 => 'Frame', 5 => 'Bubble', 6 => 'Entrance', 12 => 'Wabble', 28 => 'Profile frame'];

            return \DB::table('wares')->whereIn('type', array_keys($kinds))->orderBy('type')->orderBy('id')->limit(500)->get()
                ->mapWithKeys(fn ($w) => [(int) $w->id => '[' . $kinds[(int) $w->type] . '] #' . $w->id . ' ' . ($w->title ?: $w->name ?: 'item')])->all();
        })->help('Pick the Store item (frame, bubble, entrance ...) this row gives. It is linked to this level and handed over with the VIP.');
        $form->file('media_url', 'File (SVGA, VAP, MP4, GIF, PNG or WebP)')->move('vip')->uniqueName();
        $form->text('value', 'Value')->help('A text, or empty. Item Title: leave it empty and the app shows VIP<level> automatically; fill it to show your own title. For the name colour use the four colour boxes below instead.');
        // the name colour: one colour is a plain colour, two to four make the name flow like a rainbow (they are saved into Value)
        // Optional on every other item: a frame, a title or a bubble has no colours, so the boxes are left empty and never block the save
        $form->color('color_1', 'Name colour 1')->rules(['nullable'])
            ->help('Name only. Leave empty for a frame, title, bubble or entrance. One colour = a plain name; two to four = a flowing rainbow name.');
        $form->color('color_2', 'Name colour 2')->rules(['nullable'])->help('Optional');
        $form->color('color_3', 'Name colour 3')->rules(['nullable'])->help('Optional');
        $form->color('color_4', 'Name colour 4')->rules(['nullable'])->help('Optional');
        $form->number('sort', 'Order')->default(0);

        // editing a Name row: the saved "#a,#b,#c" fills the boxes again
        $form->editing(function (Form $form): void {
            $stored = (string) ($form->model()->value ?? '');
            if (str_starts_with($stored, '#')) {
                foreach (array_slice(explode(',', $stored), 0, 4) as $i => $hex) {
                    $form->model()->{'color_' . ($i + 1)} = trim($hex);
                }
            }
        });

        $form->saving(function (Form $form): void {
            // the Store side of the row: the chosen item belongs to this level and is active for the VIP; the one it replaced lets go
            $before = $form->model()->exists ? (int) $form->model()->ware_id : 0;
            $now = (int) $form->ware_id;
            if ($before > 0 && $before !== $now) {
                // level is what the store card reads as the VIP tag: the item it lets go goes back to being an ordinary item
                \DB::table('wares')->where('id', $before)->update(['is_active_for_vip' => 0, 'level' => 0]);
            }
            if ($now > 0) {
                \DB::table('wares')->where('id', $now)->update(['level' => (int) $form->level, 'is_active_for_vip' => 1]);
            }
            $item = (string) $form->item;
            if (trim((string) $form->title) === '') {
                $form->title = ucwords(str_replace('_', ' ', $item));
            }
            $form->section = in_array($item, ['entrance', 'gif_avatar', 'room_theme'], true) ? 'assets' : 'identity';
            // 'name' and 'chat_color' are the same thing to the app (the name colour): both are read by VipService, so both write the
            // colours and take type 18. Whichever the admin picks works.
            if ($item === 'name' || $item === 'chat_color') {
                $form->type = 18;
                // the name colour IS this item: with no colour there is nothing to sell, so it is the one item that must have one
                $typed = array_filter(array_map(fn ($b) => trim((string) request()->input($b, '')), ['color_1', 'color_2', 'color_3', 'color_4']));
                if ($typed === []) {
                    throw \Illuminate\Validation\ValidationException::withMessages([
                        'color_1' => 'Name wajib punya minimal satu warna nama. Item lain (frame, title, bubble) boleh kosong.',
                    ]);
                }
                // up to four colours, in order, into the one text the app reads: "#ff0000,#ffd000,#00c853,#2979ff"
                $picked = [];
                foreach (['color_1', 'color_2', 'color_3', 'color_4'] as $box) {
                    $c = strtolower(trim((string) request()->input($box, '')));
                    if (preg_match('/^#[0-9a-f]{6}$/', $c)) {
                        $picked[] = $c;
                    }
                }
                if ($picked !== []) {
                    $form->value = implode(',', $picked);
                }
            }
            // the four boxes were only the way to write Value: they are not columns, so they leave the request before the update is built
            foreach (['color_1', 'color_2', 'color_3', 'color_4'] as $box) {
                request()->request->remove($box);
                request()->query->remove($box);
            }
        });

        // the four boxes are not columns: they are only the way to write Value, so they never reach the update
        $form->ignore(['color_1', 'color_2', 'color_3', 'color_4']);


        return $form;
    }
}
