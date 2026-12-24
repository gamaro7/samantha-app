import SamanthaCore
import Testing

@testable import SamanthaRemote

@Suite struct PhoneSettingTests {
    @Test func aSettingTakesOnlyAValueItOffers() {
        let chimes = PhoneSetting(.general, "Chimes", .toggle, value: "On")
        #expect(chimes.takes("Off") && !chimes.takes("On") && !chimes.takes("Maybe"))
        let asks = PhoneSetting(.control, "Ask before", .choice, value: "Risky actions", options: ["Risky actions", "Every action"])
        #expect(asks.takes("Every action") && !asks.takes("Some actions"))
        let profile = PhoneSetting(.profiles, "Character", .profile, value: "Samantha", options: ["Samantha", "Jarvis", "Alfred"])
        #expect(profile.takes("Jarvis") && !profile.takes("Friday"))
        let unseen = PhoneSetting(.control, "Apps she never looks at", .list, value: "", options: ["Safari"], action: "Remove")
        #expect(unseen.takes("Safari") && !unseen.takes("Mail"))
        let calls = PhoneSetting(.profiles, "Calls you", .text, value: "Tony", group: "Jarvis")
        #expect(calls.id == "Characters/Jarvis/Calls you" && calls.takes("The “boss”") && calls.takes("") && !calls.takes(String(repeating: "a", count: 2_001)))
    }

    @Test func aSettingThatIsOffOrOnlyAtTheMacTakesNothing() {
        #expect(!PhoneSetting(.general, "Version", .info, value: "1.6.0").takes("1.7.0"))
        #expect(!PhoneSetting(.voice, "Microphone", .choice, value: "MacBook Pro Microphone", options: ["MacBook Pro Microphone", "AirPods"], isAtMacOnly: true).takes("AirPods"))
        #expect(!PhoneSetting(.general, "Size", .choice, value: "Large", options: ["Small", "Large"], until: "Menu bar only is off").takes("Small"))
    }

    @Test func theMacSendsEverySettingAndHearsAChange() {
        let settings = [PhoneSetting(.general, "Chimes", .toggle, value: "On")]
        var message = PhoneMessage(.settings)
        message.settings = settings
        #expect(message.settings?.first?.id == "General/Chimes")
        var visits = Visits(signIn: SignIn(origin: "https://example.github.io", site: "example.github.io"), version: "1.6.0", mac: "MacBook Pro")
        #expect(visits.heard("1", #"{"type":"setting","name":"General/Chimes","text":"Off"}"#) == [.close("1")], "Only a signed-in device changes a setting")
    }
}
