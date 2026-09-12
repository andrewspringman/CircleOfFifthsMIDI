import CoreMIDI
import Foundation

// MARK: - MIDI Manager Protocol
protocol MIDIManagerDelegate: AnyObject {
    func midiNotesChanged(_ notes: Set<Int>)
}

// MARK: - MIDI Manager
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

        // Safely parse MIDI message with defensive checks
        guard length >= 1 else { return }

        let status = data.0

        // Ignore system messages (0xF0+)
        if (status & 0x80) == 0 {
            // Not a valid MIDI status byte, skip
            return
        }

        // Channel voice messages (0x80-0xEF)
        if (status & 0xF0) < 0xF0 {
            // Note On (0x90-0x9F) and Note Off (0x80-0x8F)
            guard length >= 3 else { return }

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
            // Control Change (0xB0-0xBF) - ignore
            // Program Change (0xC0-0xCF) - ignore
            // Channel Pressure (0xD0-0xDF) - ignore
            // Pitch Bend (0xE0-0xEF) - ignore
        }
        // System messages - ignore (0xF0+)
        // This includes System Exclusive, Timing Clock, etc.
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
