import Foundation
import SamanthaCore

package enum Refusal: LocalizedError, Equatable {
    case notNewer, noImage, stopped, notSent, wrongFile, diskFull, cannotOpen, notHers, wrongVersion
    case builtHere, readOnlyPlace, notAllowed, cannotSwap, alreadyUpdating, replaced, cancelled
    case didNotStart(String, back: String), notPutBack(String), failed(String)

    package var errorDescription: String? {
        switch self {
        case .notNewer: "There is no newer version"
        case .noImage: "GitHub gives no disk image that can be checked"
        case .stopped: "The download stopped. Check the internet"
        case .notSent: "GitHub didn’t send the new version"
        case .wrongFile: "The download isn’t the file GitHub announced, so it wasn’t installed"
        case .diskFull: "There isn’t enough free space on this Mac"
        case .cannotOpen: "The new version’s disk image can’t be opened"
        case .notHers: "The new version isn’t signed as Samantha, so it wasn’t installed"
        case .wrongVersion: "The download isn’t the version GitHub announced, so it wasn’t installed"
        case .builtHere: "This copy was built on this Mac, so it can’t update itself"
        case .readOnlyPlace: "To update here, move Samantha to Applications first"
        case .notAllowed: "macOS doesn’t let this account change the app"
        case .cannotSwap: "An app on this disk can’t update itself"
        case .alreadyUpdating: "Another update is running"
        case .replaced: "The app was replaced in the meantime"
        case .cancelled: "The update was cancelled"
        case .didNotStart(let new, let old): "\(new) didn’t start, so \(old) is back"
        case .notPutBack(let new): "\(new) didn’t start, and the old version couldn’t be put back"
        case .failed(let why): why
        }
    }

    package var mayPass: Bool { self == .stopped || self == .notSent }

    init(_ error: any Error) {
        self = switch error {
        case let refusal as Refusal: refusal
        case is CancellationError, URLError.cancelled: .cancelled
        case is Download.Failure: .wrongFile
        case URLError.badServerResponse: .notSent
        case is URLError: .stopped
        case CocoaError.fileWriteNoPermission: .notAllowed
        default: error.isDiskFull ? .diskFull : .failed(error.explained)
        }
    }
}
