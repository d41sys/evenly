/// The areas of one colour in a picture.
struct Regions {
    struct Area {
        var minX: Int, minY: Int, maxX: Int, maxY: Int
    }

    /// The area of each pixel, as an index into `areas`.
    let labels: [Int32]
    let areas: [Area]
    /// How far a colour may be from the one next to it, or from the first, and still be of the same area.
    let tolerance: Int

    /// Neighbouring pixels belong together when their colours differ by no more than `tolerance`, so
    /// a gradient or a soft shadow is one area and an edge splits two.
    init(_ map: Bitmap, tolerance: Int) {
        let width = map.width, height = map.height
        var labels = [Int32](repeating: 0, count: width * height)
        var parent: [Int32] = []
        parent.reserveCapacity(width * height / 8)

        func root(_ of: Int32, _ parent: inout [Int32]) -> Int32 {
            var node = of
            while parent[Int(node)] != node {
                parent[Int(node)] = parent[Int(parent[Int(node)])]
                node = parent[Int(node)]
            }
            return node
        }

        map.pixels.withUnsafeBufferPointer { pixels in
            labels.withUnsafeMutableBufferPointer { labels in
                for y in 0..<height {
                    let row = y * width
                    var lastAbove: Int32 = -1, lastHere: Int32 = -1
                    for x in 0..<width {
                        let at = row + x
                        if x > 0, distance(pixels[at], pixels[at - 1]) <= tolerance {
                            labels[at] = labels[at - 1]
                        } else {
                            labels[at] = Int32(parent.count)
                            parent.append(Int32(parent.count))
                        }
                        guard y > 0, distance(pixels[at], pixels[at - width]) <= tolerance else { continue }
                        let here = labels[at], above = labels[at - width]
                        if here == lastHere, above == lastAbove { continue }
                        lastHere = here
                        lastAbove = above
                        let a = root(here, &parent), b = root(above, &parent)
                        if a != b { parent[Int(max(a, b))] = min(a, b) }
                    }
                }
            }
        }

        var index = [Int32](repeating: -1, count: parent.count)
        var areas: [Area] = []
        for y in 0..<height {
            for x in 0..<width {
                let at = y * width + x
                let top = Int(root(labels[at], &parent))
                if index[top] < 0 {
                    index[top] = Int32(areas.count)
                    areas.append(Area(minX: x, minY: y, maxX: x, maxY: y))
                }
                let label = index[top]
                labels[at] = label
                areas[Int(label)].minX = min(areas[Int(label)].minX, x)
                areas[Int(label)].maxX = max(areas[Int(label)].maxX, x)
                areas[Int(label)].maxY = y
            }
        }
        self.labels = labels
        self.areas = areas
        self.tolerance = tolerance
    }

    /// An area is what lies within `reach` of the colour it was started from, the commonest colour of
    /// the picture first. A surface with noise in it stays whole, and the blended pixels at its
    /// corners do not lead out of it, one small step after the other.
    init(_ map: Bitmap, reach: Int) {
        let width = map.width, height = map.height, pixels = map.pixels
        var number: [UInt32: Int] = [:]
        var colours: [(value: UInt32, count: Int)] = []
        var last = 0
        let colourOf = pixels.map { pixel -> Int32 in
            // Most pixels have the colour of the one before, which saves looking it up.
            if colours.isEmpty || colours[last].value != pixel {
                last = number[pixel] ?? colours.count
                if last == colours.count {
                    number[pixel] = last
                    colours.append((pixel, 0))
                }
            }
            colours[last].count += 1
            return Int32(last)
        }
        // Where the pixels of each colour are, one colour after the other.
        var starts = [0]
        for colour in colours { starts.append(starts.last! + colour.count) }
        var next = starts
        var places = [Int32](repeating: 0, count: pixels.count)
        for (at, colour) in colourOf.enumerated() {
            places[next[Int(colour)]] = Int32(at)
            next[Int(colour)] += 1
        }

        var labels = [Int32](repeating: -1, count: pixels.count)
        var areas: [Area] = []
        var open: [Int32] = []
        // Colours as common as each other keep their order, so a picture always gives one answer.
        for index in colours.indices.sorted(by: { (colours[$1].count, $0) < (colours[$0].count, $1) }) {
            let seed = colours[index].value
            for from in places[starts[index]..<starts[index + 1]] where labels[Int(from)] < 0 {
                let label = Int32(areas.count)
                var area = Area(minX: width, minY: height, maxX: 0, maxY: 0)
                func take(_ at: Int) {
                    guard labels[at] < 0, distance(pixels[at], seed) <= reach else { return }
                    labels[at] = label
                    open.append(Int32(at))
                }
                take(Int(from))
                while let last = open.popLast() {
                    let at = Int(last), (y, x) = at.quotientAndRemainder(dividingBy: width)
                    area.minX = min(area.minX, x)
                    area.minY = min(area.minY, y)
                    area.maxX = max(area.maxX, x)
                    area.maxY = max(area.maxY, y)
                    if x > 0 { take(at - 1) }
                    if x + 1 < width { take(at + 1) }
                    if y > 0 { take(at - width) }
                    if y + 1 < height { take(at + width) }
                }
                areas.append(area)
            }
        }
        self.labels = labels
        self.areas = areas
        tolerance = reach
    }

