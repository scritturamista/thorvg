import CThorVG
import Foundation
import ZIPFoundation

/// Reads files from a `.lottie` archive, and loads the images and fonts that its animations reference.
///
/// `Animations` opens the archive and gives this resolver to every `Animation` it creates. ThorVG can call
/// `resolve` from its worker threads, so all archive access is serialized.
final class ArchiveAssetResolver: @unchecked Sendable {
    private let archive: Archive
    private let lock = NSLock()
    /// ThorVG registers fonts globally by name, so names are made unique to this archive.
    private let fontNamePrefix = "dotlottie-\(UUID().uuidString)/"
    private var loadedFonts: Set<String> = []

    /// Reads the archive from a file, which stays open for as long as the resolver exists.
    init(url: URL) throws {
        do {
            archive = try Archive(url: url, accessMode: .read)
        } catch {
            throw ThorVGError.unreadableArchive
        }
    }

    /// Reads the archive from memory. The resolver keeps `data` for as long as it exists.
    init(data: Data) throws {
        // ZIPFoundation (as of 0.9.21) never releases the data of an in-memory archive that it fails to open,
        // so data that it would turn away is turned away here first.
        guard Self.hasEndOfCentralDirectory(data) else { throw ThorVGError.unreadableArchive }
        do {
            archive = try Archive(data: data, accessMode: .read)
        } catch {
            throw ThorVGError.unreadableArchive
        }
    }

    deinit {
        // Every animation that used these fonts has been deleted by now.
        for name in loadedFonts { _ = tvg_font_unload(name) }
    }

    /// The decompressed contents of the file at `path`, or `nil` if the archive has no such file.
    func contents(of path: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return extract(path)
    }

    /// Finds the asset that `source` names, and loads it into `paint`: an image into a picture, a font into a text.
    func resolve(_ source: String, into paint: Tvg_Paint) -> Bool {
        var type = TVG_TYPE_UNDEF
        guard tvg_paint_get_type(paint, &type) == TVG_RESULT_SUCCESS else { return false }
        lock.lock()
        defer { lock.unlock() }
        switch type {
        case TVG_TYPE_PICTURE: return loadImage(source, into: paint)
        case TVG_TYPE_TEXT: return loadFont(source, into: paint)
        default: return false
        }
    }

    /// Images: the path as given (ThorVG prefixes "./"), then the file name in the v2 and v1 image folders.
    private func loadImage(_ source: String, into picture: Tvg_Paint) -> Bool {
        guard !source.hasPrefix("http://"), !source.hasPrefix("https://") else { return false }
        let path = Self.normalized(source)
        let name = Self.fileName(path)
        for candidate in Self.unique([path, "i/" + name, "images/" + name]) {
            guard let data = extract(candidate) else { continue }
            return data.withUnsafeBytes { bytes in
                tvg_picture_load_data(picture, bytes.baseAddress?.assumingMemoryBound(to: CChar.self),
                                      UInt32(bytes.count), Self.mimeType(of: candidate), nil, true) == TVG_RESULT_SUCCESS
            }
        }
        return false
    }

    /// Fonts arrive as a path, or as "name:<family>", which is looked up as a file in the v2 `f/` folder or `fonts/`.
    private func loadFont(_ source: String, into text: Tvg_Paint) -> Bool {
        let candidates: [String]
        if source.hasPrefix("name:") {
            let family = String(source.dropFirst("name:".count))
            candidates = ["f/", "fonts/"].flatMap { folder in ["ttf", "otf"].map { "\(folder)\(family).\($0)" } }
        } else {
            let path = Self.normalized(source)
            let name = Self.fileName(path)
            candidates = Self.unique([path, "f/" + name, "fonts/" + name])
        }
        for candidate in candidates {
            let fontName = fontNamePrefix + candidate
            if !loadedFonts.contains(fontName) {
                guard let data = extract(candidate) else { continue }
                let loaded = data.withUnsafeBytes { bytes in
                    tvg_font_load_data(fontName, bytes.baseAddress?.assumingMemoryBound(to: CChar.self),
                                       UInt32(bytes.count), Self.mimeType(of: candidate), true) == TVG_RESULT_SUCCESS
                }
                guard loaded else { continue }
                loadedFonts.insert(fontName)
            }
            return tvg_text_set_font(text, fontName) == TVG_RESULT_SUCCESS
        }
        return false
    }

    /// Call only while holding `lock`.
    private func extract(_ path: String) -> Data? {
        guard let entry = archive[path], entry.type == .file, entry.uncompressedSize <= UInt32.max else { return nil }
        var data = Data(capacity: Int(entry.uncompressedSize))
        do {
            _ = try archive.extract(entry) { data.append($0) }
        } catch {
            return nil
        }
        return data
    }

    /// Whether ZIPFoundation will find a readable end of central directory record in `data`, the one condition
    /// under which it opens an in-memory archive for reading. It uses the last record signature with room for the
    /// record's 22 bytes after it, and requires the record's comment to fit in the bytes that follow.
    private static func hasEndOfCentralDirectory(_ data: Data) -> Bool {
        let recordSize = 22
        let signature = Data([0x50, 0x4b, 0x05, 0x06])
        guard data.count >= recordSize,
              let record = data.range(of: signature, options: .backwards,
                                      in: data.startIndex..<(data.endIndex - recordSize + signature.count))
        else { return false }
        let commentLength = Int(data[record.lowerBound + 20]) | Int(data[record.lowerBound + 21]) << 8
        return data.endIndex - record.lowerBound >= recordSize + commentLength
    }

    /// "./i//img.png" becomes "i/img.png".
    private static func normalized(_ path: String) -> String {
        path.split(separator: "/").filter { $0 != "." }.joined(separator: "/")
    }

    private static func fileName(_ path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }

    private static func unique(_ paths: [String]) -> [String] {
        var seen = Set<String>()
        return paths.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private static func mimeType(of path: String) -> String? {
        switch fileName(path).split(separator: ".").last?.lowercased() {
        case "png": return "png"
        case "jpg", "jpeg": return "jpg"
        case "webp": return "webp"
        case "svg": return "svg"
        case "ttf", "ttc": return "ttf"
        case "otf", "otc": return "otf"
        default: return nil  // ThorVG tries each loader in turn
        }
    }
}
