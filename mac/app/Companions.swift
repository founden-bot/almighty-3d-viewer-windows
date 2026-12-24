import Foundation

/// The files a model needs from beside it: a glTF's .bin, an OBJ's .mtl, pictures, a Source model's parts. A picture is taken
/// when the model (or its .mtl) names it; everything else in the folder is left alone, so a model opened from Downloads never
/// drags somebody's photos along. The Windows app keeps the same rules (src/Companions.cs).
struct Companion {
    let url: URL
    /// Where it stands from the model, with forward slashes, as the model's own file names it.
    let relative: String
}

enum Companions {
    private static let mostFiles = 400, mostBytes = 400 << 20, readNamesUpTo = 96 << 20
    private static let pictures = set("png jpg jpeg tga bmp tif tiff webp dds vtf gif hdr exr ktx2 psd sph spa")
    private static let textureFolders = set("textures texture tex maps materials images img sourceimages")
    /// Self-contained, so nothing beside them is looked for.
    private static let whole = set("glb vrm stl 3mf usdz step stp iges igs brep brp fcstd 3dm ifc gcode bgcode splat spz vox abc amf off bvh schem schematic litematic nbt mcstructure zip rar 7z unitypackage gma vpk")
    /// Files of the same name that belong to the model.
    private static let sameName = ["mdl": "vvd vtx dx90.vtx dx80.vtx sw.vtx phy", "ydr": "ytd", "ydd": "ytd", "yft": "ytd", "dff": "txd", "obj": "mtl", "gltf": "bin", "psk": "psa", "pskx": "psa", "md5mesh": "md5anim", "smd": "qc"]

    private static func set(_ words: String) -> Set<String> { Set(words.split(separator: " ").map(String.init)) }
    private static func ext(_ url: URL) -> String { url.pathExtension.lowercased() }

    static func of(_ model: URL) -> [Companion] {
        let kind = ext(model), folder = model.deletingLastPathComponent(), files = FileManager.default
        if whole.contains(kind) { return [] }
        var found: [Companion] = [], taken: Set<String> = [model.path], bytes = 0
        func take(_ url: URL) {
            guard found.count < mostFiles, taken.insert(url.path).inserted, let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes + size <= mostBytes else { return }
            bytes += size
            found.append(Companion(url: url, relative: relative(to: folder, url)))
        }
        let stem = model.deletingPathExtension().lastPathComponent
        for part in (sameName[kind] ?? "").split(separator: " ") {
            let url = folder.appendingPathComponent("\(stem).\(part)")
            if files.fileExists(atPath: url.path) { take(url) }
        }
        var names = namesIn(model)
        let near = list(folder, folders: false)
        for url in near where ["mtl", "bin", "vmt"].contains(ext(url)) && named(names, url) { take(url) }
        for library in found where ext(library.url) == "mtl" { names.append(namesIn(library.url)) }
        for url in near where pictures.contains(ext(url)) && (named(names, url) || (stem.count >= 3 && url.lastPathComponent.lowercased().hasPrefix(stem.lowercased()))) { take(url) }
        // A folder of textures beside the model is the model's own: what it names first, then the rest while it is small.
        for textures in (list(folder, folders: true) + list(folder.deletingLastPathComponent(), folders: true)) where textureFolders.contains(textures.lastPathComponent.lowercased()) {
            let all = deep(textures).filter { pictures.contains(ext($0)) || ext($0) == "vmt" }
            for url in all where named(names, url) { take(url) }
            if all.count <= 80 { all.forEach(take) }
        }
        return found
    }

    /// The folder a model needs that this app may not look into yet (a sandboxed app, a file opened by itself), or nil.
    static func asksFor(_ model: URL) -> URL? {
        let folder = model.deletingLastPathComponent(), needs: [String: [String]] = ["obj": ["mtllib"], "gltf": [".bin", ".png", ".jpg", ".jpeg", ".webp", ".ktx2"], "dae": ["<init_from"], "mdl": ["idst"], "dff": [""], "ydr": [""], "yft": [""]]
        guard let words = needs[ext(model)], (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) == nil else { return nil }
        let text = namesIn(model); return words.contains { $0.isEmpty || text.range(of: Data($0.utf8)) != nil } ? folder : nil
    }

    private static func list(_ folder: URL, folders: Bool) -> [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey], options: .skipsHiddenFiles)) ?? []
        return Array(all.prefix(4000)).filter { ((try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false) == folders }
    }

    private static func deep(_ folder: URL) -> [URL] {
        guard let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: .skipsHiddenFiles) else { return [] }
        var all: [URL] = []
        for case let url as URL in walk where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true { all.append(url); if all.count >= 4000 { break } }
        return all
    }

    /// Whether the model's text holds this file's name: as it is, or escaped as an address (glTF).
    private static func named(_ names: Data, _ url: URL) -> Bool {
        let name = url.lastPathComponent
        let ways = [name, name.precomposedStringWithCanonicalMapping, name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? name]
        return ways.contains { names.range(of: lower(Data($0.utf8))) != nil }
    }

    /// The model's bytes in lower case, two-byte text included (its zero bytes are left out), to look file names up in. Empty
    /// for a file too large to read for this.
    private static func namesIn(_ url: URL) -> Data {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= readNamesUpTo, let data = try? Data(contentsOf: url) else { return Data() }
        return lower(data)
    }

    private static func lower(_ data: Data) -> Data {
        var out = [UInt8](); out.reserveCapacity(data.count)
        for b in data where b != 0 { out.append(b >= 65 && b <= 90 ? b + 32 : b) }
        return Data(out)
    }

    private static func relative(to folder: URL, _ url: URL) -> String {
        let base = folder.standardizedFileURL.pathComponents, own = url.standardizedFileURL.pathComponents
        var same = 0
        while same < base.count, same < own.count - 1, base[same] == own[same] { same += 1 }
        return (Array(repeating: "..", count: base.count - same) + own[same...]).joined(separator: "/")
    }
}
