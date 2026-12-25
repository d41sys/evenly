import CoreGraphics
import EvenlyCore

/// What was found in an app's front window and the popups over it.
nonisolated struct Scan: Sendable {
    let shots: [WindowShot]
    private(set) var certain: [Issue]
    private(set) var suspected: [Issue]
    /// How many boxes were looked at.
    let boxCount: Int

    @concurrent
    init(_ shots: [WindowShot]) async {
        var marks: [Mark] = [], boxCount = 0
        for (index, shot) in shots.enumerated() {
            guard let map = Bitmap(shot.image, scale: shot.scale) else { continue }
            let checker = Checker(map)
            boxCount += checker.boxCount
            for finding in checker.findings() {
                let onScreen = finding.inner.offsetBy(dx: shot.frame.minX, dy: shot.frame.minY)
                let isCovered = shots[..<index].contains { $0.frame.contains(onScreen) }
                if !isCovered { marks.append(Mark(window: shot.id, finding: finding)) }
            }
        }
        self.shots = shots
        self.boxCount = boxCount
        certain = Issue.grouped(marks.filter(\.finding.isCertain))
        suspected = Issue.grouped(marks.filter { !$0.finding.isCertain }, from: certain.count + 1)
    }

    /// The same scan with the words of each box, which take longer to read than the boxes to find.
    func withText() async -> Scan {
        var readers: [CGWindowID: TextReader] = [:]
        for shot in shots where (certain + suspected).contains(where: { $0.marks.contains { $0.window == shot.id } }) {
            readers[shot.id] = await TextReader(shot)
        }
        var scan = self
        for index in scan.certain.indices { scan.certain[index].read(readers) }
        for index in scan.suspected.indices { scan.suspected[index].read(readers) }
        return scan
    }
}
