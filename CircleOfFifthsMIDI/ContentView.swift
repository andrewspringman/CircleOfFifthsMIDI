import SwiftUI
import CoreMIDI

struct ContentView: View {
    var body: some View {
        CircleOfFifthsViewWrapper()
            .frame(minWidth: 600, minHeight: 600)
    }
}

// This wraps our AppKit view so it can be used in SwiftUI
struct CircleOfFifthsViewWrapper: NSViewRepresentable {
    @StateObject private var midiManager = MIDIManager()
    
    func makeNSView(context: Context) -> CircleOfFifthsView {
        let view = CircleOfFifthsView()
        midiManager.delegate = view
        midiManager.setupMIDI()
        return view
    }
    
    func updateNSView(_ nsView: CircleOfFifthsView, context: Context) {
        // SwiftUI calls this when the view needs updates
    }
}

// MARK: - MIDI Manager
protocol MIDIManagerDelegate: AnyObject {
    func midiNotesChanged(_ notes: Set<Int>)
}

class MIDIManager: ObservableObject {
    private var midiClient: MIDIClientRef = 0
    private var inputPort: MIDIPortRef = 0
    private var activeNotes: Set<Int> = []
    
    weak var delegate: MIDIManagerDelegate?
    
    func setupMIDI() {
        print("Setting up MIDI...")
        var status = MIDIClientCreate("CircleOfFifthsClient" as CFString, nil, nil, &midiClient)
        guard status == noErr else {
            print("Error creating MIDI client: \(status)")
            return
        }
        
        // Create input port
        status = MIDIInputPortCreate(
            midiClient,
            "CircleOfFifthsInput" as CFString,
            { (packetList, refCon, connRefCon) in
                let midiManager = Unmanaged<MIDIManager>.fromOpaque(refCon!).takeUnretainedValue()
                midiManager.handleMIDIPacketList(packetList)
            },
            Unmanaged.passUnretained(self).toOpaque(),
            &inputPort
        )
        
        guard status == noErr else {
            print("Error creating input port: \(status)")
            return
        }
        
        // Connect to all available MIDI sources
        let sourceCount = MIDIGetNumberOfSources()
        for i in 0..<sourceCount {
            let source = MIDIGetSource(i)
            MIDIPortConnectSource(inputPort, source, nil)
        }
        
        print("MIDI setup complete. Connected to \(sourceCount) sources.")
    }
    
    private func handleMIDIPacketList(_ packetList: UnsafePointer<MIDIPacketList>) {
        let packets = packetList.pointee
        var packet = packets.packet
        
        for _ in 0..<packets.numPackets {
            handleMIDIPacket(&packet)
            packet = MIDIPacketNext(&packet).pointee
        }
    }
    
    private func handleMIDIPacket(_ packet: UnsafePointer<MIDIPacket>) {
        let data = packet.pointee.data
        let length = packet.pointee.length
        
        guard length >= 3 else { return }
        
        let status = data.0
        let note = Int(data.1)
        let velocity = data.2
        
        // Note On (status 0x90-0x9F) with velocity > 0
        if (status & 0xF0) == 0x90 && velocity > 0 {
            let noteClass = note % 12  // Remove octave information
            activeNotes.insert(noteClass)
            notifyDelegate()
        }
        // Note Off (status 0x80-0x8F) or Note On with velocity 0
        else if (status & 0xF0) == 0x80 || ((status & 0xF0) == 0x90 && velocity == 0) {
            let noteClass = note % 12
            activeNotes.remove(noteClass)
            notifyDelegate()
        }
    }
    
    private func notifyDelegate() {
        DispatchQueue.main.async {
            self.delegate?.midiNotesChanged(self.activeNotes)
        }
    }
    
    deinit {
        if inputPort != 0 {
            MIDIPortDispose(inputPort)
        }
        if midiClient != 0 {
            MIDIClientDispose(midiClient)
        }
    }
}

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
        print("CircleOfFifthsView initialized")
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        self.wantsLayer = true
    }
    
    // MARK: - MIDI Delegate
    func midiNotesChanged(_ notes: Set<Int>) {
        print("MIDI notes changed: \(notes)")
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
    
    private func drawReflectionAxis(context: CGContext, centerX: CGFloat, centerY: CGFloat, radius: CGFloat) {
        // Axis between midpoints of C-G and F#-Db
        // C is at 0°, G at 30°, so midpoint at 15°
        // F# is at 180°, Db at 210°, so midpoint at 195°
        let angle1 = 15.0 * .pi / 180.0  // 15 degrees
        let angle2 = 195.0 * .pi / 180.0 // 195 degrees
        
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
        }
    }
    
    private func getPointOnCircle(angle: Double, radius: CGFloat, centerX: CGFloat, centerY: CGFloat) -> CGPoint {
        // Convert from "12 o'clock = 0, clockwise" to standard math coordinates
        let mathAngle = (.pi / 2) - angle
        return CGPoint(
            x: centerX + radius * CGFloat(cos(mathAngle)),
            y: centerY + radius * CGFloat(sin(mathAngle))
        )
    }
}

#Preview {
    ContentView()
}
