import Foundation

// Use raw samples so a rounded duration can never admit a 10-second recording.
for (frames, expected) in [(-1, false), (0, false), (1, true), (159_999, true),
                            (160_000, false), (160_001, false), (560_000, false)] {
    precondition(Short10.accepts(frames) == expected, "Unexpected route for \(frames) frames")
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let encoder = Short10.directory(in: folder).appendingPathComponent(Short10.encoder)
precondition(!Short10.installed(in: folder))
try FileManager.default.createDirectory(at: encoder, withIntermediateDirectories: true)
precondition(Short10.installed(in: folder))
if CommandLine.arguments.count == 3 {
    let source = URL(fileURLWithPath: CommandLine.arguments[2])
    let copy = folder.appendingPathComponent("weight.bin")
    try FileManager.default.copyItem(at: source, to: copy)
    try Short10.shortenTables(in: copy)
}
print("Short10 routing and cache checks passed")
