<#
.SYNOPSIS
  Draws room floor plans in AutoCAD from a JSON spec: walls, doors, windows, inside dimensions, room name and area.
  The spec is either ONE room, or a whole project { "rooms": [ ... ] } whose rooms share walls.
.USAGE
  powershell -ExecutionPolicy Bypass -File draw-room.ps1 -Spec room.json [-NewDrawing]
.ROOM (all lengths in mm)
  {
    "name": "Bedroom",
    "origin": [0, 0],                                  // optional, moves the room
    "points": [[0,0],[4000,0],[4000,5000],[0,5000]],   // INTERIOR corners in order ...
    "size": [4000, 5000],                              // ... or a rectangle (width along X, length along Y)
    "openings": [
      { "type": "door",   "wall": 0, "offset": 600, "width": 900, "hinge": "start", "swing": "in" },
      { "type": "door",   "wall": 1, "offset": 300, "width": 800, "count": false },   // shared door: cut the wall, leaf drawn by the other room
      { "type": "window", "wall": 2, "offset": 1000, "width": 1500 }
    ]
  }
  wall i runs from corner i to corner i+1 (the last wall closes the shape). For "size" the corners are
  (0,0) (W,0) (W,L) (0,L): wall 0 = bottom, 1 = right, 2 = top (runs right-to-left), 3 = left (runs top-to-bottom).
  Rooms that share a wall must be exactly one wall thickness apart; a door in a shared wall must be listed in
  both rooms at the same place (count:false in one of them).
#>
param(
    [Parameter(Mandatory = $true)][string]$Spec,
    [switch]$NewDrawing
)
$ErrorActionPreference = 'Stop'

function Connect-AutoCAD {
    foreach ($id in 'AutoCAD.Application', 'AutoCAD.Application.26', 'AutoCAD.Application.25', 'AutoCAD.Application.24') {
        try { return [Runtime.InteropServices.Marshal]::GetActiveObject($id) } catch {}
    }
    $app = New-Object -ComObject 'AutoCAD.Application'
    $app.Visible = $true
    for ($i = 0; $i -lt 120; $i++) { try { if ($app.GetAcadState().IsQuiescent) { break } } catch {}; Start-Sleep -Milliseconds 500 }
    return $app
}

$specObj = Get-Content -Raw -Encoding UTF8 $Spec | ConvertFrom-Json
$app = Connect-AutoCAD
if ($NewDrawing -or $app.Documents.Count -eq 0) { [void]$app.Documents.Add() }
$doc = $app.ActiveDocument
$ms = $doc.ModelSpace

# ---------- helpers ----------
function P([double]$x, [double]$y) { , ([double[]]@($x, $y, 0)) }
function Set-Layer($name, [int]$color) {
    $ly = $null
    try { $ly = $doc.Layers.Item($name) } catch { $ly = $doc.Layers.Add($name) }
    $ly.color = $color
    return $name
}
function Add-Line($a, $b, $layer) { $e = $ms.AddLine((P $a[0] $a[1]), (P $b[0] $b[1])); $e.Layer = $layer; $e }
function V-Add($a, $b) { , @(($a[0] + $b[0]), ($a[1] + $b[1])) }
function V-Mul($a, [double]$k) { , @(($a[0] * $k), ($a[1] * $k)) }

$LW = Set-Layer 'A-WALL' 7
$LD = Set-Layer 'A-DOOR' 3
$LG = Set-Layer 'A-GLAZ' 4
$LM = Set-Layer 'A-DIMS' 1
$LT = Set-Layer 'A-ANNO' 2
# TrueType text style so Arabic and other scripts display
$styleName = 'ROOM-LABEL'
try { $st = $doc.TextStyles.Item($styleName) } catch { $st = $doc.TextStyles.Add($styleName) }
$st.SetFont('Arial', $false, $false, 0, 0)