    struct Hole {
        var area: Area
        /// How far each row starts in from the left and from the right.
        var left: [Int], right: [Int]
    }

    /// What an area goes all the way around, whatever is in it, when it is no smaller than `least`.
    func holes(in label: Int, width: Int, least: Int) -> [Hole] {
        struct Run { var y: Int, from: Int, to: Int }
        let area = areas[label]
        var runs: [Run] = [], parent: [Int] = []
        func root(_ of: Int) -> Int {
            var node = of
            while parent[node] != node { parent[node] = parent[parent[node]]; node = parent[node] }
            return node
        }
        // The first is everything outside the area.
        runs.append(Run(y: -1, from: 0, to: 0))
        parent.append(0)
        var above = 0..<0
        labels.withUnsafeBufferPointer { labels in
            for y in area.minY...area.maxY {
                let row = y * width, first = runs.count
                var x = area.minX, next = above.lowerBound
                while x <= area.maxX {
                    guard labels[row + x] != label else { x += 1; continue }
                    let from = x
                    while x <= area.maxX, labels[row + x] != label { x += 1 }
                    let run = runs.count
                    runs.append(Run(y: y, from: from, to: x - 1))
                    parent.append(run)
                    func join(_ other: Int) {
                        let a = root(run), b = root(other)
                        if a != b { parent[max(a, b)] = min(a, b) }
                    }
                    if y == area.minY || y == area.maxY || from == area.minX || x > area.maxX { join(0) }
                    // Pixels that touch at a corner belong together, as those of the area do not.
                    while next < above.upperBound, runs[next].to < from - 1 { next += 1 }
                    var other = next
                    while other < above.upperBound, runs[other].from <= x { join(other); other += 1 }
                }
                above = first..<runs.count
            }
        }
        // Which of the holes each run is a part of, by its root.
        var number = [Int32](repeating: -1, count: runs.count)
        var bounds: [Area] = []
        for run in runs.indices.dropFirst() {
            let root = root(run), at = runs[run]
            guard root != 0 else { continue }
            if number[root] < 0 {
                number[root] = Int32(bounds.count)
                bounds.append(Area(minX: at.from, minY: at.y, maxX: at.to, maxY: at.y))
            }
            let hole = Int(number[root])
            bounds[hole].minX = min(bounds[hole].minX, at.from)
            bounds[hole].maxX = max(bounds[hole].maxX, at.to)
            bounds[hole].maxY = at.y
        }
        var holes: [Hole] = [], place = [Int](repeating: -1, count: bounds.count)
        for (index, area) in bounds.enumerated() where area.maxX - area.minX + 1 >= least && area.maxY - area.minY + 1 >= least {
            place[index] = holes.count
            let none = [Int](repeating: area.maxX - area.minX + 1, count: area.maxY - area.minY + 1)
            holes.append(Hole(area: area, left: none, right: none))
        }
        guard !holes.isEmpty else { return [] }
        for run in runs.indices.dropFirst() {
            let root = root(run), at = runs[run]
            guard root != 0, place[Int(number[root])] >= 0 else { continue }
            let hole = place[Int(number[root])], area = holes[hole].area, row = at.y - area.minY
            holes[hole].left[row] = min(holes[hole].left[row], at.from - area.minX)
            holes[hole].right[row] = min(holes[hole].right[row], area.maxX - at.to)
        }
        return holes
    }
}
