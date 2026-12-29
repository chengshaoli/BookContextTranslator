import XCTest
@testable import BookContextTranslator

final class AppleBooksCleanerTests: XCTestCase {
    func testStripsChineseAppleBooksFooterAndExtractsTitle() {
        let sample = """
        “Self-denial was practiced, and self-respect was earned through hard work.”

        摘录来自
        Beyond Feelings
        Vincent Ryan Ruggiero
        https://books.apple.com/book/id123456
        此材料可能受版权保护。
        """

        let result = AppleBooksCleaner.clean(sample)
        XCTAssertTrue(result.wasAppleBooksExcerpt)
        XCTAssertEqual(result.detectedBookTitle, "Beyond Feelings")
        XCTAssertEqual(result.text, "Self-denial was practiced, and self-respect was earned through hard work.")
    }

    func testStripsEnglishAppleBooksFooterAndExtractsTitle() {
        let sample = """
        “Critical thinking requires us to examine our own assumptions.”

        Excerpt From
        Beyond Feelings: A Guide to Critical Thinking
        Vincent Ryan Ruggiero
        This material may be protected by copyright.
        """

        let result = AppleBooksCleaner.clean(sample)
        XCTAssertTrue(result.wasAppleBooksExcerpt)
        XCTAssertEqual(result.detectedBookTitle, "Beyond Feelings: A Guide to Critical Thinking")
        XCTAssertEqual(result.text, "Critical thinking requires us to examine our own assumptions.")
    }

    func testStripsInlineCitationAndRejoinsHyphenatedLines() {
        let sample = """
        “They were urged to prac-
        tice self-discipline and humil-
        ity.”

        Excerpt From: Vincent Ryan Ruggiero. “Beyond Feelings.” Apple Books.
        """

        let result = AppleBooksCleaner.clean(sample)
        XCTAssertTrue(result.wasAppleBooksExcerpt)
        XCTAssertEqual(result.detectedBookTitle, "Beyond Feelings")
        XCTAssertEqual(result.text, "They were urged to practice self-discipline and humility.")
    }

    func testPreservesOrdinaryQuotedTextWithoutFooter() {
        let sample = "“Work hard,” they were told."
        let result = AppleBooksCleaner.clean(sample)
        XCTAssertFalse(result.wasAppleBooksExcerpt)
        XCTAssertNil(result.detectedBookTitle)
        XCTAssertEqual(result.text, "“Work hard,” they were told.")
    }
}
