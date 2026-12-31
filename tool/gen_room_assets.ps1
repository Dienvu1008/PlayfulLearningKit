# Generates the original "My Bedroom" demo art (background and furniture) as SVG
# and extends the demo pack catalog and rules with the room content.
# Run from the repository root:  powershell -File tool/gen_room_assets.ps1
# Afterwards run:  dart run bin/playful_content.dart sync ../../content/demo_pack   (in tools/content_tool)
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..\content\demo_pack'
$out = Join-Path $root 'assets\room'
New-Item -ItemType Directory -Force $out | Out-Null
$enc = New-Object System.Text.UTF8Encoding($false)

function Save($name, $w, $h, $body) {
  $svg = "<svg xmlns=`"http://www.w3.org/2000/svg`" viewBox=`"0 0 $w $h`" width=`"$w`" height=`"$h`">$body</svg>"
  [IO.File]::WriteAllText((Join-Path $out "$name.svg"), $svg, $enc)
}

# Background 400x300. Wall above y=180 (60%), floor below.
$planks = ''
foreach ($y in 195, 215, 237, 262, 290) { $planks += "<path d=`"M0 $y H400`" stroke=`"#B9844A`" stroke-width=`"2`" opacity=`".55`"/>" }
Save 'bg_bedroom' 400 300 @"
<rect width="400" height="180" fill="#CFE3FF"/><rect y="180" width="400" height="120" fill="#E0B073"/>$planks
<rect y="174" width="400" height="8" fill="#F5F0E6"/>
<rect x="150" y="36" width="100" height="84" rx="6" fill="#2B2F5B" stroke="#F5F0E6" stroke-width="6"/>
<path d="M200 36v84M150 78h100" stroke="#F5F0E6" stroke-width="4"/>
<circle cx="172" cy="56" r="2.5" fill="#fff"/><circle cx="228" cy="100" r="2" fill="#fff"/><circle cx="182" cy="104" r="1.8" fill="#fff"/><circle cx="224" cy="52" r="2.2" fill="#FFE9A8"/>
"@

# Furniture. Floor items have their bottom edge on the bottom of the canvas.
Save 'bed_blue' 200 120 @'
<rect x="8" y="30" width="16" height="88" rx="6" fill="#8B5E34"/><rect x="176" y="50" width="16" height="68" rx="6" fill="#8B5E34"/>
<rect x="14" y="70" width="172" height="38" rx="8" fill="#A06F3E" stroke="#6E4724" stroke-width="3"/>
<rect x="20" y="52" width="160" height="30" rx="10" fill="#F4F6FA" stroke="#5B6B8C" stroke-width="3"/>
<rect x="26" y="40" width="44" height="22" rx="10" fill="#FFFFFF" stroke="#5B6B8C" stroke-width="3"/>
<path d="M76 56h104v26H76z" fill="#4C8DF0" stroke="#2B5FB8" stroke-width="3"/><path d="M96 56v26M122 56v26M148 56v26" stroke="#7FB0FF" stroke-width="3"/>
'@
Save 'rug_star' 160 60 @'
<ellipse cx="80" cy="30" rx="76" ry="26" fill="#7C5CFC" stroke="#4C32C4" stroke-width="3"/><ellipse cx="80" cy="30" rx="58" ry="19" fill="#9B83FF"/>
<path d="M80 14l5 10 11 1-8 7 2 11-10-6-10 6 2-11-8-7 11-1z" fill="#FFD84D" stroke="#E5A100" stroke-width="2" stroke-linejoin="round"/>
'@
Save 'lamp_floor' 60 160 @'
<ellipse cx="30" cy="154" rx="20" ry="6" fill="#5B6B8C"/><rect x="27" y="56" width="6" height="98" fill="#5B6B8C"/>
<path d="M10 56L20 8h20l10 48z" fill="#FFD84D" stroke="#E5A100" stroke-width="3" stroke-linejoin="round"/><ellipse cx="30" cy="56" rx="20" ry="5" fill="#FFF3C4" stroke="#E5A100" stroke-width="2"/>
'@
Save 'plant_pot' 80 100 @'
<path d="M22 60h36l-5 36H27z" fill="#E5703A" stroke="#A8481C" stroke-width="3" stroke-linejoin="round"/><rect x="18" y="54" width="44" height="10" rx="4" fill="#F08A57" stroke="#A8481C" stroke-width="3"/>
<path d="M40 54C40 30 24 24 16 10c18 0 28 12 24 44zM40 54C42 28 56 22 66 12c-18-2-28 10-26 42z" fill="#5CC98A" stroke="#2E8B57" stroke-width="3" stroke-linejoin="round"/>
'@
Save 'poster_rocket' 100 130 @'
<rect x="4" y="4" width="92" height="122" rx="6" fill="#2B2F5B" stroke="#F5F0E6" stroke-width="5"/>
<path d="M50 24c14 10 18 30 14 48H36c-4-18 0-38 14-48z" fill="#F4F6FA" stroke="#9AA6C8" stroke-width="2"/><circle cx="50" cy="48" r="7" fill="#5AA9FF"/>
<path d="M36 72l-10 12 14-2zM64 72l10 12-14-2z" fill="#FF6B6B"/><path d="M44 74h12l-6 16z" fill="#FFA94D"/>
<circle cx="18" cy="22" r="2" fill="#fff"/><circle cx="82" cy="40" r="2" fill="#fff"/><circle cx="20" cy="100" r="2" fill="#FFE9A8"/><circle cx="80" cy="108" r="2" fill="#fff"/>
<text x="50" y="118" font-size="10" text-anchor="middle" fill="#FFE9A8" font-family="sans-serif">BLAST OFF</text>
'@
Save 'clock_wall' 80 80 @'
<circle cx="40" cy="40" r="36" fill="#FFF8E7" stroke="#E5703A" stroke-width="6"/>
<path d="M40 14v6M40 60v6M14 40h6M60 40h6" stroke="#5B6B8C" stroke-width="3" stroke-linecap="round"/>
<path d="M40 40V24M40 40l12 8" stroke="#2B2F5B" stroke-width="4" stroke-linecap="round"/><circle cx="40" cy="40" r="3" fill="#E5484D"/>
'@

# Room environment key item thumbnail: reuse the background.
Get-ChildItem $out | Select-Object Name, Length | Out-String | Write-Host

# ---- catalog and rules ----
$prov = [pscustomobject]@{ creator = 'PlayfulLearningKit contributors'; source = 'original'; license = 'LicenseRef-Pending-Owner-Decision'; modifications = 'none' }
function A($id, $file) { [pscustomobject]@{ id = $id; path = "assets/room/$file.svg"; format = 'svg'; provenance = $prov } }
$cat = Get-Content (Join-Path $root 'catalog.json') -Raw | ConvertFrom-Json
if ($cat.rooms) { Write-Host 'rooms already present; skipping catalog edit'; return }

$furn = @(
  @{ id = 'bed_blue'; name = 'Blue Bed'; desc = 'Soft and cosy.'; areas = @('floor'); w = 0.30; i = $null },
  @{ id = 'rug_star'; name = 'Star Rug'; desc = 'A rug with a golden star.'; areas = @('floor'); w = 0.26; i = $null },
  @{ id = 'lamp_floor'; name = 'Tall Lamp'; desc = 'Gives a warm glow.'; areas = @('floor'); w = 0.08; i = @{ preset = 'pulse'; message = 'The lamp glows warmly.' } },
  @{ id = 'plant_pot'; name = 'Leafy Plant'; desc = 'It likes sunshine.'; areas = @('floor'); w = 0.10; i = @{ preset = 'wiggle'; message = 'The plant waves hello.' } },
  @{ id = 'poster_rocket'; name = 'Rocket Poster'; desc = 'To the stars!'; areas = @('wall'); w = 0.14; i = @{ preset = 'bounce'; message = 'Blast off!' } },
  @{ id = 'clock_wall'; name = 'Round Clock'; desc = 'Tick tock.'; areas = @('wall'); w = 0.09; i = @{ preset = 'wiggle'; message = 'Tick tock, tick tock.' } }
)
$assets = @(A 'asset_bg_bedroom' 'bg_bedroom')
foreach ($f in $furn) { $assets += A "asset_$($f.id)" $f.id }
$cat.assets = @($cat.assets) + $assets

$items = @([pscustomobject]@{ id = 'room_my_bedroom'; name = 'My Bedroom'; description = 'A room of your own to decorate.'; category = 'environment'; tags = @('room', 'bedroom'); rarity = 'special'; thumbnail = 'asset_bg_bedroom'; assets = @('asset_bg_bedroom') })
foreach ($f in $furn) {
  $place = [ordered]@{ areas = $f.areas; width = $f.w }
  if ($f.i) { $place['interaction'] = [pscustomobject]$f.i }
  $items += [pscustomobject]@{ id = $f.id; name = $f.name; description = $f.desc; category = 'furniture'; tags = @('furniture') + $f.areas; rarity = 'common'; thumbnail = "asset_$($f.id)"; assets = @("asset_$($f.id)"); attributes = [pscustomobject]@{ place = [pscustomobject]$place } }
}
$cat.items = @($cat.items) + $items
# Stickers can decorate the wall too.
foreach ($it in $cat.items) {
  if ($it.id -in 'sticker_star', 'sticker_planet', 'sticker_moon', 'sticker_comet', 'sticker_alien', 'sticker_rocket') {
    $place = [pscustomobject]@{ areas = @('wall'); width = 0.09 }
    $it | Add-Member -NotePropertyName attributes -NotePropertyValue ([pscustomobject]@{ place = $place }) -Force
  }
}
$room = [pscustomobject]@{
  id = 'room_bedroom'; name = 'My Bedroom'; description = 'Decorate with what you have found.'; theme = 'bedroom'
  background = 'asset_bg_bedroom'; aspect_ratio = (4 / 3); unlock_item = 'room_my_bedroom'
  areas = @(
    [pscustomobject]@{ id = 'wall'; kind = 'wall'; x = 0.0; y = 0.05; w = 1.0; h = 0.5 },
    [pscustomobject]@{ id = 'floor'; kind = 'floor'; x = 0.0; y = 0.6; w = 1.0; h = 0.4 }
  )
}
$cat | Add-Member -NotePropertyName rooms -NotePropertyValue @($room) -Force
$cat.version = '1.2.0'
[IO.File]::WriteAllText((Join-Path $root 'catalog.json'), ($cat | ConvertTo-Json -Depth 14), $enc)

$g = Get-Content (Join-Path $root 'gamification.json') -Raw | ConvertFrom-Json
function Grant($item) { [pscustomobject]@{ type = 'item'; item = $item } }
foreach ($r in $g.reward_rules) {
  if ($r.id -eq 'welcome_friend') { $r.grants = @($r.grants) + (Grant 'room_my_bedroom') + (Grant 'bed_blue') }
  if ($r.id -eq 'accurate') { $r.grants = @($r.grants) + (Grant 'lamp_floor') }
  if ($r.id -eq 'lesson_done') { $r.grants = @($r.grants) + (Grant 'plant_pot') }
}
foreach ($a in $g.achievements) {
  $extra = switch ($a.id) { 'first_steps' { 'poster_rocket' } 'regular' { 'clock_wall' } 'explorer' { 'rug_star' } default { $null } }
  if ($extra) { $a.rewards = @($a.rewards) + (Grant $extra) }
}
[IO.File]::WriteAllText((Join-Path $root 'gamification.json'), ($g | ConvertTo-Json -Depth 14), $enc)
$m = Get-Content (Join-Path $root 'manifest.json') -Raw | ConvertFrom-Json
$m.version = '1.2.0'
[IO.File]::WriteAllText((Join-Path $root 'manifest.json'), ($m | ConvertTo-Json -Depth 5), $enc)
$pub = Join-Path $root 'pubspec.yaml'
$p = Get-Content $pub -Raw
if (-not $p.Contains('assets/room/')) { $p = $p.Replace('    - assets/friends/', "    - assets/friends/`n    - assets/room/").Replace('version: 1.1.0', 'version: 1.2.0'); [IO.File]::WriteAllText($pub, $p) }
Write-Host 'demo pack extended'
