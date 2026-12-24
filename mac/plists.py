"""plists.py <version> <folder> [ios|store <build> <about the SDK, as JSON>]: the three Info.plist files of the Mac app, of the iPhone and
iPad app, or of the Mac App Store's Mac app, from one list of the file types."""
import json, plistlib, sys, pathlib
version, out, kind = sys.argv[1], pathlib.Path(sys.argv[2]), sys.argv[3] if len(sys.argv) > 3 else None; ios, store = kind == 'ios', kind == 'store'; ID = 'you.almighty.viewer'
# extension(s): what Finder calls it, and the identifier others already use for it, where there is one.
KINDS = [
  # name of the group, taken over on request, rank, {extensions: (name, identifier or None)}
  ('3D model', True, 'Default', {'glb': ('GLB model', 'org.khronos.glb'), 'gltf': ('glTF model', 'org.khronos.gltf'), 'fbx': ('FBX model', 'com.autodesk.mac.fbx'), '3mf': ('3MF model', None), 'vrm': ('VRM avatar', None), '3ds': ('3DS model', None), 'zae': ('Collada archive', None), 'amf': ('AMF model', None), 'off': ('OFF model', None), 'wrl wrz': ('VRML model', None), 'x3d x3dv': ('X3D model', None), 'vox': ('MagicaVoxel model', None), 'splat': ('Gaussian splat', None), 'spz': ('Gaussian splat (SPZ)', None)}),
  ('3D model', True, 'Alternate', {'obj': ('OBJ model', 'public.geometry-definition-format'), 'stl': ('STL model', 'public.standard-tesselated-geometry-format'), 'ply': ('PLY model', 'public.polygon-file-format'), 'dae': ('Collada model', 'org.khronos.collada.digital-asset-exchange')}),
  ('CAD model', True, 'Default', {'step stp': ('STEP model', None), 'iges igs': ('IGES model', None), 'brep brp': ('BREP model', None), '3dm': ('Rhino model', None), 'ifc': ('IFC building', None)}),
  ('Game model', True, 'Default', {'nif': ('NIF model', None), 'dff': ('RenderWare model', None), 'ydr ydd yft': ('RAGE model', None), 'psk pskx': ('Unreal model', None), 'pmx pmd': ('MMD model', None), 'b3d': ('Blitz3D model', None), 'ms3d': ('MilkShape model', None), 'md2 md3 md5mesh': ('Quake model', None), 'xps': ('XPS model', None), 'smd': ('Source model text', None)}),
  ('3D animation', True, 'Default', {'bvh': ('BVH motion', None), 'vrma': ('VRM animation', None), 'vmd': ('MMD motion', None), 'psa': ('Unreal animation', None)}),
  ('Minecraft build', True, 'Default', {'schem schematic': ('Minecraft schematic', None), 'litematic': ('Litematica schematic', None), 'mcstructure': ('Minecraft structure', None)}),
  ('3D scene', False, 'Alternate', {'blend': ('Blender scene', 'org.blenderfoundation.blender.file'), 'ma': ('Maya scene', None), 'mb': ('Maya binary scene', None), 'max': ('3ds Max scene', None), 'c4d': ('Cinema 4D scene', None), 'lwo lws': ('LightWave scene', None), 'fcstd': ('FreeCAD document', None), 'usd': ('USD scene', 'com.pixar.universal-scene-description'), 'usda': ('USD scene', 'com.pixar.universal-scene-description-utf8'), 'usdc': ('USD scene', 'com.pixar.universal-scene-description-binary'), 'usdz': ('USDZ model', 'com.pixar.universal-scene-description-mobile'), 'abc': ('Alembic scene', 'public.alembic'), 'mdl': ('Source model', None), 'bsp': ('Game map', None)}),
  ('Sliced 3D print', False, 'Alternate', {'gcode gco': ('G-code', None), 'bgcode': ('Binary G-code', None)}),
]
APPLE = ('public.', 'com.pixar.')          # these identifiers are the system's own
ident = lambda exts, known: known or f'you.almighty.{exts.split()[0]}'
documents, imported = [], []
for group, takes, rank, kinds in KINDS:
    documents.append({'CFBundleTypeName': group, 'CFBundleTypeRole': 'Viewer', 'LSHandlerRank': rank, 'LSItemContentTypes': [ident(e, k) for e, (_, k) in kinds.items()], 'AlmightyTakes': takes})
    for exts, (name, known) in kinds.items():
        if not (known or '').startswith(APPLE):
            imported.append({'UTTypeIdentifier': ident(exts, known), 'UTTypeDescription': name, 'UTTypeConformsTo': ['public.data', 'public.3d-content'], 'UTTypeTagSpecification': {'public.filename-extension': exts.split()}})
