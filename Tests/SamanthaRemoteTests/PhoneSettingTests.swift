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

    @Test func aProfileEditBecomesOneRequestThatNamesEachField() {
        let calls = PhoneSetting(.profiles, "Calls you", .text, value: "", group: "Jarvis")
        let voice = PhoneSetting(.profiles, "Voice", .choice, value: "George, British", options: ["George, British", "Lewis, British"], group: "Jarvis")
        let phrase = PhoneSetting(.profiles, "Wake phrase", .info, value: "Hey Jarvis", group: "Jarvis", isAtMacOnly: true)
        #expect(calls.id == "Profiles/Jarvis/Calls you" && calls.request("Tony") == nil)
        #expect(PhoneSetting.edit("Jarvis", [(calls, "Tony"), (voice, "Lewis, British")])
            == "Edit Jarvis in your Settings, Profiles. Set Calls you to “Tony”, the Voice to Lewis British, then press Save.")
        #expect(PhoneSetting.edit("Jarvis", [(calls, "Say “boss”")]) == nil)
        #expect(PhoneSetting.edit("Jarvis", [(calls, String(repeating: "a", count: 2_001))]) == nil)
        #expect(PhoneSetting.edit("Jarvis", [(voice, "Fenrir, American")]) == nil)
        #expect(PhoneSetting.edit("Jarvis", [(phrase, "Hey J")]) == nil)
        #expect(PhoneSetting.edit("Alfred", [(calls, "Tony")]) == nil)
        #expect(PhoneSetting.edit("Jarvis", []) == nil)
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
