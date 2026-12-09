import Foundation
import S5Kit

// `KontrolS5 mapping <file>` writes the Djay mapping; `KontrolS5 monitor`
// prints the S5's controls as they change (quit the app first);
// `KontrolS5 editor-picture <file.png> [shift]` draws the mapping editor's S5.
// With no arguments it runs as the menu bar app.
let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "mapping":
    guard arguments.count == 2 else {
        print("usage: KontrolS5 mapping <file.djayMidiMapping>")
        exit(2)
    }
    do {
        try DjayMapping.data().write(to: URL(fileURLWithPath: arguments[1]), options: .withoutOverwriting)
        print("Wrote \(arguments[1])")
    } catch {
        print("\(error.localizedDescription)")
        exit(1)
    }
case "monitor":
    Monitor.run()
case "editor-picture":
    guard arguments.count >= 2 else {
        print("usage: KontrolS5 editor-picture <file.png> [shift]")
        exit(2)
    }
    MainActor.assumeIsolated { MappingWindow.writePicture(to: URL(fileURLWithPath: arguments[1]), shift: arguments.count > 2) }
default:
    KontrolS5App.main()
}

@MainActor
enum Monitor {
    static func run() {
        let hid = HIDController()
        var decoder = InputDecoder()
        hid.onConnect = { print($0 ? "S5 connected" : "S5 disconnected") }
        hid.onReport = { report in
            for event in decoder.decode(report) {
                switch event {
                case let .button(name, pressed): print("button  \(name.padding(toLength: 28, withPad: " ", startingAt: 0)) \(pressed ? "down" : "up")")
                case let .touch(name, touched): print("touch   \(name.padding(toLength: 28, withPad: " ", startingAt: 0)) \(touched)")
                case let .encoder(name, delta): print("encoder \(name.padding(toLength: 28, withPad: " ", startingAt: 0)) \(delta > 0 ? "+" : "")\(delta)")
                case let .value(name, v): print("value   \(name.padding(toLength: 28, withPad: " ", startingAt: 0)) \(String(format: "%.3f", v))")
                }
            }
        }
        hid.start()
        setvbuf(stdout, nil, _IOLBF, 0)
        RunLoop.main.run()
    }
}
