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
