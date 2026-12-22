# Security

Samantha can read the screen and control the Mac, so please report problems privately. Use **Report a vulnerability** in this repository's **Security** tab, not a public issue.

Reports that matter most:

- Any way to run a risky action without the question it should ask, or to answer a click-only question, such as one about deleting or paying, without a click, a typed yes at the Mac, or the device checking that it's you
- Text on a web page, in a message or in another app that gets an action approved
- The AI reading, picturing or acting in an app she never looks at: password managers and the apps excluded in Settings
- A password field being read or filled
- A profile file that changes more than style: what needs a yes, the permissions, the AI connection or the shortcut
- API keys, history, notes or anything else leaving the Mac beyond what the README's [Privacy and memory](README.md#privacy-and-memory) lists, or going anywhere it doesn't list
- A device reaching the Mac without being paired at the Mac, or the Mac's password leaving it
- A speech model download accepted without matching its pinned checksum
- A release whose signing certificate doesn't match [Support/release-certificate.pem](Support/release-certificate.pem)

Fixes go into the latest release, so please check your report against it.
