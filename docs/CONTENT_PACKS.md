# Content packs

A content pack is a folder (or a Flutter package) holding everything a consumer app needs to show rewards: rules, items, collections and image files.

```
my_pack/
  manifest.json
  catalog.json
  gamification.json
  assets/...
```

## manifest.json

```json
{
  "schema_version": 1,
  "pack_id": "demo_space",
  "version": "1.0.0",
  "name": "Space Adventure (demo)",
  "catalog": "catalog.json",
  "gamification": "gamification.json",
  "min_kit_api": 1,
  "budgets": { "svg_bytes": 102400, "raster_bytes": 524288, "glb_bytes": 5242880, "max_raster_pixels": 2048 }
}
```

`pack_id` and `version` must equal the values in `catalog.json`. `budgets` is optional.

## catalog.json

Contains `assets`, `items`, `collections`.

| Asset field | Meaning |
|-------------|---------|
| `id`, `path`, `format` | `format` is one of `svg png webp jpg glb gltf`. `path` is relative, forward slashes, inside the pack. |
| `sha256`, `bytes`, `width`, `height` | Filled in by `sync`. Checked by `validate`. |
| `provenance` | `creator`, `source`, `license` are required. `attribution` and `modifications` are optional. Use `source: "original"` for assets made for the pack. |

| Item field | Meaning |
|------------|---------|
| `id` | Permanent. Never reuse an id for different content. Ship a new item instead. |
| `category` | Free-form (`sticker`, `badge`, `character`, `hat`, `furniture`...). |
| `rarity` | Label only (`common`, `uncommon`, `rare`, `special`). It never changes how items are granted. |
| `thumbnail`, `assets` | Asset ids. |
| `stackable` | When true, repeat grants increase quantity. |
| `attributes` | Extension data for later features (slots, placement). |

Collections list item ids and may carry `rewards` (XP or items) granted once on completion.

## Tool

Run from `tools/content_tool`:

```powershell
dart run bin/playful_content.dart validate ../../content/demo_pack          # errors fail, warnings print
dart run bin/playful_content.dart validate ../../content/demo_pack --strict # warnings fail too
dart run bin/playful_content.dart sync ../../content/demo_pack              # refresh hashes and sizes
dart run bin/playful_content.dart preview ../../content/demo_pack           # writes preview.html
```

`validate` checks: manifest and JSON shape, duplicate ids, dangling references from items, collections, achievements and reward rules, missing files, path escapes, extension versus format, size budgets, SHA-256 and byte size, dimensions, corrupt or truncated PNG/JPEG/WebP, unsafe SVG (scripts, event handlers, external references), GLB header and JSON, provenance fields, orphan and unused assets.

Licenses containing "pending" produce a warning, because the owner has not yet chosen the project license.

## Loading in an app

```dart
ContentPack.fromBundle('playful_demo_pack');     // pack shipped as a Flutter package
ContentPack.fromDirectory('/path/to/pack');      // pack on disk
```

Loading checks structure and references and throws `ContentPackException` listing every problem. It does not hash files, so run `validate` in CI.

## Budgets and loading behavior

Defaults: SVG 100 KB, PNG/WebP/JPEG 512 KB and 2048 px per side, GLB 5 MB. Assets load lazily when a widget needs them. Flutter's image cache and `flutter_svg`'s picture cache handle reuse. No catalog-wide preloading is done.
