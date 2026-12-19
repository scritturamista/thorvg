import Foundation

/// The animations in a `.lottie` file: a ZIP archive whose `manifest.json` lists them.
///
/// Each animation's images and fonts are loaded from the archive when ThorVG needs them,
/// so an `Animation` keeps the archive (its file open, or its data in memory) for as long as it exists.
///
/// For each manifest entry, the animation is read from `a/<id>.json` or `animations/<id>.json`,
/// whichever exists, whatever spec version the manifest declares. Entries with no such file are skipped.
public final class Animations {
    /// The manifest's animations whose JSON was found and loaded, in manifest order.
    public let animations: [Animation]

    /// Opens a `.lottie` file and loads every animation listed in its `manifest.json`.
    public convenience init(contentsOf url: URL) throws {
        try self.init(resolver: ArchiveAssetResolver(url: url))
    }

    /// Reads a `.lottie` archive from memory, such as one downloaded or taken from an asset catalog,
    /// and loads every animation listed in its `manifest.json`.
    public convenience init(data: Data) throws {
        try self.init(resolver: ArchiveAssetResolver(data: data))
    }

    private init(resolver: ArchiveAssetResolver) throws {
        guard let manifestData = resolver.contents(of: "manifest.json") else { throw ThorVGError.missingManifest }
        guard let manifest = try? JSONDecoder().decode(Manifest.self, from: manifestData) else {
            throw ThorVGError.invalidManifest
        }

        let found = manifest.animations.compactMap { entry -> Animation? in
            for path in ["a/\(entry.id).json", "animations/\(entry.id).json"] {
                guard let json = resolver.contents(of: path) else { continue }
                return try? Animation(data: json, mimeType: "lottie+json", id: entry.id, resolver: resolver)
            }
            return nil
        }
        guard !found.isEmpty else { throw ThorVGError.noAnimationsFound }
        animations = found
    }

    /// The animation with the given manifest id.
    public subscript(id: String) -> Animation? {
        animations.first { $0.id == id }
    }
}

private struct Manifest: Decodable {
    struct Entry: Decodable {
        let id: String
    }
    let animations: [Entry]
}
