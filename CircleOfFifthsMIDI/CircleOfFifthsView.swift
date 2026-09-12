import AppKit

// MARK: - Circle of Fifths View
class CircleOfFifthsView: NSView, MIDIManagerDelegate {
    private var activeNotes: Set<Int> = []

    // Circle of Fifths note mapping (0 = C, 1 = C#/Db, etc.)
    private let circleNotes = [
        0,  // C
        7,  // G
        2,  // D
        9,  // A
        4,  // E
        11, // B
        6,  // F#/Gb
        1,  // Db
        8,  // Ab
        3,  // Eb
        10, // Bb
        5   // F
    ]

    private let noteNames = ["C", "G", "D", "A", "E", "B", "F#", "Db", "Ab", "Eb", "Bb", "F"]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        self.wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.wantsLayer = true
    }

    // MARK: - MIDI Delegate
    func midiNotesChanged(_ notes: Set<Int>) {
        activeNotes = notes
        needsDisplay = true
    }

    // MARK: - Drawing
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        guard let context = NSGraphicsContext.current?.cgContext else { return }

        let bounds = self.bounds
        let centerX = bounds.width / 2
        let centerY = bounds.height / 2
        let radius: CGFloat = min(bounds.width, bounds.height) * 0.35
        let noteRadius: CGFloat = radius * 0.9

        // Clear background
        NSColor.controlBackgroundColor.setFill()
        context.fill(bounds)

        // Draw main circle
        context.setStrokeColor(NSColor.separatorColor.cgColor)
        context.setLineWidth(2.0)
        context.strokeEllipse(in: CGRect(
            x: centerX - radius,
            y: centerY - radius,
            width: radius * 2,
            height: radius * 2
        ))

        // Draw reflection axis (negative harmony axis)
        drawReflectionAxis(context: context, centerX: centerX, centerY: centerY, radius: radius)

        // Draw chord polygon if we have active notes
        if activeNotes.count >= 2 {
            drawChordPolygon(context: context, centerX: centerX, centerY: centerY, radius: noteRadius)
        }

        // Draw note markers and labels
        drawNotes(context: context, centerX: centerX, centerY: centerY, radius: noteRadius)
    }

    // MARK: - Drawing Helpers
    private func drawReflectionAxis(context: CGContext, centerX: CGFloat, centerY: CGFloat, radius: CGFloat) {
        // Axis between midpoints of C-G and F#-Db (negative harmony axis)
        let angle1 = 15.0 * .pi / 180.0  // 15 degrees (between C and G)
        let angle2 = 195.0 * .pi / 180.0 // 195 degrees (between F# and Db)

        let point1 = getPointOnCircle(angle: angle1, radius: radius, centerX: centerX, centerY: centerY)
        let point2 = getPointOnCircle(angle: angle2, radius: radius, centerX: centerX, centerY: centerY)

        context.setStrokeColor(NSColor.systemRed.cgColor)
        context.setLineWidth(2.0)
        context.setLineDash(phase: 0, lengths: [5, 5])

        context.move(to: point1)
        context.addLine(to: point2)
        context.strokePath()

        // Reset line dash
        context.setLineDash(phase: 0, lengths: [])
    }

    private func drawChordPolygon(context: CGContext, centerX: CGFloat, centerY: CGFloat, radius: CGFloat) {
        // Get positions of active notes and sort them by angle
        var activePositions: [(angle: Double, point: CGPoint)] = []

        for noteClass in activeNotes {
            if let index = circleNotes.firstIndex(of: noteClass) {
                let angle = Double(index) / Double(circleNotes.count) * 2.0 * .pi
                let point = getPointOnCircle(angle: angle, radius: radius, centerX: centerX, centerY: centerY)
                activePositions.append((angle: angle, point: point))
            }
        }

        // Sort by angle to ensure proper polygon drawing
        activePositions.sort { $0.angle < $1.angle }

        guard activePositions.count >= 2 else { return }

        // Draw polygon
        context.setFillColor(NSColor.systemBlue.withAlphaComponent(0.3).cgColor)
        context.setStrokeColor(NSColor.systemBlue.cgColor)
        context.setLineWidth(3.0)

        context.move(to: activePositions[0].point)
        for i in 1..<activePositions.count {
            context.addLine(to: activePositions[i].point)
        }
        context.closePath()
        context.drawPath(using: .fillStroke)
    }

    private func drawNotes(context: CGContext, centerX: CGFloat, centerY: CGFloat, radius: CGFloat) {
        for (index, noteClass) in circleNotes.enumerated() {
            let angle = Double(index) / Double(circleNotes.count) * 2.0 * .pi
            let point = getPointOnCircle(angle: angle, radius: radius, centerX: centerX, centerY: centerY)

            let isActive = activeNotes.contains(noteClass)

            // Draw note circle
            let circleRadius: CGFloat = isActive ? 20 : 15
            let circleRect = CGRect(
                x: point.x - circleRadius,
                y: point.y - circleRadius,
                width: circleRadius * 2,
                height: circleRadius * 2
            )

            if isActive {
                context.setFillColor(NSColor.systemBlue.cgColor)
                context.setStrokeColor(NSColor.systemBlue.cgColor)
            } else {
                context.setFillColor(NSColor.controlBackgroundColor.cgColor)
                context.setStrokeColor(NSColor.separatorColor.cgColor)
            }

            context.setLineWidth(1.0)
            context.fillEllipse(in: circleRect)
            context.strokeEllipse(in: circleRect)

            // Draw note label
            let noteName = noteNames[index]
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: isActive ? 14 : 12, weight: .semibold),
                .foregroundColor: isActive ? NSColor.white : NSColor.labelColor
            ]

            let attributedString = NSAttributedString(string: noteName, attributes: attributes)
            let stringSize = attributedString.size()

            let stringRect = CGRect(
                x: point.x - stringSize.width / 2,
                y: point.y - stringSize.height / 2,
                width: stringSize.width,
                height: stringSize.height
            )

            attributedString.draw(in: stringRect)

            // Draw additional label for chord education
            if isActive {
                let intervalIndex = circleNotes.firstIndex(of: noteClass) ?? 0
                let intervalLabel = getIntervalName(forIndex: intervalIndex)
                let smallAttributes: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 9, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor
                ]
                let intervalString = NSAttributedString(string: intervalLabel, attributes: smallAttributes)
                let intervalSize = intervalString.size()
                let intervalRect = CGRect(
                    x: point.x - intervalSize.width / 2,
                    y: point.y + stringSize.height / 2 + 5,
                    width: intervalSize.width,
                    height: intervalSize.height
                )
                intervalString.draw(in: intervalRect)
            }
        }
    }

    // MARK: - Coordinate Conversion
    private func getPointOnCircle(angle: Double, radius: CGFloat, centerX: CGFloat, centerY: CGFloat) -> CGPoint {
        // Convert from "12 o'clock = 0, clockwise" to standard math coordinates
        let mathAngle = (.pi / 2) - angle
        return CGPoint(
            x: centerX + radius * CGFloat(cos(mathAngle)),
            y: centerY + radius * CGFloat(sin(mathAngle))
        )
    }

    // MARK: - Music Theory Helpers
    private func getIntervalName(forIndex index: Int) -> String {
        let intervals = ["P1", "P5", "M2", "M6", "M3", "M7", "A4", "m2", "m6", "m3", "m7", "P4"]
        return intervals[index % intervals.count]
    }
}
