<?php

namespace Modules\Mall\Support;

use Illuminate\Support\Facades\Storage;
use Modules\Mall\Admin\Support\WareFormFields;
use Modules\Mall\Models\Ware;

/**
 * Deletes the pictures of a deleted product: the files its kind keeps, and never a file another product still shows.
 * Form::destroy cannot do it, because a delete names no kind.
 * A column is plain text and the disk also holds files of other features, so only what the panel's upload could have
 * written is removed: a plain path under its image or file folder (admin.upload.directory, images/ and files/).
 */
final class WarePictures
{
    /**
     * What the row holds on the disk, read while the row is still in memory.
     *
     * @return list<string>
     */
    public static function of(Ware $ware): array
    {
        $paths = [];
        foreach (WareFormFields::fileColumns($ware->type) as $column) {
            $path = $ware->getAttribute($column);
            if (is_string($path) && self::isAnUpload($path)) {
                $paths[] = $path;
            }
        }

        return array_values(array_unique($paths));
    }

    /**
     * Removes the files from the panel's upload disk, except the ones a product that is still there points at (a copy of a product shares its
     * pictures; the last of them to go takes the file with it).
     *
     * @param list<string> $paths
     */
    public static function wipe(array $paths): void
    {
        $disk = Storage::disk(config('admin.upload.disk'));
        foreach ($paths as $path) {
            if (Ware::query()->where('show_img', $path)->orWhere('img2', $path)->exists()) {
                continue;
            }
            $disk->delete($path);
        }
    }

    /**
     * Could the panel's upload have written this path: under the image or the file folder, and every part after it a plain name. A bare name,
     * like the 1.png the product form and the demo catalogue use as the placeholder, has no folder, so it is not one.
     */
    private static function isAnUpload(string $path): bool
    {
        // the disk reads a backslash as a slash (images/..\chat\x is chat/x) and refuses a control character, so neither is in a name the panel gave
        if (str_contains($path, '\\') || preg_match('/\p{C}/u', $path) !== 0) {
            return false;
        }

        foreach (['image', 'file'] as $kind) {
            $folder = trim((string) config("admin.upload.directory.{$kind}"), '/');
            if ($folder === '' || ! str_starts_with($path, $folder . '/')) {
                continue;
            }
            foreach (explode('/', substr($path, strlen($folder) + 1)) as $name) {
                // an empty part (images/, images//x), "." and ".." climbing out of the folder, and a hidden name are not names the panel gives
                if ($name === '' || $name[0] === '.') {
                    return false;
                }
            }

            return true;
        }

        return false;
    }
}
