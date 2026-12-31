# Generates the original "friends" demo art (characters and wearables) as SVG.
# All shapes are authored here. Run from the repository root:
#   powershell -File tool/gen_friends_assets.ps1
$ErrorActionPreference = 'Stop'
$out = Join-Path $PSScriptRoot '..\content\demo_pack\assets\friends'
New-Item -ItemType Directory -Force $out | Out-Null
$enc = New-Object System.Text.UTF8Encoding($false)

function Save($name, $viewBox, $body) {
  $svg = "<svg xmlns=`"http://www.w3.org/2000/svg`" viewBox=`"$viewBox`" width=`"256`" height=`"256`">$body</svg>"
  [IO.File]::WriteAllText((Join-Path $out "$name.svg"), $svg, $enc)
}

$full = '0 0 256 256'

# --- Characters (transparent background, 256x256 canvas) ---
Save 'char_bolt' $full @'
<rect x="100" y="204" width="20" height="32" rx="5" fill="#3E5C86"/><rect x="136" y="204" width="20" height="32" rx="5" fill="#3E5C86"/>
<rect x="66" y="138" width="20" height="62" rx="10" fill="#7FA7D9" stroke="#3E5C86" stroke-width="4"/><rect x="170" y="138" width="20" height="62" rx="10" fill="#7FA7D9" stroke="#3E5C86" stroke-width="4"/>
<rect x="92" y="128" width="72" height="84" rx="14" fill="#7FA7D9" stroke="#3E5C86" stroke-width="4"/>
<rect x="104" y="148" width="48" height="30" rx="6" fill="#DCE9F8" stroke="#3E5C86" stroke-width="3"/>
<circle cx="116" cy="163" r="4" fill="#FF6B6B"/><circle cx="128" cy="163" r="4" fill="#FFC53D"/><circle cx="140" cy="163" r="4" fill="#5CC98A"/>
<rect x="70" y="68" width="10" height="26" rx="4" fill="#3E5C86"/><rect x="176" y="68" width="10" height="26" rx="4" fill="#3E5C86"/>
<rect x="80" y="38" width="96" height="86" rx="20" fill="#7FA7D9" stroke="#3E5C86" stroke-width="4"/>
<circle cx="108" cy="78" r="12" fill="#fff" stroke="#3E5C86" stroke-width="3"/><circle cx="148" cy="78" r="12" fill="#fff" stroke="#3E5C86" stroke-width="3"/>
<circle cx="110" cy="80" r="5" fill="#1F2A44"/><circle cx="146" cy="80" r="5" fill="#1F2A44"/>
<path d="M108 104q20 12 40 0" stroke="#1F2A44" stroke-width="4" fill="none" stroke-linecap="round"/>
'@

Save 'char_pip' $full @'
<path d="M168 200q62-8 52-62-22 22-54 22z" fill="#F2994A" stroke="#B5651D" stroke-width="4" stroke-linejoin="round"/><circle cx="214" cy="146" r="9" fill="#FFF3E3"/>
<ellipse cx="108" cy="226" rx="16" ry="12" fill="#F2994A" stroke="#B5651D" stroke-width="4"/><ellipse cx="148" cy="226" rx="16" ry="12" fill="#F2994A" stroke="#B5651D" stroke-width="4"/>
<ellipse cx="128" cy="176" rx="44" ry="52" fill="#F2994A" stroke="#B5651D" stroke-width="4"/><ellipse cx="128" cy="186" rx="26" ry="36" fill="#FFF3E3"/>
<path d="M84 66L90 20l30 30zM172 66L166 20l-30 30z" fill="#F2994A" stroke="#B5651D" stroke-width="4" stroke-linejoin="round"/>
<path d="M95 52L97 34l14 14zM161 52L159 34l-14 14z" fill="#F7B7B0"/>
<ellipse cx="128" cy="90" rx="52" ry="46" fill="#F2994A" stroke="#B5651D" stroke-width="4"/>
<ellipse cx="128" cy="106" rx="30" ry="21" fill="#FFF3E3"/>
<circle cx="108" cy="84" r="6" fill="#4A2508"/><circle cx="148" cy="84" r="6" fill="#4A2508"/><circle cx="110" cy="82" r="2" fill="#fff"/><circle cx="150" cy="82" r="2" fill="#fff"/>
<ellipse cx="128" cy="98" rx="7" ry="5" fill="#4A2508"/><path d="M128 103v6M120 112q8 6 16 0" stroke="#4A2508" stroke-width="3" fill="none" stroke-linecap="round"/>
'@

