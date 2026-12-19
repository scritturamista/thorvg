import CThorVG
import Foundation

/// An SVG image or Lottie animation, rendered by ThorVG into a pixel buffer.
///
/// Load one from a file or a string, or get them from a `.lottie` archive through `Animations`.
/// Set `frame`, then call `render`. An SVG is a still image with a `frameCount` of 0.
///
/// An instance is not thread-safe: use it from one thread at a time.
public final class Animation {
    /// The animation's id in its `.lottie` manifest, or `nil` if it was not loaded from an archive.
    public let id: String?
    /// The content's natural size.
    public let size: CGSize
    /// The number of frames, or 0 for a still image.
    public let frameCount: Float
    /// The length in seconds, or 0 for a still image.
    public let duration: Double

    /// The frame that `render` draws, from 0 up to `frameCount`. Has no effect on a still image.
    public var frame: Float {
        get {
            var frame: Float = 0
            _ = tvg_animation_get_frame(handle, &frame)
            return frame
        }
        set {
            // ThorVG reports an unchanged frame or a still image as an error; neither needs handling.
            _ = tvg_animation_set_frame(handle, newValue)
        }
    }

    private let handle: Tvg_Animation
    private let picture: Tvg_Paint
    private let resolver: ArchiveAssetResolver?
    private var canvas: Tvg_Canvas?
    private var renderedWidth = 0
    private var renderedHeight = 0

    /// Loads an SVG or Lottie JSON file. ThorVG resolves images that the file references relative to its folder.
    ///
    /// For a `.lottie` archive, use `Animations` instead.
    public convenience init(contentsOf url: URL) throws {
        guard url.isFileURL else { throw ThorVGError.invalidArgument }
        try self.init(id: nil, resolver: nil) { picture in
            url.withUnsafeFileSystemRepresentation { path in
                guard let path else { return TVG_RESULT_INVALID_ARGUMENT }
                return tvg_picture_load(picture, path)
            }
        }
    }

    /// Loads SVG markup or Lottie JSON from a string.
    public convenience init(string: String) throws {
        let isSVG = string.first(where: { !$0.isWhitespace && $0 != "\u{FEFF}" }) == "<"
        try self.init(data: Data(string.utf8), mimeType: isSVG ? "svg" : "lottie+json", id: nil, resolver: nil)
    }

    /// Loads in-memory content, asking `resolver` for any images and fonts it references.
    convenience init(data: Data, mimeType: String, id: String?, resolver: ArchiveAssetResolver?) throws {
        guard !data.isEmpty, data.count <= UInt32.max else { throw ThorVGError.invalidArgument }
        try self.init(id: id, resolver: resolver) { picture in
            data.withUnsafeBytes { bytes in
                tvg_picture_load_data(picture, bytes.baseAddress?.assumingMemoryBound(to: CChar.self),
                                      UInt32(bytes.count), mimeType, nil, true)
            }
        }
    }

    private init(id: String?, resolver: ArchiveAssetResolver?, load: (Tvg_Paint) -> Tvg_Result) throws {
        try check(Engine.status)
        guard let handle = tvg_animation_new() else { throw ThorVGError.failedAllocation }
        guard let picture = tvg_animation_get_picture(handle) else {
            tvg_animation_del(handle)
            throw ThorVGError.failedAllocation
        }

        if let resolver {
            // The resolver must be set before loading. The animation keeps `resolver` alive until it is deleted.
            let context = Unmanaged.passUnretained(resolver).toOpaque()
            let result = tvg_picture_set_asset_resolver(picture, { paint, source, context in
                guard let paint, let source, let context else { return false }
                let resolver = Unmanaged<ArchiveAssetResolver>.fromOpaque(context).takeUnretainedValue()
                return resolver.resolve(String(cString: source), into: paint)
            }, context, false)
            guard result == TVG_RESULT_SUCCESS else {
                tvg_animation_del(handle)
                throw ThorVGError(result)
            }
        }

        let result = load(picture)
        guard result == TVG_RESULT_SUCCESS else {
            tvg_animation_del(handle)
            throw ThorVGError(result)
        }

        var width: Float = 0, height: Float = 0, frames: Float = 0, seconds: Float = 0
        _ = tvg_picture_get_size(picture, &width, &height)
        _ = tvg_animation_get_total_frame(handle, &frames)  // not supported for still images: stays 0
        _ = tvg_animation_get_duration(handle, &seconds)

        self.id = id
        self.size = CGSize(width: CGFloat(width), height: CGFloat(height))
        self.frameCount = frames
        self.duration = Double(seconds)
        self.handle = handle
        self.picture = picture
        self.resolver = resolver
    }

