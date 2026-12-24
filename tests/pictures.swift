import Cocoa
import QuickLookThumbnailing

/// pictures-of <out folder> <files…>: the picture Finder would show of each, made by whichever extension macOS picks for it.
let out = URL(fileURLWithPath: CommandLine.arguments[1]), files = CommandLine.arguments.dropFirst(2).map { URL(fileURLWithPath: $0) }
var failed = false, left = files.count
for file in files {
    let ask = QLThumbnailGenerator.Request(fileAt: file, size: CGSize(width: 256, height: 256), scale: 1, representationTypes: .thumbnail), began = Date()
    QLThumbnailGenerator.shared.generateBestRepresentation(for: ask) { picture, problem in
        DispatchQueue.main.async {
            if let picture, let png = NSBitmapImageRep(cgImage: picture.cgImage).representation(using: .png, properties: [:]) {
                try? png.write(to: out.appendingPathComponent(file.lastPathComponent + ".png")); print(String(format: "PASS  picture of %@ in %.1f s", file.lastPathComponent, Date().timeIntervalSince(began)))
            } else { failed = true; print("FAIL  picture of \(file.lastPathComponent): \(problem?.localizedDescription ?? "none")") }
            left -= 1; if left == 0 { exit(failed ? 1 : 0) }
        }
    }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 60) { print("FAIL  \(left) pictures never came"); exit(1) }
dispatchMain()
