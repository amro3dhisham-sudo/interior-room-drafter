# Interior Room Drafter: Claude draws your rooms in AutoCAD

Describe a room in plain words and Claude draws it in AutoCAD, ready to edit: walls, doors with swings, windows, dimensions, the room name and its area, each on its own layer.

> "Draw a 4 × 5 m bedroom, door near the bottom-left corner, a 1.5 m window centred on the back wall."

![Bedroom drawn by Claude](docs/bedroom-preview.jpg)

## What you need
- **Windows** with **AutoCAD** (full version, 2021 or later; AutoCAD LT has no automation interface)
- **Claude Code**, in the Claude desktop app's Code tab or in a terminal. Chat on claude.ai runs in the cloud and cannot reach the AutoCAD on your PC.
- Nothing else to install. It uses PowerShell, which comes with Windows.

## Install
**Option A: as a plugin.** In Claude Code:
```
/plugin marketplace add amro3dhisham-sudo/interior-room-drafter
/plugin install interior-room-drafter@interior-ai-tools
```
**Option B: copy the folder.** Copy `skills/autocad-room-drafter` into `%USERPROFILE%\.claude\skills\`.

Then open AutoCAD and ask Claude to draw a room.

## What it does
- Rectangular, L-shaped or any orthogonal room. Walls are mitered at the corners.
- Doors with hinge side and swing (in or out), and windows with glazing lines.
- Inside clear dimensions, and the room name and area. Arabic and other scripts display correctly.
- Clean layers: `A-WALL`, `A-DOOR`, `A-GLAZ`, `A-DIMS`, `A-ANNO`.
- Whole apartments: list several rooms with shared walls in one file.

## Want the full toolkit?
**Interior Designer AI Toolkit** adds a **priced Bill of Quantities in Excel** (Arabic or English) made from the *same* room file: flooring, tiles, paint, ceilings, doors, windows, AC, kitchens, wardrobes, with waste, profit and VAT. Draw it and price it in one go. 👉 **[Get it on Gumroad](https://amrohdisham.gumroad.com/l/interior-ai-toolkit)**

---

## بالعربي
**ارسم غرفك على AutoCAD بالكلام.** بتوصف الغرفة لـ Claude، وهو بيرسمها على الأوتوكاد مع الحيطان والأبواب والشبابيك والأبعاد واسم الغرفة ومساحتها، وكل عنصر على layer لحاله.

**المتطلبات:** ويندوز، و AutoCAD كامل (مش LT)، و Claude Code. النسخة المجانية بترسم. والنسخة الكاملة **Interior Designer AI Toolkit** بتطلّعلك كمان **جدول كميات وتسعير Excel بالعربي** من نفس الملف. 👉 [اشتريها من هون](https://amrohdisham.gumroad.com/l/interior-ai-toolkit)

License: MIT © Perfect 360
