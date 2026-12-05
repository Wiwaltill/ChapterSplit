import Foundation

/// Extension point only. No provider is configured or invoked in this release.
/// Any future remote provider must obtain explicit configuration and upload consent.
public protocol CoverExpansionProvider: Sendable {
    func expand(image: Data, squareSize: Int) async throws -> Data
}
