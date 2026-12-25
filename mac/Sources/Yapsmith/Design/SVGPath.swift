import CoreGraphics

extension CGPath {
    /// A path from SVG path data, so the drawings use the design's own numbers. Knows M, L, H, V, C, S and Z in absolute
    /// form, and c and s in relative form: what those drawings use.
    static func svg(_ data: String) -> CGPath {
        let path = CGMutablePath()
        var command: Character = "M"
        var numbers: [CGFloat] = []
        var point = CGPoint.zero, control = CGPoint.zero // control: the last curve's second one, which S mirrors

        func curve(_ first: CGPoint, _ second: CGPoint, _ end: CGPoint) {
            path.addCurve(to: end, control1: first, control2: second)
            (point, control) = (end, second)
        }
        func line(_ end: CGPoint) {
            path.addLine(to: end)
            (point, control) = (end, end)
        }
        func finish() {
            let size = switch command {
            case "C", "c": 6
            case "S", "s": 4
            case "H", "V": 1
            default: 2
            }
            for start in stride(from: 0, to: numbers.count - size + 1, by: size) {
                let n = Array(numbers[start..<start + size])
                let origin = command.isLowercase ? point : .zero
                func at(_ index: Int) -> CGPoint { CGPoint(x: origin.x + n[index], y: origin.y + n[index + 1]) }
                switch command {
                case "M": path.move(to: at(0)); (point, control) = (at(0), at(0))
                case "L": line(at(0))
                case "H": line(CGPoint(x: n[0], y: point.y))
                case "V": line(CGPoint(x: point.x, y: n[0]))
                case "C", "c": curve(at(0), at(2), at(4))
                case "S", "s": curve(CGPoint(x: 2 * point.x - control.x, y: 2 * point.y - control.y), at(0), at(2))
                default: assertionFailure("SVG command \(command)")
                }
            }
            numbers = []
        }

        for match in data.matches(of: #/[A-Za-z]|-?\d*\.?\d+/#) {
            if let number = Double(String(match.output)) {
                numbers.append(CGFloat(number))
            } else {
                finish()
                command = match.output.first ?? "M"
                if command == "Z" || command == "z" { path.closeSubpath() }
            }
        }
        finish()
        return path
    }
}