    deinit {
        if let canvas { tvg_canvas_destroy(canvas) }
        // Waits for ThorVG's background work, so `resolver` is not called after this.
        tvg_animation_del(handle)
    }

    /// Draws `frame` into `buffer`, scaled to fit and centered. Pixels outside the content are cleared.
    ///
    /// This is the same as setting the `frame` property and then rendering; `frame` keeps the new value.
    /// For a still image, `frame` has no effect.
    ///
    /// Pixels are 32-bit premultiplied ARGB, stored as B, G, R, A bytes on Apple platforms. That matches
    /// `kCVPixelFormatType_32BGRA`, and a `CGContext` with `premultipliedFirst` alpha and `byteOrder32Little`.
    public func render(into buffer: UnsafeMutableRawPointer, frame: Float, width: Int, height: Int, bytesPerRow: Int) throws {
        guard width > 0, height > 0, bytesPerRow >= width * 4, bytesPerRow % 4 == 0,
              bytesPerRow / 4 <= UInt32.max, height <= UInt32.max else { throw ThorVGError.invalidArgument }

        // ThorVG reports an unchanged frame or a still image as an error; neither needs handling.
        _ = tvg_animation_set_frame(handle, frame)
        let canvas = try self.canvas ?? makeCanvas()
        try check(tvg_swcanvas_set_target(canvas, buffer.assumingMemoryBound(to: UInt32.self),
                                          UInt32(bytesPerRow / 4), UInt32(width), UInt32(height),
                                          TVG_COLORSPACE_ARGB8888))
        if width != renderedWidth || height != renderedHeight {
            fit(width: Float(width), height: Float(height))
            renderedWidth = width
            renderedHeight = height
        }
        try check(tvg_canvas_update(canvas))
        try check(tvg_canvas_draw(canvas, true))
        try check(tvg_canvas_sync(canvas))
    }

    /// Draws the current frame into a new `width` × `height` pixel array, in the format `render(into:)` describes.
    public func render(width: Int, height: Int) throws -> [UInt32] {
        guard width > 0, height > 0 else { throw ThorVGError.invalidArgument }
        var pixels = [UInt32](repeating: 0, count: width * height)
        let frame = self.frame
        try pixels.withUnsafeMutableBytes { bytes in
            try render(into: bytes.baseAddress!, frame: frame, width: width, height: height, bytesPerRow: width * 4)
        }
        return pixels
    }

    private func makeCanvas() throws -> Tvg_Canvas {
        guard let canvas = tvg_swcanvas_create(TVG_ENGINE_OPTION_DEFAULT) else { throw ThorVGError.failedAllocation }
        // The canvas takes its own reference to the picture; the animation keeps owning it.
        let result = tvg_canvas_add(canvas, picture)
        guard result == TVG_RESULT_SUCCESS else {
            tvg_canvas_destroy(canvas)
            throw ThorVGError(result)
        }
        self.canvas = canvas
        return canvas
    }

    /// Scales the content to fit `width` × `height`, keeping its aspect ratio, and centers it.
    private func fit(width: Float, height: Float) {
        let naturalWidth = Float(size.width), naturalHeight = Float(size.height)
        guard naturalWidth > 0, naturalHeight > 0 else { return }
        let scale = min(width / naturalWidth, height / naturalHeight)
        let fittedWidth = naturalWidth * scale, fittedHeight = naturalHeight * scale
        _ = tvg_picture_set_size(picture, fittedWidth, fittedHeight)
        _ = tvg_paint_translate(picture, (width - fittedWidth) / 2, (height - fittedHeight) / 2)
    }
}

/// Starts ThorVG once, on first use, for the life of the process.
enum Engine {
    static let status: Tvg_Result = {
        let workers = max(ProcessInfo.processInfo.activeProcessorCount - 1, 0)
        return tvg_engine_init(UInt32(workers))
    }()
}
