# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

A macOS SwiftUI app that visualizes incoming MIDI notes on a Circle of Fifths diagram. It listens to all connected CoreMIDI sources, tracks which pitch classes are currently held down, and draws them on a circle, including the convex polygon connecting active notes (useful for visualizing chord shapes and the negative-harmony reflection axis).

## Build & Run

This is an Xcode project (no SPM/CocoaPods). Open and run via Xcode:

```bash
open CircleOfFifthsMIDI.xcodeproj
```

Or build/run from the command line:

```bash
xcodebuild -project CircleOfFifthsMIDI.xcodeproj -scheme CircleOfFifthsMIDI build
xcodebuild -project CircleOfFifthsMIDI.xcodeproj -scheme CircleOfFifthsMIDI -destination 'platform=macOS' build
```

There are no test targets, lint configs, or package manifests in this repo currently.

- Target: macOS (SDKROOT = macosx, deployment target 15.2)
- Swift version: 5.0
- Sandboxed app (`CircleOfFifthsMIDI.entitlements`) — app sandbox is enabled, with read-only user-selected file access. Note: receiving CoreMIDI input from external sources generally requires the `com.apple.security.device.midi` (or similar) entitlement / a sandbox exception; if MIDI stops working after a rebuild, check entitlements first.

## Architecture

Everything lives in [ContentView.swift](CircleOfFifthsMIDI/ContentView.swift) (~315 lines), structured as three pieces wired together via a delegate pattern:

1. **`MIDIManager`** (`ObservableObject`) — owns the CoreMIDI client/input port. `setupMIDI()` creates a `MIDIClientRef`/`MIDIPortRef`, connects to every available `MIDIGetSource`, and parses raw `MIDIPacketList`s in the C callback (bridged via `Unmanaged<MIDIManager>.fromOpaque`). Note On/Off messages are reduced to pitch classes (`note % 12`, octave-independent) and tracked in `activeNotes: Set<Int>`. Changes are dispatched to the delegate on the main queue via `MIDIManagerDelegate.midiNotesChanged`.

2. **`CircleOfFifthsView`** (`NSView`, conforms to `MIDIManagerDelegate`) — an AppKit view that does all custom drawing in `draw(_:)` using Core Graphics (`CGContext`). Key concepts:
   - `circleNotes`: pitch classes (0=C ... 11=F) ordered around the circle of fifths (C, G, D, A, E, B, F#, Db, Ab, Eb, Bb, F), paired with `noteNames` for labels.
   - `getPointOnCircle(angle:radius:...)` converts a "12 o'clock = 0, clockwise" angle into Cartesian coordinates for placement around the circle.
   - `drawReflectionAxis` draws the dashed negative-harmony axis (between the C–G and F#–Db midpoints, i.e. 15°/195°).
   - `drawChordPolygon` draws a filled polygon connecting all currently active notes (sorted by angle) when 2+ notes are active — visualizes chord shape/symmetry.
   - `drawNotes` renders each of the 12 note positions, highlighting active ones (larger circle, filled blue, white label).

3. **`CircleOfFifthsViewWrapper`** (`NSViewRepresentable`) — bridges the AppKit `CircleOfFifthsView` into SwiftUI, owns the `MIDIManager` as a `@StateObject`, and wires the manager's delegate to the view in `makeNSView`.

`ContentView` is a thin SwiftUI wrapper that just sizes the bridged view (min 600x600).

## Working in this codebase

- All drawing math (angles, radii, point placement) is in `CircleOfFifthsView` — when adjusting visuals (e.g. adding new overlays, changing note ordering, or highlighting styles), follow the existing `getPointOnCircle` + `circleNotes` index convention rather than introducing a new coordinate scheme.
- MIDI parsing assumes 3-byte channel-voice messages (status, note, velocity) and ignores everything else (e.g. running status, SysEx, CCs). Extending MIDI handling should stay inside `MIDIManager.handleMIDIPacket`.
- State flows one-way: `MIDIManager` → delegate callback → `CircleOfFifthsView.activeNotes` → `needsDisplay = true` → `draw(_:)`. There is no SwiftUI `@State`/`@Published` plumbing for note data; the AppKit view manages its own redraw.
