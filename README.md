<img src="SheetSlicer/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="96" alt="Sheet Slicer app icon">

# Sheet Slicer

A small iPhone and iPad tool for cutting individual assets out of a hand-drawn sheet.

When I design game elements I draw many of them onto one sheet, loosely following a template. The sheet isn't laid out precisely enough to slice automatically, so each element used to need a trip through an image editor. Sheet Slicer replaces that step: overlay the template on the sheet, drag the sheet into place, and export the area under the template as a PNG.

<p>
  <img src="https://raw.githubusercontent.com/JoshuaJumbles/SheetSlicer/pr-media/readme/library.png" width="220" alt="Template library">
  <img src="https://raw.githubusercontent.com/JoshuaJumbles/SheetSlicer/pr-media/readme/slicer.png" width="220" alt="Sheet positioned under a template">
  <img src="https://raw.githubusercontent.com/JoshuaJumbles/SheetSlicer/pr-media/readme/slicer-mirrored.png" width="220" alt="The same slice mirrored">
  <img src="https://raw.githubusercontent.com/JoshuaJumbles/SheetSlicer/pr-media/readme/export.png" width="220" alt="Export prompt">
</p>

## How it works

1. **Add a template.** Import an image from Files, Photos or the clipboard. Templates are kept in a library between sessions.
2. **Load a sheet.** The template stays centred and semi-transparent while the sheet moves underneath it.
3. **Line it up.** Drag to pan, pinch to zoom, and use the nudge buttons to move one pixel at a time. The sheet snaps to whole pixels, and a readout shows the crop size and position.
4. **Mirror if needed.** A toggle flips the slice horizontally, in the preview and in the export, so entities drawn facing either way can be exported facing the same way.
5. **Export.** Name the slice (the default counts up from the template name), then save it to any folder through the system file picker or send it through the share sheet.

The export is the part of the sheet under the template, at the sheet's own resolution. One template pixel equals one sheet pixel.

## Building

Open `SheetSlicer.xcodeproj` in Xcode 16 or later and run the `SheetSlicer` scheme. The app targets iOS 17 and has no dependencies. To run on a device, set your own team under Signing & Capabilities.

The app icon is drawn by a script, so it can be regenerated after a tweak:

```bash
swift scripts/make-app-icon.swift SheetSlicer/Assets.xcassets/AppIcon.appiconset/AppIcon.png
```

## Code

| File | Role |
| --- | --- |
| `SheetSlicer/SlicerView.swift` | The slicing screen: overlay, pan and zoom, mirror, export |
| `SheetSlicer/LibraryView.swift` | Template library grid |
| `SheetSlicer/TemplateStore.swift` | Template storage and persistence |
| `SheetSlicer/ImageLoading.swift` | Image decoding, mirroring, and the import menu |
