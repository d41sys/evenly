import AppKit
import SwiftUI

/// The text an agent is given, with a marked picture of each window beside it.
struct Report {
    let appName: String
    let scan: Scan
    let issues: [Issue]

    func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text(pictures: savePictures()), forType: .string)
    }

    private func text(pictures: [CGWindowID: URL]) -> String {
        var lines = [
            "Fix the uneven gaps in the interface of \(appName).",
            "Gaps are in points, from the outer edge of the inner box to the outer edge of its frame, borders included.",
            "One item may be a component used in many places: fix the component, not each place.",
        ]
        for shot in scan.shots {
            let inWindow = issues.filter { $0.marks.contains { $0.window == shot.id } }
            guard !inWindow.isEmpty else { continue }
            let title = shot.title.isEmpty ? "Window" : "Window “\(shot.title)”"
            lines += ["", "## \(title), \(shot.frame.width.short)×\(shot.frame.height.short)"]
            if let picture = pictures[shot.id] { lines.append("Marked picture: \(picture.path(percentEncoded: false))") }
            lines.append("")
            for issue in inWindow {
                let marks = issue.marks.filter { $0.window == shot.id }
                let doubt = issue.finding.isCertain ? "" : " (suspect, may be on purpose)"
                lines.append("\(issue.id). \(issue.title)\(doubt): \(issue.finding.measured). \(issue.finding.advice).")
                for mark in marks.prefix(5) {
                    let name = mark.text.isEmpty ? "" : "\(mark.text), "
                    lines.append("   - \(name)\(mark.finding.place), inside a box "
                        + "\(mark.finding.outer.width.short)×\(mark.finding.outer.height.short)")
                }
                if marks.count > 5 { lines.append("   - and \(marks.count - 5) more like it") }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func savePictures() -> [CGWindowID: URL] {
        let folder = URL.temporaryDirectory.appending(path: "Evenly")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var pictures: [CGWindowID: URL] = [:]
        for shot in scan.shots where issues.contains(where: { $0.marks.contains { $0.window == shot.id } }) {
            let marked = MarksView(issues: issues, frames: [shot.id: CGRect(origin: .zero, size: shot.frame.size)], hovered: nil)
                .frame(width: shot.frame.width, height: shot.frame.height)
                .background { Image(decorative: shot.image, scale: shot.scale) }
            let renderer = ImageRenderer(content: marked)
            renderer.scale = shot.scale
            guard let image = renderer.cgImage,
                let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { continue }
            let file = folder.appending(path: "evenly-\(Int(Date.now.timeIntervalSince1970))-\(shot.id).png")
            if (try? data.write(to: file)) != nil { pictures[shot.id] = file }
        }
        return pictures
    }
}
