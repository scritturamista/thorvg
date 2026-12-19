import CThorVG

/// Errors thrown by `Animation` and `Animations`.
public enum ThorVGError: Error, Equatable, Sendable {
    // Failures reported by ThorVG.
    case invalidArgument
    case insufficientCondition
    case failedAllocation
    case memoryCorruption
    case notSupported
    case systemError
    case unknown

    // Problems with a .lottie archive.
    /// The file could not be opened as a ZIP archive.
    case unreadableArchive
    /// The archive has no `manifest.json`.
    case missingManifest
    /// `manifest.json` is not valid JSON or has no `animations` array of entries with an `id`.
    case invalidManifest
    /// None of the manifest's animations has a loadable `a/<id>.json` or `animations/<id>.json`.
    case noAnimationsFound

    init(_ result: Tvg_Result) {
        switch result {
        case TVG_RESULT_INVALID_ARGUMENT: self = .invalidArgument
        case TVG_RESULT_INSUFFICIENT_CONDITION: self = .insufficientCondition
        case TVG_RESULT_FAILED_ALLOCATION: self = .failedAllocation
        case TVG_RESULT_MEMORY_CORRUPTION: self = .memoryCorruption
        case TVG_RESULT_NOT_SUPPORTED: self = .notSupported
        case TVG_RESULT_SYSTEM_ERROR: self = .systemError
        default: self = .unknown
        }
    }
}

/// Throws if a ThorVG call did not succeed.
func check(_ result: Tvg_Result) throws {
    guard result == TVG_RESULT_SUCCESS else { throw ThorVGError(result) }
}
