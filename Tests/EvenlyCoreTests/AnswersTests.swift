import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import EvenlyCore

/// Real pictures with the right answer for each red mark, in `Pictures/answers.json`. A change of the
/// detector is judged by what it gains and loses here, so an answer is changed only when it was wrong.
struct AnswersTests {
    struct Page: Decodable, CustomTestStringConvertible {
        let picture: String
        let scale: Double
        let marks: [Mark]

        var testDescription: String { picture }
    }

    struct Mark: Decodable, CustomStringConvertible {
        enum Answer: String, Decodable {
            /// Uneven, and to be fixed.
            case fault
            /// Uneven, and meant by whoever drew it.
            case meant
            /// Not uneven. It is here until the detector stops marking it.
            case falseAlarm
        }

        let answer: Answer
        /// Its place and size in the picture, in points.
        let box: [Double]
        let gaps: [String: Double]
        let why: String?

        var description: String {
            let sides = Side.allCases.compactMap { side in gaps[side.rawValue].map { "\(side.rawValue) \($0)" } }
            return "\(answer.rawValue) \(box[2])×\(box[3]) at (\(box[0]), \(box[1])), \(sides.joined(separator: ", "))"
        }

        func fits(_ finding: Finding) -> Bool {
            let place = [finding.inner.minX, finding.inner.minY, finding.inner.width, finding.inner.height]
            return zip(place, box).allSatisfy { abs($0 - $1) <= 1 } && Side.allCases.allSatisfy { side in
                switch (finding.gaps[side], gaps[side.rawValue]) {
                case (nil, nil): true
                case (let gap?, let answer?): abs(gap - answer) <= 0.5
                default: false
                }
            }
        }
    }

    static let folder = Bundle.module.resourceURL!.appending(path: "Pictures")
    static let pages = try! JSONDecoder().decode(
        [Page].self, from: Data(contentsOf: folder.appending(path: "answers.json")))

    @Test(arguments: pages)
    func theRedMarksAreTheKnownOnes(page: Page) throws {
        let source = try #require(CGImageSourceCreateWithURL(Self.folder.appending(path: page.picture) as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var findings = Checker.check(image, scale: page.scale).filter(\.isCertain)
        for mark in page.marks {
            if let found = findings.firstIndex(where: mark.fits) {
                findings.remove(at: found)
            } else if mark.answer == .falseAlarm {
                Issue.record("\(page.picture) no longer has this mark. Remove its answer: \(mark)")
            } else {
                Issue.record("Lost in \(page.picture): \(mark)")
            }
        }
        for finding in findings {
            Issue.record("Marked in \(page.picture) with no answer: \(finding.inner), \(finding.gaps)")
        }
    }

    @Test func everyPictureHasItsAnswers() throws {
        let files = try #require(FileManager.default.enumerator(atPath: Self.folder.path))
            .compactMap { $0 as? String }.filter { $0.hasSuffix(".png") }
        #expect(Set(files) == Set(Self.pages.map(\.picture)))
        let answers = Self.pages.flatMap(\.marks).map(\.answer)
        func count(_ answer: Mark.Answer) -> Int { answers.count { $0 == answer } }
        print("Answers in \(files.count) pictures: \(count(.fault)) faults, \(count(.meant)) meant, "
            + "\(count(.falseAlarm)) false alarms")
    }
}