function Draw-Room($room, [double]$thk, $drawDims) {
    $ox = 0.0; $oy = 0.0
    if ($room.origin) { $ox = [double]$room.origin[0]; $oy = [double]$room.origin[1] }
    $pts = @()
    if ($room.points) { foreach ($p in $room.points) { $pts += , @(([double]$p[0] + $ox), ([double]$p[1] + $oy)) } }
    elseif ($room.size) {
        $sw = [double]$room.size[0]; $sl = [double]$room.size[1]
        $pts = @(@($ox, $oy), @(($ox + $sw), $oy), @(($ox + $sw), ($oy + $sl)), @($ox, ($oy + $sl)))
    }
    else { throw "Room '$($room.name)' needs points or size" }
    $n = $pts.Count
    if ($n -lt 3) { throw 'points needs at least 3 corners' }

    $area2 = 0.0
    for ($i = 0; $i -lt $n; $i++) { $a = $pts[$i]; $b = $pts[($i + 1) % $n]; $area2 += $a[0] * $b[1] - $b[0] * $a[1] }
    $sgn = if ($area2 -ge 0) { 1 } else { -1 }   # outward normal = sgn * (dy, -dx)

    $dirs = @(); $norms = @(); $lens = @()
    for ($i = 0; $i -lt $n; $i++) {
        $a = $pts[$i]; $b = $pts[($i + 1) % $n]
        $dx = $b[0] - $a[0]; $dy = $b[1] - $a[1]; $len = [Math]::Sqrt($dx * $dx + $dy * $dy)
        $dirs += , @(($dx / $len), ($dy / $len)); $norms += , @(($sgn * $dy / $len), (-$sgn * $dx / $len)); $lens += $len
    }
    $outer = @()
    for ($i = 0; $i -lt $n; $i++) {
        $n1 = $norms[($i - 1 + $n) % $n]; $n2 = $norms[$i]
        $k = $thk / (1 + $n1[0] * $n2[0] + $n1[1] * $n2[1])
        $outer += , (V-Add $pts[$i] (V-Mul (V-Add $n1 $n2) $k))
    }

    $byWall = @{}
    foreach ($o in @($room.openings)) { if ($null -eq $o) { continue }; $wi = [int]$o.wall; if (-not $byWall[$wi]) { $byWall[$wi] = @() }; $byWall[$wi] += $o }

    for ($i = 0; $i -lt $n; $i++) {
        $P0 = $pts[$i]; $d = $dirs[$i]; $nv = $norms[$i]; $len = $lens[$i]
        $Oa = $outer[$i]; $Ob = $outer[($i + 1) % $n]
        $ops = @($byWall[$i] | Where-Object { $_ } | Sort-Object { [double]$_.offset })
        $innerCur = 0.0; $outerStart = $Oa
        foreach ($o in $ops) {
            $u1 = [double]$o.offset; $u2 = $u1 + [double]$o.width
            if ($u2 -gt $len + 0.1) { throw "Room '$($room.name)': opening on wall $i exceeds the wall length ($len mm)" }
            $i1 = V-Add $P0 (V-Mul $d $u1); $i2 = V-Add $P0 (V-Mul $d $u2)
            $o1 = V-Add $i1 (V-Mul $nv $thk); $o2 = V-Add $i2 (V-Mul $nv $thk)
            [void](Add-Line (V-Add $P0 (V-Mul $d $innerCur)) $i1 $LW)
            [void](Add-Line $outerStart $o1 $LW)
            [void](Add-Line $i1 $o1 $LW); [void](Add-Line $i2 $o2 $LW)   # jambs
            $innerCur = $u2; $outerStart = $o2

            if ($o.type -eq 'window') {
                foreach ($fr in 0.0, 0.5, 1.0) {
                    $off = $thk * (0.25 + 0.5 * $fr)
                    [void](Add-Line (V-Add $i1 (V-Mul $nv $off)) (V-Add $i2 (V-Mul $nv $off)) $LG)
                }
            }
            elseif ($o.count -ne $false) {
                $dw = [double]$o.width
                $swingOut = ($o.swing -eq 'out')
                $ia = if ($swingOut) { $o1 } else { $i1 }; $ib = if ($swingOut) { $o2 } else { $i2 }
                $toward = if ($swingOut) { $nv } else { V-Mul $nv -1 }
                if ($o.hinge -eq 'end') { $hg = $ib; $cl = $ia } else { $hg = $ia; $cl = $ib }
                $tip = V-Add $hg (V-Mul $toward $dw)
                [void](Add-Line $hg $tip $LD)
                $a1 = [Math]::Atan2($cl[1] - $hg[1], $cl[0] - $hg[0]); $a2 = [Math]::Atan2($tip[1] - $hg[1], $tip[0] - $hg[0])
                $cr = ($cl[0] - $hg[0]) * ($tip[1] - $hg[1]) - ($cl[1] - $hg[1]) * ($tip[0] - $hg[0])
                if ($cr -gt 0) { $arc = $ms.AddArc((P $hg[0] $hg[1]), $dw, $a1, $a2) } else { $arc = $ms.AddArc((P $hg[0] $hg[1]), $dw, $a2, $a1) }
                $arc.Layer = $LD
            }
        }
        [void](Add-Line (V-Add $P0 (V-Mul $d $innerCur)) (V-Add $P0 (V-Mul $d $len)) $LW)
        [void](Add-Line $outerStart $Ob $LW)

        # skip a dimension already given by an earlier parallel wall of the same length (opposite sides of a rectangle)
        $dup = $false
        for ($j = 0; $j -lt $i; $j++) {
            if ([Math]::Abs($lens[$j] - $len) -lt 1 -and [Math]::Abs($dirs[$j][0] * $d[1] - $dirs[$j][1] * $d[0]) -lt 1e-6) { $dup = $true }
        }
        if ($drawDims -and -not $dup) {
            # clear inside dimension, placed inside the room so neighbouring rooms stay clean
            $pA = $pts[$i]; $pB = $pts[($i + 1) % $n]
            $mid = V-Mul (V-Add $pA $pB) 0.5
            $txt = V-Add $mid (V-Mul $nv (- [Math]::Min(450, 0.2 * $len)))
            $dim = $ms.AddDimAligned((P $pA[0] $pA[1]), (P $pB[0] $pB[1]), (P $txt[0] $txt[1]))
            $dim.Layer = $LM; $dim.ScaleFactor = 40
        }
    }

    $areaM2 = [Math]::Round([Math]::Abs($area2) / 2 / 1e6, 2)
    if ($room.label -ne $false) {
        # label at the centre of the largest rectangle part: use the centroid of the polygon
        $cx = 0.0; $cy = 0.0
        for ($i = 0; $i -lt $n; $i++) {
            $a = $pts[$i]; $b = $pts[($i + 1) % $n]; $cfac = $a[0] * $b[1] - $b[0] * $a[1]
            $cx += ($a[0] + $b[0]) * $cfac; $cy += ($a[1] + $b[1]) * $cfac
        }
        $cx /= (3 * $area2); $cy /= (3 * $area2)
        $name = if ($room.name) { $room.name } else { 'ROOM' }
        $mt = $ms.AddMText((P $cx $cy), 3000, "$name\P$areaM2 m2")
        $minSide = ($lens | Measure-Object -Minimum).Minimum
        $mt.StyleName = $styleName; $mt.Height = [Math]::Min(200, [Math]::Max(140, 0.1 * $minSide)); $mt.Layer = $LT
        $mt.AttachmentPoint = 5; $mt.InsertionPoint = (P $cx $cy)   # middle centre
    }
    [pscustomobject]@{ Room = $room.name; Walls = $n; Openings = @($room.openings | Where-Object { $_ }).Count; AreaM2 = $areaM2 }
}

if ($specObj.rooms) {
    $thk = [double]$(if ($specObj.wallThickness) { $specObj.wallThickness } else { 200 })
    $dimsOn = ($specObj.dimensions -ne $false)
    foreach ($r in $specObj.rooms) { Draw-Room $r $thk ($dimsOn -and $r.dimensions -ne $false) }
}
else {
    $thk = [double]$(if ($specObj.wallThickness) { $specObj.wallThickness } else { 200 })
    Draw-Room $specObj $thk ($specObj.dimensions -ne $false)
}
$app.ZoomExtents()
