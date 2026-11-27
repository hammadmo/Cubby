import Testing
@testable import CubbyKit

@MainActor
@Test func swapActivatesNewBeforeInvalidatingOld() async {
    let fake = FakeVisibility()
    let hider = Hider(backend: fake)
    await hider.apply(["a"])
    await hider.apply(["a", "b"])
    #expect(fake.log == ["activate", "activate", "invalidate"])
    #expect(fake.live == 1)
    #expect(hider.status == .holding(["a", "b"]))
}

@MainActor
@Test func sameListIsNotReactivated() async {
    let fake = FakeVisibility()
    let hider = Hider(backend: fake)
    await hider.apply(["a"])
    await hider.apply(["a"])
    #expect(fake.log == ["activate"])
}

@MainActor
@Test func nilReleases() async {
    let fake = FakeVisibility()
    let hider = Hider(backend: fake)
    await hider.apply(["a"])
    await hider.apply(nil)
    #expect(fake.live == 0)
    #expect(hider.status == .idle)
}

@MainActor
@Test func unavailableHidesNothing() async {
    let fake = FakeVisibility()
    fake.isAvailable = false
    let hider = Hider(backend: fake)
    #expect(await hider.apply(["a"]) == .unavailable)
    #expect(fake.live == 0)
}

@MainActor
@Test func failureHidesNothingAndRetries() async {
    let fake = FakeVisibility()
    let hider = Hider(backend: fake)
    await hider.apply(["a"])
    fake.fails = true
    let status = await hider.apply(["a", "b"])
    #expect(status != .idle)
    #expect(fake.live == 0)
    fake.fails = false
    #expect(await hider.apply(["a", "b"]) == .holding(["a", "b"]))
}

@MainActor
@Test func reassertSwapsInAFreshAssertion() async {
    let fake = FakeVisibility()
    let hider = Hider(backend: fake)
    await hider.apply(["a"])
    await hider.reassert()
    #expect(fake.log == ["activate", "activate", "invalidate"])
    #expect(fake.live == 1)
    #expect(hider.status == .holding(["a"]))
}

@MainActor
@Test func reassertWithNothingHeldDoesNothing() async {
    let fake = FakeVisibility()
    let hider = Hider(backend: fake)
    await hider.reassert()
    #expect(fake.log.isEmpty)
}
