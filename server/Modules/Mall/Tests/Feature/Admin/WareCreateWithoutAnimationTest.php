<?php

namespace Modules\Mall\Tests\Feature\Admin;

use App\Admin\Support\MediaTypeForm;
use App\Services\Media\MediaTypeResolver;
use Illuminate\Http\RedirectResponse;
use Tests\TestCase;

/**
 * A store item with no animation file can be created: on create with no svga uploaded there is no media type to
 * resolve, and the animation file is
 * optional. A refusal while editing must be visible to the admin.
 */
class WareCreateWithoutAnimationTest extends TestCase
{
    /**
     * The exact inputs of "creating an item with no animation file": nothing detected, nothing posted, nothing
     * stored. Null here must not abort the save.
     */
    public function test_resolver_returns_null_when_there_is_no_animation_anywhere(): void
    {
        $this->assertNull(MediaTypeResolver::resolve(
            detected: null,
            posted: null,
            previous: null,
        ));
    }

    /**
     * The guard in every screen that enforces a type must be reachable only while editing: an `is_null(...)` check
     * with no isEditing() beside it would
     * also refuse a new item.
     */
    #[\PHPUnit\Framework\Attributes\Group('needs:Vip')]
    public function test_type_guards_are_scoped_to_editing(): void
    {
        $guards = [
            'Modules/Mall/Admin/Controllers/WareController.php',
            'Modules/Vip/Http/Controllers/web/OvipGiftTapController.php',
        ];

        foreach ($guards as $file) {
            $source = file_get_contents(base_path($file));

            $this->assertMatchesRegularExpression(
                '/isEditing\(\)\s*&&\s*is_null\(\$\w+\)|\$isEditing\s*&&\s*is_null\(\$\w+\)/',
                $source,
                "{$file} must only demand a media type while editing — on create the animation file is optional"
            );
        }
    }

    /**
     * A refusal has to be something the admin can see: laravel-admin renders an `error` MessageBag from the session
     * (partials/alerts.blade.php), while
     * a flashed alert() is lost in a pjax submit.
     */
    public function test_refusal_carries_a_visible_error_bag(): void
    {
        $response = MediaTypeForm::typeRequiredResponse();

        $this->assertInstanceOf(RedirectResponse::class, $response);

        $error = $response->getSession()->get('error');
        $this->assertNotNull($error, 'the refusal must put an `error` bag in the session');
        $this->assertNotEmpty($error->get('title'));
        $this->assertNotEmpty($error->get('message'));
    }

    /**
     * The screens that stopped enforcing (or never enforced) must not carry the
     * old invisible pattern either.
     */
    #[\PHPUnit\Framework\Attributes\Group('needs:Vip')]
    public function test_no_ware_screen_still_uses_the_invisible_flash_refusal(): void
    {
        $screens = [
            'Modules/Mall/Admin/Controllers/WareController.php',
            'Modules/Vip/Http/Controllers/web/OvipGiftTapController.php',
        ];

        foreach ($screens as $file) {
            $this->assertStringNotContainsString(
                "flash('show_alert'",
                file_get_contents(base_path($file)),
                "{$file} still refuses with the flash+redirect the pjax submit swallows"
            );
        }
    }
}
