import Foundation
import Testing
@testable import EnglishCoach

struct CustomSampleImportPolicyTests {
    private func words(_ count: Int) -> String {
        (0..<count).map { "word\($0)" }.joined(separator: " ")
    }

    @Test("时长路由按 60 秒与 300 秒边界划分")
    func routeBoundaries() {
        #expect(CustomSampleImportPolicy.route(forDuration: 60) == .localOnly)
        #expect(CustomSampleImportPolicy.route(forDuration: 59.9) == .localOnly)
        #expect(CustomSampleImportPolicy.route(forDuration: 60.1) == .remoteOnly)
        #expect(CustomSampleImportPolicy.route(forDuration: 300) == .remoteOnly)
        #expect(CustomSampleImportPolicy.route(forDuration: 300.1) == .overLimit)
        #expect(CustomSampleImportPolicy.route(forDuration: 0) == .overLimit)
        #expect(CustomSampleImportPolicy.route(forDuration: -1) == .overLimit)
        #expect(CustomSampleImportPolicy.route(forDuration: .nan) == .overLimit)
    }

    @Test("词数按与评分一致的英文分词统计")
    func wordCountMatchesTokenizer() {
        #expect(CustomSampleImportPolicy.wordCount(in: "") == 0)
        #expect(CustomSampleImportPolicy.wordCount(in: "   ") == 0)
        #expect(CustomSampleImportPolicy.wordCount(in: "Hello, there!") == 2)
        #expect(CustomSampleImportPolicy.wordCount(in: "I don't know.") == 3)
    }

    @Test("本机识别原文超过 30 词时不可直接保存，编辑后可保存")
    func localWordLimit() {
        let overLimit = words(31)
        #expect(CustomSampleImportPolicy.validateSave(text: "  ", originalRecognizedText: overLimit, isRemoteResult: false) == .empty)
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: overLimit,
                originalRecognizedText: overLimit,
                isRemoteResult: false
            ) == .tooLong
        )
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: overLimit,
                originalRecognizedText: overLimit,
                isRemoteResult: false
            ) == .tooLong
        )
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: "  " + overLimit + "\n",
                originalRecognizedText: overLimit,
                isRemoteResult: false
            ) == .tooLong
        )
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: words(30),
                originalRecognizedText: overLimit,
                isRemoteResult: false
            ) == nil
        )
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: words(31),
                originalRecognizedText: words(20),
                isRemoteResult: false
            ) == nil
        )
    }

    @Test("大模型结果上限 120 词，来源为远端时 31 词可直接保存")
    func remoteWordLimit() {
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: words(31),
                originalRecognizedText: words(31),
                isRemoteResult: true
            ) == nil
        )
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: words(120),
                originalRecognizedText: words(120),
                isRemoteResult: true
            ) == nil
        )
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: words(121),
                originalRecognizedText: words(121),
                isRemoteResult: true
            ) == .tooLong
        )
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: words(121),
                originalRecognizedText: nil,
                isRemoteResult: false
            ) == .tooLong
        )
        #expect(
            CustomSampleImportPolicy.validateSave(
                text: words(40),
                originalRecognizedText: nil,
                isRemoteResult: false
            ) == nil
        )
    }

    @Test("上传语境的质量提示文案")
    func qualityHints() {
        #expect(CustomSampleImportPolicy.qualityHint(for: .acceptable) == nil)
        #expect(CustomSampleImportPolicy.qualityHint(for: .tooShort)?.contains("太短") == true)
        #expect(CustomSampleImportPolicy.qualityHint(for: .tooQuiet)?.contains("音量太低") == true)
        #expect(CustomSampleImportPolicy.qualityHint(for: .mostlySilent)?.contains("大段没有声音") == true)
    }
}
