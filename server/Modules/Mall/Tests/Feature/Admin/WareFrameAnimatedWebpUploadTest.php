<?php

namespace Modules\Mall\Tests\Feature\Admin;

use App\Facades\CustomNotification;
use App\Models\Admin;
use Illuminate\Foundation\Testing\DatabaseTransactions;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use Tests\Concerns\ProvisionsAdminRbac;
use Tests\TestCase;

/**
 * An admin saves a frame (kind 4) whose animation is an animated WebP, as the products form posts it: a picture in
 * show_img, the WebP in img2, and
 * whatever the animation type list holds. Frames take SVGA, MP4, VAP and WebP.
 */
class WareFrameAnimatedWebpUploadTest extends TestCase
{
    use DatabaseTransactions;
    use ProvisionsAdminRbac;
    use \Modules\Mall\Tests\Support\RequiresFeatures;

    protected function setUp(): void
    {
        parent::setUp();
        $this->requireFeatures('Mall');
        Queue::fake();
        Http::fake(['*' => Http::response([], 200)]);
        CustomNotification::spy();
        DB::table('app_features')->updateOrInsert(['slug' => 'mall'], ['status' => 1]);
        Cache::forget('app_feature_status_mall');
    }

    private function admin(): Admin
    {
        $id = DB::table('admin_users')->insertGetId([
            'email' => 'webp-' . uniqid(), 'password' => bcrypt('x'), 'name' => 'webp',
            'type' => 'employee', 'created_at' => now(), 'updated_at' => now(),
        ]);
        DB::table('admin_role_users')->insert(['role_id' => $this->adminRoleId('administrator'), 'user_id' => $id, 'created_at' => now(), 'updated_at' => now()]);

        return Admin::find($id);
    }

    private function webp(): UploadedFile
    {
        $path = tempnam(sys_get_temp_dir(), 'webp');
        copy(__DIR__ . '/../../Fixtures/media/animated-16.webp', $path);

        return new UploadedFile($path, 'frame vip7.webp', 'image/webp', null, true);
    }

    /** @return array{0: ?object, 1: string} the saved row (or null) and what the form answered when it refused */
    private function saveFrame(?string $chosenType): array
    {
        $name = 'QA-webp-' . uniqid();
        $post = ['type' => 4, 'get_type' => 4, 'name' => $name, 'price' => 50, 'expire' => 7, 'enable' => 'on',
            'show_img' => UploadedFile::fake()->image('p.png', 10, 10), 'img2' => $this->webp()];
        if ($chosenType !== null) {
            $post['image_type1'] = $chosenType;
        }
        $response = $this->actingAs($this->admin(), 'admin')->post('/admin/wares', $post);
        $errors = session('errors');
        $said = $errors ? implode(' / ', $errors->all()) : ($response->status() . ' ' . substr(strip_tags((string) $response->getContent()), 0, 160));

        return [DB::table('wares')->where('name', $name)->first(), $said];
    }

    public function test_the_type_list_of_the_products_form_offers_an_animated_webp(): void
    {
        $html = $this->actingAs($this->admin(), 'admin')->get('/admin/wares/create?type=4')->assertOk()->getContent();

        $doc = new \DOMDocument();
        @$doc->loadHTML('<?xml encoding="utf-8"?>' . $html);
        $values = [];
        foreach ((new \DOMXPath($doc))->query('//select[@name="image_type1"]/option') as $option) {
            $values[] = $option->getAttribute('value');
        }

        // the detection answers `webp` for an animated WebP (MediaTypeDetector) and the page selects the option of that value
        $this->assertContains('webp', $values, 'the auto detection finds an option to select');
    }

    public function test_a_frame_with_an_animated_webp_saves_as_webp_with_the_type_the_form_holds(): void
    {
        $wrong = [];
        // what the form posts: no type, the one the detection selected (webp), the still picture, or a kind that is not an animation container
        foreach ([null, '', 'webp', 'png', 'mp4', 'lottie'] as $chosen) {
            [$row, $said] = $this->saveFrame($chosen);
            $label = $chosen === null ? '(no type posted)' : "'{$chosen}'";
            if ($row === null) {
                $wrong[] = "{$label}: refused ({$said})";
            } elseif ($row->image_type !== 'webp') {
                $wrong[] = "{$label}: saved as image_type '{$row->image_type}'";
            }
        }

        $this->assertSame([], $wrong, 'an animated WebP frame must save, stored as webp');
    }

    /** a type the admin set by hand to an animation container the file is not (MediaTypeForm::refuseContradiction) is refused, and says why */
    public function test_an_animated_webp_posted_as_another_container_is_refused_with_its_reason(): void
    {
        foreach (['svga', 'vap', 'alpha', 'pag'] as $claimed) {
            [$row, $said] = $this->saveFrame($claimed);
            $this->assertNull($row, "'{$claimed}' with a WebP file was saved");
            $this->assertStringContainsString('WEBP', $said, "'{$claimed}': the refusal names what the file is");
        }
    }
}