# --- Wearables: overlay on the shared 256x256 canvas, thumbnail with a tight viewBox ---
function Wearable($id, $thumbBox, $body) {
  Save "ov_$id" $full $body
  Save "th_$id" $thumbBox $body
}

Wearable 'hat_party' '84 -8 88 88' @'
<path d="M128 4L96 52h64z" fill="#7C5CFC" stroke="#4C32C4" stroke-width="4" stroke-linejoin="round"/>
<path d="M112 28l32 0M104 40l48 0" stroke="#FFD84D" stroke-width="5" stroke-linecap="round"/>
<ellipse cx="128" cy="52" rx="36" ry="6" fill="#FFD84D" stroke="#E5A100" stroke-width="3"/><circle cx="128" cy="6" r="8" fill="#FF7A59"/>
'@

Wearable 'glasses_round' '68 26 120 120' @'
<circle cx="106" cy="86" r="18" fill="#BFE3FF" fill-opacity=".45" stroke="#2B2F5B" stroke-width="5"/><circle cx="150" cy="86" r="18" fill="#BFE3FF" fill-opacity=".45" stroke="#2B2F5B" stroke-width="5"/>
<path d="M124 86h8M88 82l-14-4M168 82l14-4" stroke="#2B2F5B" stroke-width="5" stroke-linecap="round"/>
'@

Wearable 'scarf_red' '72 92 112 112' @'
<path d="M146 134l16 48-20 6-12-46z" fill="#C93A40" stroke="#8E2227" stroke-width="3" stroke-linejoin="round"/>
<rect x="88" y="120" width="80" height="22" rx="11" fill="#E5484D" stroke="#8E2227" stroke-width="3"/>
<path d="M104 122v18M122 122v18M140 122v18" stroke="#FFD2D4" stroke-width="3" stroke-linecap="round"/>
'@

Wearable 'antenna_spark' '100 -4 56 56' @'
<path d="M128 42V16" stroke="#3E5C86" stroke-width="5" stroke-linecap="round"/>
<circle cx="128" cy="10" r="9" fill="#FFC53D" stroke="#E5A100" stroke-width="3"/>
<path d="M112 6l-8-4M144 6l8-4M128-6v-6" stroke="#FFC53D" stroke-width="3" stroke-linecap="round"/>
'@

# z = -1: drawn behind the character
Wearable 'jetpack_small' '56 128 144 144' @'
<rect x="68" y="142" width="26" height="62" rx="11" fill="#B0B7C9" stroke="#5B6B8C" stroke-width="4"/><rect x="162" y="142" width="26" height="62" rx="11" fill="#B0B7C9" stroke="#5B6B8C" stroke-width="4"/>
<path d="M72 208q9 28 18 0zM166 208q9 28 18 0z" fill="#FFA94D" stroke="#E5701A" stroke-width="3" stroke-linejoin="round"/>
<rect x="68" y="156" width="26" height="8" fill="#FF6B6B"/><rect x="162" y="156" width="26" height="8" fill="#FF6B6B"/>
'@

Wearable 'boots_blue' '78 178 100 100' @'
<ellipse cx="106" cy="238" rx="21" ry="13" fill="#3D6FD8" stroke="#244A9E" stroke-width="4"/><ellipse cx="150" cy="238" rx="21" ry="13" fill="#3D6FD8" stroke="#244A9E" stroke-width="4"/>
<rect x="92" y="220" width="28" height="12" rx="5" fill="#8FB1F5" stroke="#244A9E" stroke-width="3"/><rect x="136" y="220" width="28" height="12" rx="5" fill="#8FB1F5" stroke="#244A9E" stroke-width="3"/>
'@

Get-ChildItem $out | Select-Object Name, Length
