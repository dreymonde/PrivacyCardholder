import Foundation

enum ScanFileAccess {
    enum Failure: Error {
        case readFailed(underlyingError: any Error)
        case coordinatorSkippedRead
    }

    static func read(_ url: URL) throws -> Data {
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        var coordinationError: NSError?
        var result: Result<Data, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            result = Result { try Data(contentsOf: coordinatedURL, options: .uncached) }
        }
        if let coordinationError {
            throw Failure.readFailed(underlyingError: coordinationError)
        }
        switch result {
        case .success(let data):
            return data
        case .failure(let error):
            throw Failure.readFailed(underlyingError: error)
        case nil:
            throw Failure.coordinatorSkippedRead
        }
    }
}
