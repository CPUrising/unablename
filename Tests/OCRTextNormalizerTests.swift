import Testing
@testable import EnglishCoach

struct OCRTextNormalizerTests {
    @Test("去除空行并合并多余空白")
    func normalizesLines() {
        let raw = ["  Fill in the blanks.  ", "", "   ", "She   goes\tto school. ", "  "]
        #expect(OCRTextNormalizer.normalize(lines: raw) == "Fill in the blanks.\nShe goes to school.")
    }

    @Test("保留行顺序并处理中文")
    func keepsLineOrder() {
        let raw = ["第一题：阅读短文", "1. 你好", ""]
        #expect(OCRTextNormalizer.normalize(lines: raw) == "第一题：阅读短文\n1. 你好")
    }

    @Test("全部空白时返回空字符串")
    func returnsEmptyForBlankInput() {
        #expect(OCRTextNormalizer.normalize(lines: ["", "  ", "\t"]).isEmpty)
    }
}
