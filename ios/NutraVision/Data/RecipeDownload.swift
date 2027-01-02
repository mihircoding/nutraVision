import Foundation
import NutraCore

enum RecipeImportError: LocalizedError {
    case badLink, refused, notFound, tooLarge, notAPage, movedAway, noRecipe, noLines, failed

    var errorDescription: String? {
        switch self {
        case .badLink: return "That link can't be used. Paste the link of a recipe page, such as https://example.com/soup."
        case .refused: return "This site doesn't let apps read its pages. Copy the ingredients there and paste them under Text."
        case .notFound: return "The site says this page doesn't exist. Check the link."
        case .tooLarge: return "This page is too large to read. Copy the ingredients there and paste them under Text."
        case .notAPage: return "This link isn't a web page, so there is no recipe to read."
        case .movedAway: return "This link leads somewhere the app doesn't open. Open it in Safari, then paste the address of the recipe itself."
        case .noRecipe: return "No ingredient list was found on this page. Copy the ingredients there and paste them under Text."
        case .noLines: return "No ingredients were found. Paste them one per line, such as \"2 cups flour\"."
        case .failed: return "The page didn't load. Check the link and your connection, then try again."
        }
    }
}

/// Gets one web page that the person asked for, from this phone. It sends and keeps no cookies, only ever uses https, and
/// stops at a size and a time limit. All of it runs on the session's own serial queue.
final class RecipeDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private var data = Data()
    private var charset: String?
    private var redirects = 0
    private var problem: RecipeImportError?
    private var done: CheckedContinuation<ImportedRecipe, Error>?

    static func recipe(at url: URL) async throws -> ImportedRecipe {
        guard RecipeLink.isAllowed(url) else { throw RecipeImportError.badLink }
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 30
        let download = RecipeDownload()
        let session = URLSession(configuration: config, delegate: download, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        let task = session.dataTask(with: request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                download.done = continuation
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        redirects += 1
        guard redirects <= 5, let url = request.url, RecipeLink.isAllowed(url) else {
            problem = .movedAway
            return completionHandler(nil)
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if problem == nil {
            switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
            case 200..<300: break
            case 404, 410: problem = .notFound
            case 401, 402, 403, 406, 429, 451: problem = .refused
            default: problem = .failed
            }
        }
        if problem == nil, !["text/html", "application/xhtml+xml"].contains(response.mimeType?.lowercased() ?? "text/html") { problem = .notAPage }
        if problem == nil, response.expectedContentLength > Int64(RecipePage.maxBytes) { problem = .tooLarge }
        charset = response.textEncodingName
        completionHandler(problem == nil ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
        guard problem == nil else { return }
        data.append(chunk)  // already unpacked, so a small file can't unfold into a huge one
        if data.count > RecipePage.maxBytes {
            problem = .tooLarge
            data = Data()
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        defer { done = nil }
        if let problem {
            done?.resume(throwing: problem)
        } else if let error {
            done?.resume(throwing: (error as? URLError)?.code == .cancelled ? CancellationError() : RecipeImportError.failed)
        } else if let recipe = RecipePage.recipe(in: data, charset: charset) {
            done?.resume(returning: recipe)
        } else {
            done?.resume(throwing: RecipeImportError.noRecipe)
        }
    }
}
