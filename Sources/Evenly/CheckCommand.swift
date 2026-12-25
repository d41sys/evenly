import Foundation
import ImageIO
import EvenlyCore

/// `Evenly check [--scale 2] [--all] [--json] picture.png …`: the same check on saved pictures. Ends
/// with 1 when a picture has a fault, so a script can stop on it.
struct CheckCommand {
    private var scale = 2.0
    private var showsSuspects = false
    private var isJSON = false
    private var paths: [String] = []

    init(_ arguments: some Sequence<String>) {
        var rest = arguments.makeIterator()
        while let argument = rest.next() {
            switch argument {
            case "--scale": scale = rest.next().flatMap(Double.init) ?? 0
            case "--all": showsSuspects = true
            case "--json": isJSON = true
            default: paths.append(argument)
            }
        }
    }

    func run() -> Int32 {
        guard !paths.isEmpty, scale > 0 else {
            FileHandle.standardError.write(Data("Usage: Evenly check [--scale 2] [--all] [--json] picture.png …\n".utf8))
            return 2
        }
        var status: Int32 = 0
        var pictures: [ScanFile.Picture] = []
        for path in paths {
            guard let source = CGImageSourceCreateWithURL(URL(filePath: path) as CFURL, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else {
                FileHandle.standardError.write(Data("Cannot read \(path)\n".utf8))
                status = 2
                continue
            }
            let findings = Checker.check(image, scale: scale).filter { $0.isCertain || showsSuspects }
            if findings.contains(where: \.isCertain) { status = max(status, 1) }
            if isJSON {
                pictures.append(ScanFile.Picture(picture: path, findings: findings))
            } else {
                for finding in findings {
                    let kind = finding.isCertain ? "uneven" : "suspect"
                    print("\(path): \(kind): \(finding.place): \(finding.measured). \(finding.advice)")
                }
            }
        }
        if isJSON {
            guard let data = try? ScanFile(pictures: pictures).encoded() else { return 2 }
            FileHandle.standardOutput.write(data + Data("\n".utf8))
        }
        return status
    }
}
