import Foundation

/// A replay owns its request. Late results cannot replace a different replay.
struct ReplayAnalysis: Equatable {
    let id: UUID
    var findings: [TacticalFinding]?
}

final class ReplayAnalysisMiddleware: ReduxMiddleware {
    private var running: (id: UUID, task: Task<Void, Never>)?

    func invoke(action: ReduxAction, state: AppState) -> ReduxFlow<Mutation> {
        guard let action = (action as? AppAction)?.uiAction else { return emptyFlow() }
        switch action {
        case .analyzeReplay(let id, let timeline):
            running?.task.cancel()
            return ReduxFlow { [weak self] emit in
                let task = Task { @MainActor in
                    guard let findings = try? await Self.run(timeline), !Task.isCancelled else { return }
                    emit(ReplayAnalysisResult(id: id, findings: findings))
                }
                self?.running = (id, task)
            }
        case .dismissAnalysis(let id) where running?.id == id:
            running?.task.cancel()
            running = nil
        default:
            break
        }
        return emptyFlow()
    }

    @concurrent nonisolated private static func run(_ timeline: ReplayTimeline) async throws -> [TacticalFinding] {
        try ReplayTactics.analyze(timeline)
    }
}

struct ReplayAnalysisResult: Mutation {
    let id: UUID
    let findings: [TacticalFinding]
}
