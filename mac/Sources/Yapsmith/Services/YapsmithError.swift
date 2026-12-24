import Foundation

struct YapsmithError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}
