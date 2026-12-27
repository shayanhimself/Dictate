import Foundation

enum ModelDownloadError: LocalizedError, Equatable {
    case noConnection
    case notFound
    case serverError(Int)
    case webPage
    case wrongFingerprint
    case notEnoughSpace(needed: Int64?)
    case cannotUnpack
    case incomplete
    case other

    var errorDescription: String? {
        let retry = "Retry, or import the model in Settings > Models."
        return switch self {
        case .noConnection: "No connection to GitHub. \(retry)"
        case .notFound: "The model is not on GitHub any more. Update Dictate, or import the model in Settings > Models."
        case .serverError(let status): "GitHub answered with error \(status). \(retry)"
        case .webPage: "Received a web page instead of the model. If this network has a sign-in page, sign in. \(retry)"
        case .wrongFingerprint: "The downloaded file is damaged and was not used. \(retry)"
        case .notEnoughSpace(let needed?):
            "Not enough disk space: \(needed.formatted(.byteCount(style: .file))) needed. Free some space, then retry."
        case .notEnoughSpace(nil): "Not enough disk space. Free some space, then retry."
        case .cannotUnpack: "The model could not be unpacked. Check that there is free disk space. \(retry)"
        case .incomplete: "The downloaded model is incomplete and was not used. \(retry)"
        case .other: "The download failed. \(retry)"
        }
    }

    /// Replaces the system's own errors, which can be long and technical.
    static func readable(_ error: any Error) -> ModelDownloadError {
        if let error = error as? ModelDownloadError { return error }
        if isOutOfSpace(error) { return .notEnoughSpace(needed: nil) }
        let error = error as NSError
        let cfNetwork = kCFErrorDomainCFNetwork as String
        // Not only `URLError`: a proxy that does not answer, for example, gives a CFNetwork error.
        switch error.domain {
        // The file could not be written.
        case NSURLErrorDomain where (-3007 ... -3000).contains(error.code): return .other
        case NSURLErrorDomain, NSPOSIXErrorDomain, cfNetwork: return .noConnection
        default: return .other
        }
    }

    private static func isOutOfSpace(_ error: any Error) -> Bool {
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain, error.code == NSFileWriteOutOfSpaceError { return true }
        if error.domain == NSPOSIXErrorDomain, error.code == Int(ENOSPC) { return true }
        return error.underlyingErrors.contains(where: isOutOfSpace)
    }
}
