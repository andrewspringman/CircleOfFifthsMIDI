import SwiftUI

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

#Preview {
    ContentView()
}
