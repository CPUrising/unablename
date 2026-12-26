import Foundation

enum SpeakingError: LocalizedError, Equatable {
    case permissionDenied
    case speechPermissionDenied
    case recordingFailed(String)
    case invalidAudioFile
    case speechRecognitionUnavailable
    case speechRecognitionFailed(String)
    case emptyTranscript

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            "需要麦克风与语音识别权限才能录音评测，请在系统设置中允许访问。"
        case .speechPermissionDenied:
            "需要语音识别权限才能识别音频文件，请在系统设置中允许访问。"
        case .recordingFailed(let message):
            "录音失败：\(message)"
        case .invalidAudioFile:
            "所选文件无法作为音频读取，请选择有效的录音文件。"
        case .speechRecognitionUnavailable:
            "当前设备的语音识别暂时不可用，请稍后重试或在真机上体验。"
        case .speechRecognitionFailed(let message):
            "语音识别失败：\(message)"
        case .emptyTranscript:
            "没有识别到有效的英语朗读，请靠近麦克风、放慢语速后再试一次。"
        }
    }
}
