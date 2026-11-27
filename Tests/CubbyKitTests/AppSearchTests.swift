import Testing
@testable import CubbyKit

private let names = ["Tailscale", "Proton VPN", "Proton Drive", "Clipboard History", "Cloud Drive", "Café Timer"]

private func search(_ query: String) -> [String] { AppSearch.rank(names, query: query) { $0 } }

@Test func emptyQueryKeepsTheBarOrder() {
    #expect(search("") == names)
    #expect(search("   ") == names)
}

@Test func wordStartsMatchIgnoringCase() {
    #expect(search("vpn") == ["Proton VPN"])
    #expect(search("TAIL") == ["Tailscale"])
}

@Test func initialsMatch() {
    #expect(search("pd") == ["Proton Drive"])
}

@Test func nameStartBeatsLaterWordsAndKeepsOrder() {
    #expect(search("cl") == ["Clipboard History", "Cloud Drive"])
    #expect(search("drive") == ["Proton Drive", "Cloud Drive"])
}

@Test func accentsAreIgnored() {
    #expect(search("cafe") == ["Café Timer"])
}

@Test func anywhereMatchesComeLast() {
    #expect(search("scale") == ["Tailscale"])
    #expect(search("xyz").isEmpty)
}
