import Foundation

extension Error {
    public var explained: String {
        if let described = (self as? LocalizedError)?.errorDescription { return described }
        return Swift.type(of: self) is NSError.Type ? (self as NSError).localizedDescription : String(describing: self)
    }
}