common = {'CFBundleShortVersionString': version, 'CFBundleVersion': version, 'LSMinimumSystemVersion': '13.3', 'CFBundleInfoDictionaryVersion': '6.0', 'CFBundleSupportedPlatforms': ['MacOSX'], 'NSHumanReadableCopyright': '© O-mega Enterprise, Inc.', 'CFBundleDevelopmentRegion': 'en'}
if store: common.update({'CFBundleVersion': sys.argv[4], **json.loads(sys.argv[5])})
app = {**common, 'CFBundleIdentifier': ID, 'CFBundleName': 'Almighty 3D Viewer', 'CFBundleDisplayName': 'Almighty 3D Viewer', 'CFBundleExecutable': 'Almighty 3D Viewer', 'CFBundlePackageType': 'APPL', 'CFBundleIconFile': 'AppIcon', 'NSPrincipalClass': 'NSApplication', 'NSHighResolutionCapable': True, 'LSApplicationCategoryType': 'public.app-category.graphics-design',
       'CFBundleDocumentTypes': documents, 'UTImportedTypeDeclarations': imported, 'CFBundleURLTypes': [{'CFBundleURLName': ID, 'CFBundleURLSchemes': ['almighty3d']}], 'NSAppTransportSecurity': {'NSAllowsLocalNetworking': True}}
if store:
    app = {**{k: v for k, v in app.items() if k != 'CFBundleURLTypes'}, 'CFBundleName': 'Almighty 3D', 'CFBundleDisplayName': 'Almighty 3D', 'CFBundleExecutable': 'Almighty 3D', 'ITSAppUsesNonExemptEncryption': False,
           'CFBundleDocumentTypes': [{k: v for k, v in d.items() if k != 'AlmightyTakes'} for d in documents]}
if ios:
    about = {'CFBundleVersion': sys.argv[4], 'MinimumOSVersion': '18.4', 'UIDeviceFamily': [1, 2], 'UIRequiredDeviceCapabilities': ['arm64'], **json.loads(sys.argv[5])}
    common = {**{k: v for k, v in common.items() if k != 'LSMinimumSystemVersion'}, **about}
    turns = ['UIInterfaceOrientationPortrait', 'UIInterfaceOrientationLandscapeLeft', 'UIInterfaceOrientationLandscapeRight']
    app = {**common, 'CFBundleIdentifier': ID, 'CFBundleName': 'Almighty 3D', 'CFBundleDisplayName': 'Almighty 3D', 'CFBundleExecutable': 'Almighty3D', 'CFBundlePackageType': 'APPL', 'LSRequiresIPhoneOS': True, 'UILaunchScreen': {},
           'UIApplicationSceneManifest': {'UIApplicationSupportsMultipleScenes': False}, 'UISupportedInterfaceOrientations': turns, 'UISupportedInterfaceOrientations~ipad': turns + ['UIInterfaceOrientationPortraitUpsideDown'], 'UIUserInterfaceStyle': 'Light', 'UIApplicationSupportsIndirectInputEvents': True,
           'CFBundleDocumentTypes': [{k: v for k, v in d.items() if k != 'AlmightyTakes'} for d in documents], 'UTImportedTypeDeclarations': imported, 'LSSupportsOpeningDocumentsInPlace': True, 'ITSAppUsesNonExemptEncryption': False, 'WKAppBoundDomains': ['almighty.you'],
           'NSCameraUsageDescription': 'The camera shows the room your 3D model stands in.', 'NSPhotoLibraryAddUsageDescription': 'Saves the pictures and videos you make of your models.', 'NSAppTransportSecurity': {'NSAllowsLocalNetworking': True}}
# What macOS shows nothing of by itself. The other identifiers are names other programs give the same files.
seen = ['org.khronos.glb', 'com.autodesk.mac.fbx', 'com.autodesk.fbx', 'you.almighty.3mf', 'com.microsoft.3mf', 'org.3mf.3mf', 'you.almighty.vrm', 'com.vrmc.vrm', 'you.almighty.off', 'you.almighty.gcode', 'you.almighty.bgcode', 'you.almighty.fcstd', 'org.blenderfoundation.blender.file']
if ios: seen += ['public.standard-tesselated-geometry-format', 'public.geometry-definition-format', 'public.polygon-file-format']
def extension(name, point, principal, more): return {**common, 'CFBundleIdentifier': f'{ID}.{name.lower()}', 'CFBundleName': name, 'CFBundleDisplayName': 'Almighty 3D' if ios or store else 'Almighty 3D Viewer', 'CFBundleExecutable': name, 'CFBundlePackageType': 'XPC!', 'NSExtension': {'NSExtensionPointIdentifier': point, 'NSExtensionPrincipalClass': principal, 'NSExtensionAttributes': {'QLSupportedContentTypes': seen, **more}}}
for path, what in {'app.plist': app, 'Pictures.plist': extension('Pictures', 'com.apple.quicklook.thumbnail', 'ModelThumbnail', {'QLThumbnailMinimumDimension': 0}), 'Preview.plist': extension('Preview', 'com.apple.quicklook.preview', 'ModelPreview', {'QLSupportsSearchableItems': False})}.items():
    (out/path).write_bytes(plistlib.dumps(what))
print(len(imported), 'types of our own naming,', sum(len(e.split()) for _, _, _, k in KINDS for e in k), 'extensions')
