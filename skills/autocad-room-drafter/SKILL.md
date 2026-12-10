---
name: autocad-room-drafter
description: Draw room floor plans directly in AutoCAD (Windows) from a plain-language description or measurements, with walls, doors and their swings, windows, dimensions and a room label with its area, all on clean layers. Use when the user asks to draw, sketch or draft a room, apartment space or floor plan in AutoCAD, or gives room sizes and wants them drawn.
---

# AutoCAD Room Drafter

Turns "a 4×5 m bedroom, door near the corner, window on the back wall" into a real, layered AutoCAD drawing.

## Requirements
- Windows with AutoCAD (full version, not LT) installed. The script attaches to a running AutoCAD or starts it.
- PowerShell 5.1+ (built into Windows). Nothing else to install.

## Workflow
1. **Collect the room geometry.** You need the interior corner points (mm), the wall thickness, and each opening. If the user gives only overall sizes ("4 by 5 meters"), make a rectangle. Ask only for what you cannot sensibly assume. Defaults: wall 200 mm, door 900 mm (800 for bathrooms), window 1500 mm, centred on its wall, doors swing in, hinge near the closest corner.
2. **Write the spec** as JSON to a temp file (format below). Walls are numbered from 0: wall `i` runs from `points[i]` to `points[i+1]`, and the last wall closes back to `points[0]`. For a rectangle listed as `[0,0],[W,0],[W,H],[0,H]`: wall 0 = bottom, 1 = right, 2 = top, 3 = left.
3. **Run the script:**
   ```powershell
   powershell -ExecutionPolicy Bypass -File "<skill-dir>/scripts/draw-room.ps1" -Spec "<path>\room.json"
   ```
   Add `-NewDrawing` to start a fresh drawing instead of drawing into the open one. Use `origin` to place several rooms side by side without overlap.
4. **Report** what was drawn (the script prints walls, openings and area), and offer changes: move a door, add a window, change the swing.

## Spec format (all lengths in mm)
```json
{
  "name": "Master Bedroom",
  "origin": [0, 0],
  "wallThickness": 200,
  "points": [[0,0],[4000,0],[4000,5000],[0,5000]],
  "openings": [
    { "type": "door",   "wall": 0, "offset": 400,  "width": 900, "hinge": "start", "swing": "in" },
    { "type": "window", "wall": 2, "offset": 1250, "width": 1500 }
  ],
  "dimensions": true,
  "label": true
}
```
- `points`: **interior** corners in order (clockwise or counter-clockwise). Any orthogonal shape works (L-shaped rooms too).
- `offset`: distance along the wall's interior face from its start corner to the near edge of the opening. To centre an opening: `(wallLength - width) / 2`.
- `hinge`: `start` = hinge at the edge nearer the wall's start corner, `end` = the other edge. `swing`: `in` (into the room) or `out`.
- An opening must fit inside its wall, or the script stops with an error naming the wall.

## Whole apartments (several rooms)
Pass a project file instead of one room: `{ "wallThickness": 200, "rooms": [ {room}, {room}, ... ] }`. It is the same file the finishing-boq skill prices, so one file gives both the drawing and the BOQ.
- Each room gets an `origin`, and can use `"size": [width, length]` instead of `points`.
- Rooms that share a wall sit **exactly one wall thickness apart**: if a room's interior ends at x = 4400, the next one starts at x = 4600.
- A door in a shared wall goes in **both** rooms at the same position, with `"count": false` in one of them. That room's wall gets cut but no door leaf is drawn, and the BOQ prices the door only once.
- For `size` rooms, wall 2 (the top wall) runs right to left and wall 3 (the left wall) runs top to bottom, so measure their offsets from the right end and the top end.
- Dimensions are drawn inside each room, and only once for opposite walls of the same length. Labels use an Arial text style, so Arabic names display correctly. Prefer names written out in words ("غرفة النوم الثانية") over names mixed with digits.
- Known limit: where walls meet at a T, the wall lines overlap and are not trimmed. Clean up with OVERKILL and TRIM if the drawing will be issued.

## Output layers
| Layer  | Content            | Colour |
|--------|--------------------|--------|
| A-WALL | Walls and jambs    | white  |
| A-DOOR | Door leaves, swings| green  |
| A-GLAZ | Window glazing     | cyan   |
| A-DIMS | Clear dimensions   | red    |
| A-ANNO | Room name and area | yellow |

## Example
`examples/bedroom.json` draws a 4×5 m bedroom with an entrance door, an en-suite door and a window.
