import SamanthaCore
import Testing

@testable import SamanthaRemote

@Suite struct PhoneSettingTests {
    @Test func aChangeOnThePhoneBecomesWordsThatNameIt() {
        let chimes = PhoneSetting(.general, "Chimes", .toggle, value: "On")
        #expect(chimes.request("Off") == "Turn Chimes off in your Settings, General.")
        #expect(chimes.request("On") == nil && chimes.request("Maybe") == nil)
        let asks = PhoneSetting(.control, "Ask before", .choice, value: "Risky actions", options: ["Risky actions", "Every action"])
        #expect(asks.request("Every action") == "Set Ask before to Every action in your Settings, Control.")
        #expect(asks.request("Some actions") == nil)
        let profile = PhoneSetting(.profiles, "Profile in use", .profile, value: "Samantha", options: ["Samantha", "Jarvis", "Alfred"])
        #expect(profile.request("Jarvis") == "Switch to Jarvis.")
        #expect(PhoneSetting(.general, "Version", .info, value: "1.6.0").request("1.7.0") == nil)
        let microphone = PhoneSetting(.voice, "Microphone", .choice, value: "MacBook Pro Microphone", options: ["MacBook Pro Microphone", "AirPods"], isAtMacOnly: true)
        #expect(microphone.request("AirPods") == nil)
        let unseen = PhoneSetting(.control, "Apps she never looks at", .list, value: "", options: ["Safari"], action: "Remove")
        #expect(unseen.request("Safari") == "Remove “Safari” under Apps she never looks at in your Settings, Control.")
        #expect(unseen.request("Mail") == nil)
        #expect(PhoneSetting(.general, "Size", .choice, value: "Large", options: ["Small", "Large"], isDisabled: true).request("Small") == nil)
    }

    @Test func theMacSendsEverySettingAndHearsAChange() {
        let settings = [PhoneSetting(.general, "Chimes", .toggle, value: "On")]
        var message = PhoneMessage(.settings)
        message.settings = settings
        #expect(message.settings?.first?.id == "General/Chimes")
        var visits = Visits(signIn: SignIn(origin: "https://example.github.io", site: "example.github.io"), version: "1.6.0", mac: "MacBook Pro")
        #expect(visits.heard("1", #"{"type":"setting","name":"General/Chimes","text":"Off"}"#) == [.close("1")], "Only a signed-in phone changes a setting")
    }
}
