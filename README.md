# Almighty 3D Viewer for Windows

Opens 3D files with a double click on Windows 10 and 11, now that Microsoft's own 3D Viewer has left the Store: GLB, glTF, FBX,
OBJ, STL, 3MF, PLY, DAE, USDZ, STEP, IGES, Blender, 3ds Max, Maya, Cinema 4D, FreeCAD, Rhino, game models and more. It also
converts them to GLB, FBX, OBJ, STL, 3MF, USDZ and other formats.

The window is .NET Framework 4.8 with WebView2, both part of Windows. The viewer inside it is
[almighty.you/open](https://almighty.you/open), kept on the PC after the first start. Files are read from the disk as they are
opened and are not uploaded.

- `src/ViewerWindow.cs`: the window, the hand-over of files to the viewer, and saving
- `src/Companions.cs`: which files beside a model belong to it (a glTF's `.bin`, an OBJ's `.mtl`, the pictures it names)
- `thumbnails/`: the pictures of 3D files in File Explorer, drawn from the file's bytes in plain C++ (GLB, VRM, FBX, OBJ, STL,
  3MF, PLY, OFF, and the pictures that .blend, FreeCAD and G-code files carry), with
  Google's Draco and Arseny Kapoulkine's meshoptimizer for packed GLB files (`thumbnails/other/`, each under its own licence)
- `store/`: the Microsoft Store package
- `installer/`: the installer for Windows without the Store, which winget fetches from the releases here (Windows 10 and 11, x64
  and Arm64, for one person, without administrator rights)
- `mac/`: the Mac app ([almighty.you/3d-viewer-mac](https://almighty.you/3d-viewer-mac)), with the same pictures in Finder and on the space bar
- `ios/`: the iPhone and iPad app, with the same pictures in Files, and a model in the room through Apple's AR view
- `.github/workflows/build.yml`: builds, installs the package on real Windows, and opens real files with it

© O-mega Enterprise, Inc.


## Q1 2027 Guides, Asset Packs & Studio Pro Plans

- **Image to VRM & VRChat Avatar Makers Compared (PC + Quest):** https://almighty.you/guides/image-to-vrm-and-vrchat-avatar-comparison?utm_source=github&utm_medium=repo&utm_campaign=almighty_oss
- **Custom Garry's Mod Playermodel Guide (Image, VRM, or MDL):** https://almighty.you/guides/make-custom-gmod-playermodel-from-image-or-mdl?utm_source=github&utm_medium=repo&utm_campaign=almighty_oss
- **Commercial 3D Asset Packs & CC0 Samples:** https://almighty.you/3d-asset-packs?utm_source=github&utm_medium=repo&utm_campaign=almighty_oss
- **Pricing & Studio Pro Plans ($15 10-model pack / $29-$249/mo rollover):** https://almighty.you/pricing?utm_source=github&utm_medium=repo&utm_campaign=almighty_oss

## Character Turnaround Sheets, 3D Chibis & Craft Pattern Makers (Preview First, $5)

- [Character Turnaround Sheet (Front, Side, Back) + Rigged 3D](https://almighty.you/character-turnaround-sheet) ([日本語](https://almighty.you/ja/character-turnaround-sheet) | [한국어](https://almighty.you/ko/character-turnaround-sheet) | [繁體中文](https://almighty.you/zh-tw/character-turnaround-sheet))
- [3D Chibi Maker](https://almighty.you/chibi-maker) (rigged GLB, FBX & VRM with eye blinks and lip-sync)
- [Plush Sewing Pattern Maker](https://almighty.you/plush-pattern-maker) (open-source ARAP unfolder: [founden-bot/mesh-to-plush-pattern](https://github.com/founden-bot/mesh-to-plush-pattern))
- [Free 3D Model to Papercraft Unfolder](https://almighty.you/3d-model-to-papercraft) (0% distortion PDF + Cricut SVG) & [Photo to Papercraft Maker ($5)](https://almighty.you/papercraft-maker)
- [12-Expression Chat Sticker Pack Maker ($5)](https://almighty.you/sticker-pack-maker) (LINE 370x320, WhatsApp/Telegram 512px, Discord & A4 print)
