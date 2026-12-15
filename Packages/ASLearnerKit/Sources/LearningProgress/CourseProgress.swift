import LearningDomain

extension ProgressService {
    public func complete<Step: CourseStep>(_ id: StepID, in steps: inout [Step]) -> Step? {
        guard let index = steps.firstIndex(where: { $0.id == id.rawValue }),
              steps[index].status.canStart else { return nil }

        guard steps[index].status != .completed else { return steps[index] }
        steps[index].status = .completed
        let next = index + 1
        if steps.indices.contains(next), steps[next].status == .locked {
            steps[next].status = .available
        }
        return steps[index]
    }

    public func completionRatio<Step: CourseStep>(for steps: [Step]) -> Double {
        guard !steps.isEmpty else { return 0 }
        return Double(steps.filter { $0.status == .completed }.count) / Double(steps.count)
    }
}
