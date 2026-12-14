<?php

namespace Modules\GamesUtd\Http\Controllers\Web;

use App\Admin\Controllers\MainController;
use Modules\GamesUtd\Entities\AllGame;
use Modules\GamesUtd\Entities\CoinGameUser;
use DB;
use Encore\Admin\Auth\Permission;
use Encore\Admin\Facades\Admin;
use Encore\Admin\Form;
use Encore\Admin\Grid;
use Encore\Admin\Layout\Content;
use Encore\Admin\Layout\Row;
use Encore\Admin\Show;
use Illuminate\Support\Facades\Blade;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

class AllGameController extends MainController
{

    public function store()
    {
        Permission::check('create-' . $this->permission_name);

        return parent::store();
    }
    protected $title = 'games';
    public $permission_name = 'games';

    
    public function show($id, Content $content)
    {
        return parent::show($id, $content
            ->title(trans('Games'))
            ->body($this->detail($id)));
    }

    /**
     * Edit interface.
     *
     * @param mixed $id
     * @param Content $content
     * @return Content
     */
    public function edit($id, Content $content)
    {
        return parent::edit($id, $content
            ->title(trans('Games'))
            ->body($this->form()->edit($id)));
    }

    public function create(Content $content)
    {
        return parent::create($content
            ->title(trans('Games'))
            ->body($this->form()));
    }
    public function index(Content $content)
    {
        if (request("from_date") != null && request("to_date") != null) {
            $from_date = request("from_date");
            $to_date = request("to_date");
        } else {
            $from_date  = now()->startOfMonth();
            $to_date    = now()->endOfMonth();
        }
        $results = CoinGameUser::select(DB::raw("
            SUM(CASE WHEN type = 0 THEN coins ELSE 0 END) AS total_lose,
            SUM(CASE WHEN type = 1 THEN coins ELSE 0 END) AS total_earn
        "))
            ->whereDate('created_at', '>=', $from_date)
            ->whereDate('created_at', '<=', $to_date)
            ->first();


        $total_lose = $results->total_lose;
        $total_earn = $results->total_earn;
        $result = $total_lose - $total_earn;
        return parent::index($content
            ->title(trans('All Games'))
            ->description('')
            ->row(function (Row $row) use ($result) {
                $row->column(6, $this->grid2());
                $row->column(6, Blade::render('<x-panel.stat-card :label="$label" icon="fa fa-gamepad" :value="$value" />', ['label' => __('Game profits'), 'value' => $result]));
            })

            ->row($this->grid()));
    }
    protected function grid2()
    {
        return view('games::admin.grid.Form.allGameForm')->render();
    }

   

    /**
     * Edit interface.
     *
     * @param mixed $id
     * @param Content $content
     * @return Content
     */
    
    protected function grid()
    {
        $grid = new Grid(new AllGame());

        $grid->column('id', __('Id'));
        $grid->column('is_enable', __('Enabled'))->switch();
        $grid->column('custom_id', __('custom_id'));
        $grid->column('name', __('Game name'));
        // The game's provider, by the row's provider_code.
        $grid->column('type', __('Provider'))->display(function () {
            return e(AllGame::providerLabel($this->provider_code));
        });
        $grid->column('url', __('Full Url'));
        $grid->column('mini_url', __('Mini Url'));
        // Encore's ->image() reads the admin upload disk, not the default disk the media urls are built from, so the
        // address is built here.
        $grid->column('image', __('Image'))->display(function ($path) {
            $url = getImagePath($path) ?: asset('images/image.png');
            return \App\Admin\Support\GridImage::product($url, $this->id);
        });

        $importUrl = url(config('admin.route.prefix') . '/all-games/import-json');
        $grid->tools(function ($tools) use ($importUrl) {
            $modalHtml = view('games::admin.grid.Form.importGamesModal', compact('importUrl'))->render();
            $tools->append(
                Blade::render('<div class="pnl-actions"><x-panel.button variant="primary" size="sm" icon="fa fa-cloud-download" data-modal="importJsonModal">{{ $import }}</x-panel.button></div>', ['import' => __('Import JSON')])
                . $modalHtml
            );
        });

        $this->extendGrid($grid);
        return $grid;
    }

    /**
     * Make a show builder.
     *
     * @param mixed $id
     * @return Show
     */
    protected function detail($id)
    {
        $show = new Show(AllGame::findOrFail($id));

        $show->field('id', __('Id'));
        $show->field('custom_id', __('custom_id'));
        $show->field('name', __('Game name'));
        $show->field('url', __('Url'));
        // The kit's detail row reads a cell holding only an <img> as empty, so the address is written beside the
        // picture.
        $show->field('image', __('Image'))->unescape()->as(function ($path) {
            $url = getImagePath($path) ?: asset('images/image.png');

            return '<img src="' . e($url) . '" alt="" width="200"><br><span>' . e($url) . '</span>';
        });

        return $show;
    }

    /**
     * Make a form builder.
     *
     * @return Form
     */
    protected function form()
    {
        $form = new Form(new AllGame());
        $this->disableFormTools($form);
        $form->text('custom_id', __('custom_id'));
        // One box in the panel's default language; the other languages come from the translation screen.
        $form->text('name', __('Game name'))->rules(['required', 'string', 'max:191']);
        $form->select('type', __('type'))->options(
            [
                AllGame::TYPE_UTD_GAMES => __('UTD Game'),
            ]
        )->default(AllGame::TYPE_UTD_GAMES);
        $form->image('image', __('Image'));
        $form->switch('is_enable', __('Enabled'));

        // Picks which of the three links below the app gets for this game.
        $form->select('screen_mode', __('screen_mode'))->options(
            [
                0 => __('Half Screen'),
                1 => __('Full Screen'),
                2 => __('HD Half Screen'),
            ]
        )->default(0)
            ->help(__('Display mode of the game. It selects which link below the app loads: Half Screen → Half Screen Link, Full Screen → Full Screen Link, HD Half Screen → HD Half Screen Link.'));

        $form->url('url', __('Full Screen Link'))
            ->help(__('Used when display mode = Full Screen.'));
        $form->url('mini_url', __('Half Screen Link'))
            ->help(__('Used when display mode = Half Screen.'));
        $form->url('hd_url', __('HD Half Screen Link'))
            ->help(__('Used when display mode = HD Half Screen.'));

        // The height of the game's web view, as a percentage of the screen.
        $form->text('height', __('height'))
            ->help(__('Web view height (%) applied when display mode = Full Screen.'));
        $form->text('height_image', __('height_image'))
            ->help(__('Safe-area / image height (%) used by the app layout.'));

        return $form;
    }


    /** Imports games from a JSON url or from pasted JSON. */
    public function importJson(Request $request)
    {
        if (!Admin::user()->can('*')) Permission::check('edit-' . $this->permission_name);

        if ((int) $request->input('game_type', AllGame::TYPE_UTD_GAMES) !== AllGame::TYPE_UTD_GAMES) {
            admin_toastr(__('Only UTD Games can be imported'), 'error');
            return back();
        }
        $jsonUrl = $request->input('json_url');
        $jsonData = $request->input('json_data');
        $games = null;

        // Pasted JSON wins over the url.
        if (!empty(trim($jsonData ?? ''))) {
            $games = json_decode($jsonData, true);
            if (json_last_error() !== JSON_ERROR_NONE) {
                admin_toastr(__('Invalid JSON format: :error', ['error' => json_last_error_msg()]), 'error');
                return back();
            }
        } elseif (!empty(trim($jsonUrl ?? ''))) {
            try {
                $response = Http::withoutVerifying()->timeout(15)->get($jsonUrl);
                if (!$response->successful()) {
                    admin_toastr(__('Failed to fetch JSON from URL. HTTP Status: :status', ['status' => $response->status()]), 'error');
                    return back();
                }
                $games = $response->json();
            } catch (\Exception $e) {
                Log::error('[AllGameController] importJson fetch failed', \App\Support\FailureForLog::of($e));
                admin_toastr(__('Error fetching URL: :error', ['error' => $e->getMessage()]), 'error');
                return back();
            }
        } else {
            admin_toastr(__('Please provide a JSON URL or paste JSON data'), 'error');
            return back();
        }

        if (!is_array($games) || empty($games)) {
            admin_toastr(__('JSON must be a non-empty array of game objects'), 'error');
            return back();
        }

        foreach ($games as $index => $game) {
            if (!isset($game['gameId']) || !isset($game['name']) || !isset($game['full_url'])) {
                admin_toastr("Game at index {$index} is missing required fields (gameId, name, full_url)", 'error');
                return back();
            }
        }

        $imported = 0;
        $updated = 0;

        foreach ($games as $game) {
            $data = [
                'custom_id' => $game['gameId'],
                // The provider's 'title' is Chinese and `name` is the Arabic column, so both languages start from the
                // English name; the admin translates from the panel.
                'name'      => $game['name'],
                'name_en'   => $game['name'],
                'url'       => $game['full_url'] ?? null,
                'hd_url'    => $game['hd_url'] ?? null,
                'mini_url'  => $game['half_url'] ?? null,
                'type'      => AllGame::TYPE_UTD_GAMES,
            ];

            $existing = AllGame::where('custom_id', $game['gameId'])->first();

            if ($existing) {
                $existing->update($data);
                $updated++;
            } else {
                $data['is_enable'] = 1;
                AllGame::create($data);
                $imported++;
            }
        }

        admin_toastr("Import completed! {$imported} new games added, {$updated} games updated.", 'success');
        return redirect(url(config('admin.route.prefix') . '/all-games'));
    }

}
