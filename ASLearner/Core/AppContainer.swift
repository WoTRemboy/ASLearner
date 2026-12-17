import LearningFeature
import LearningDomain
import Foundation
import LearningProgress

struct AppContainer {
    let gestureRecognitionService: GestureRecognitionServiceProtocol
    let quizGenerationService: QuizGenerationServiceProtocol
    let gamificationService: GamificationServiceProtocol
    let localLLMService: LocalLLMServiceProtocol

    // Each app model gets a fresh path shared by the course, quizzes and profile.
    var makeCourse: () -> any RestorableCourse = { LocalLearningFlowService() }
    var lessonContent: LessonContent = IntroductoryCourse.content
    var gestures: [GestureModel] = GestureRepository.gestures
    var dictionarySource: OfflineDictionary.Source = .prototype
    var upcomingSections: @MainActor (Int) -> [LearningSection] = { _ in [] }

    var makeRehearsalMotion: @MainActor () -> MotionFactory? = { LocalMotionProcessor.researchFactory }
    var startCamera: @MainActor (CameraFrameProvider) -> Void = { $0.requestAccessAndStart() }

    func makeRecognition(_ target: GestureType, origin: ExerciseAttempt.Origin) -> LiveGestureRecognitionViewModel {
        let model = LiveGestureRecognitionViewModel(targetGesture: target, origin: origin) { [startCamera] camera in
            startCamera(camera)
        }
        model.configure(service: gestureRecognitionService)
        return model
    }

    static let demo: AppContainer = {
        let runtime: LlamaCppRuntimeProtocol = (try? LlamaCppRuntime(modelName: "Qwen3-0.6B-Q8_0")) ?? UnavailableLlamaCppRuntime()
        let localLLMService = LlamaCppLocalLLMService(runtime: runtime)

        return AppContainer(
            gestureRecognitionService: MediaPipeGestureRecognitionService(),
            quizGenerationService: AdaptiveQuizGenerationService(localLLMService: localLLMService),
            gamificationService: GamificationService(progressService: .init()),
            localLLMService: localLLMService
        )
    }()
}
