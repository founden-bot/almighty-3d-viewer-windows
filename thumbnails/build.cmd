@echo off
rem build.cmd <x64|arm64|x86>: out\thumbnails\<kind>\Almighty3D.Thumbnails.dll, with nothing to install beside it
setlocal
for /f "usebackq delims=" %%i in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath`) do set VS=%%i
set KIND=%1
set HOST=x64
if not "%KIND%"=="x64" set HOST=x64_%KIND%
call "%VS%\VC\Auxiliary\Build\vcvarsall.bat" %HOST% >nul || exit /b 1
if not exist out\thumbnails\%KIND% mkdir out\thumbnails\%KIND%
cd thumbnails
rem The two decoders that are not ours: as they are, without the checks ours are held to.
set OTHER=..\out\thumbnails\%KIND%\other
if not exist %OTHER% mkdir %OTHER%
if exist sources.rsp del sources.rsp
for /r other %%f in (*.cc *.cpp) do echo "%%f">> sources.rsp
cl /nologo /std:c++20 /O2 /EHsc /MT /w /utf-8 /guard:cf /D_CRT_SECURE_NO_WARNINGS /Iother /MP /c @sources.rsp /Fo%OTHER%\ >nul || exit /b 1
cl /nologo /std:c++20 /O2 /EHsc /MT /W3 /WX /utf-8 /guard:cf /DUNICODE /D_UNICODE /D_CRT_SECURE_NO_WARNINGS /Iother /LD /MP *.cpp %OTHER%\*.obj /Fo..\out\thumbnails\%KIND%\ /Fe..\out\thumbnails\%KIND%\Almighty3D.Thumbnails.dll /link /DEF:thumbnails.def /guard:cf /DYNAMICBASE /NXCOMPAT ole32.lib gdi32.lib uuid.lib windowscodecs.lib propsys.lib || exit /b 1
