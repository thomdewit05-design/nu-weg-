import Foundation
import Valhalla
import ValhallaConfigModels

enum LocalRouterError: Error {
    /// De kaartgegevens staan nog niet op het toestel.
    case noData
    /// De rekenmotor kon de kaartgegevens niet openen.
    case engine
    /// De rekenmotor vond geen route of weigerde de vraag.
    case rejected
}

/// Rekent routes uit op het toestel zelf, met het routeprogramma Valhalla en de gedownloade
/// kaartgegevens van Nederland. Er gaat geen routevraag over internet.
final class LocalRouter: @unchecked Sendable {
    static let shared = LocalRouter()

    /// De rekenmotor mag maar door één draad tegelijk gebruikt worden.
    private let queue = DispatchQueue(label: "nuweg.localrouter", qos: .userInitiated)
    private var engine: Valhalla?
    /// Alleen voor tests: kaartgegevens op een andere plek dan de download van de app.
    private let tarOverride: URL?

    init(tarOverride: URL? = nil) {
        self.tarOverride = tarOverride
    }

    func route(_ requestJSON: String) async throws -> Data {
        try await run { try $0.route(rawRequest: requestJSON) }
    }

    func traceAttributes(_ requestJSON: String) async throws -> Data {
        try await run { try $0.traceAttributes(rawRequest: requestJSON) }
    }

    /// Sluit de rekenmotor, bijvoorbeeld voordat nieuwe kaartgegevens worden neergezet.
    func reset() {
        queue.sync {
            engine?.close()
            engine = nil
        }
    }

    private func run(_ action: @escaping (Valhalla) throws -> String) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let engine = try self.openEngine()
                    let response: String
                    do {
                        response = try action(engine)
                    } catch {
                        throw LocalRouterError.rejected
                    }
                    continuation.resume(returning: Data(response.utf8))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func openEngine() throws -> Valhalla {
        if let engine { return engine }
        guard let tar = tarOverride ?? MapDataFiles.installedTar else { throw LocalRouterError.noData }
        do {
            let created = try Valhalla(try ValhallaConfig(tileExtractTar: tar))
            engine = created
            return created
        } catch {
            throw LocalRouterError.engine
        }
    }
}
