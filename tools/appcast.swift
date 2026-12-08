// The Sparkle update feed for one release, and its notes from CHANGELOG.md.
// tools/release.sh runs it; tools/test-appcast.sh checks it against the
// published 1.2 feed (tools/golden/appcast-1.2.xml).
//
//   swift tools/appcast.swift notes --changelog CHANGELOG.md --version 1.2
//       prints the version's notes (Markdown), for the GitHub release
//   swift tools/appcast.swift feed --changelog CHANGELOG.md --version 1.2 \
//       --build 202612080349 --signature 'sparkle:edSignature="…" length="…"' \
//       --repo hammadmo/Cubby [--date "Tue, 08 Dec 2026 01:50:35 +0000"] --out appcast.xml
//       writes the feed: one item, notes as HTML, the download URL, the signature
import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("appcast: \(message)\n".utf8))
    exit(1)
}

// Arguments: a command, then --name value pairs.
var args = Array(CommandLine.arguments.dropFirst())
guard let command = args.first, ["notes", "feed"].contains(command) else { fail("usage: appcast.swift notes|feed --option value …") }
args.removeFirst()
var options: [String: String] = [:]
while args.count >= 2, args[0].hasPrefix("--") {
    options[String(args[0].dropFirst(2))] = args[1]
    args.removeFirst(2)
}
func option(_ name: String) -> String {
    guard let value = options[name], !value.isEmpty else { fail("missing --\(name)") }
    return value
}

/// The lines under "## <version>" up to the next "## ", without blank lines at the start or end.
func notes(changelog path: String, version: String) -> String {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { fail("can't read \(path)") }
    var lines: [String] = []
    var inside = false
    for line in text.components(separatedBy: "\n") {
        if line.hasPrefix("## ") {
            if inside { break }
            let rest = line.dropFirst(3)
            inside = rest == version || rest.hasPrefix(version + " ") || rest.hasPrefix(version + "(")
            continue
        }
        if inside { lines.append(line) }
    }
    while lines.first?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeFirst() }
    while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
    guard !lines.isEmpty else { fail("CHANGELOG.md has no \"## \(version)\" section") }
    return lines.joined(separator: "\n")
}

func escape(_ text: String) -> String {
    text.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;")
        .replacingOccurrences(of: "\"", with: "&quot;")
        .replacingOccurrences(of: "'", with: "&#x27;")
}

/// Markdown notes as the small HTML Sparkle shows: paragraphs, one list, `code`, **bold**.
func html(_ markdown: String) -> String {
    var out: [String] = []
    var inList = false
    for line in markdown.components(separatedBy: "\n") {
        var text = escape(line.trimmingCharacters(in: .whitespaces))
        text = text.replacingOccurrences(of: "`([^`]+)`", with: "<code>$1</code>", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\*\\*([^*]+)\\*\\*", with: "<b>$1</b>", options: .regularExpression)
        if line.hasPrefix("- ") {
            if !inList { out.append("<ul>"); inList = true }
            out.append("<li>" + text.dropFirst(2) + "</li>")
        } else {
            if inList { out.append("</ul>"); inList = false }
            if !text.isEmpty { out.append("<p>" + text + "</p>") }
        }
    }
    if inList { out.append("</ul>") }
    return out.joined(separator: "\n")
}

let version = option("version")
let releaseNotes = notes(changelog: option("changelog"), version: version)

if command == "notes" {
    print(releaseNotes)
    exit(0)
}

let build = option("build")
guard build.allSatisfy(\.isNumber) else { fail("--build must be a number, got \(build)") }
let signature = option("signature")
guard signature.contains("sparkle:edSignature=\""), signature.contains("length=\"") else { fail("--signature isn't sign_update's output") }
let repo = option("repo")
let date: String = options["date"] ?? {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss '+0000'"
    return formatter.string(from: Date())
}()

let feed = """
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Cubby</title>
    <link>https://github.com/\(repo)</link>
    <description>Cubby updates</description>
    <item>
      <title>Cubby \(version)</title>
      <pubDate>\(date)</pubDate>
      <sparkle:version>\(build)</sparkle:version>
      <sparkle:shortVersionString>\(version)</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion>
      <description><![CDATA[
\(html(releaseNotes))
      ]]></description>
      <enclosure url="https://github.com/\(repo)/releases/download/v\(version)/Cubby.zip" \(signature) type="application/octet-stream"/>
    </item>
  </channel>
</rss>

"""
let out = option("out")
do {
    try feed.write(toFile: out, atomically: true, encoding: .utf8)
} catch {
    fail("can't write \(out): \(error.localizedDescription)")
}
// It must be well-formed XML before anyone downloads it.
do {
    _ = try XMLDocument(contentsOf: URL(fileURLWithPath: out))
} catch {
    fail("\(out) isn't valid XML: \(error.localizedDescription)")
}
