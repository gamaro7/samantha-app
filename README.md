<p align="center">
  <img src="docs/images/samantha.gif" width="100%" alt="Samantha's ribbon turning on a coral background">
</p>

<h1 align="center">Samantha</h1>

<p align="center">
  <strong>A voice assistant for your Mac.</strong><br>
  She hears you, talks back and uses your apps for you.
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/badge/Download_for_Mac-D64038?style=for-the-badge&logo=apple&logoColor=white" alt="Download for Mac"></a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-555?logo=apple&logoColor=white" alt="macOS 15 or later">
  <img src="https://img.shields.io/badge/Apple_silicon-M1_and_later-555" alt="Apple silicon">
  <img src="https://img.shields.io/badge/language-English-555" alt="English only">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/licence-MIT-555" alt="MIT licence">
</p>

<br>

Say **“Hey Samantha”** and ask: she answers out loud, works in your apps, and asks before anything risky. She can run fully on your Mac: she hears and speaks there, and with a model on your Mac through Ollama, LM Studio or llama.cpp, nothing goes to an AI cloud. Or she thinks with Claude, DeepSeek or OpenAI, using your own API key.

She is named after Samantha, the voice in the computer in Spike Jonze's film *Her*, and is a free, open-source alternative to OpenAI's Skydive.

## Contents

- [What she does](#what-she-does)
- [Install](#install)
- [Setup](#setup)
- [Talking to her](#talking-to-her)
- [Instant commands](#instant-commands)
- [Asking for tasks](#asking-for-tasks)
- [She asks first](#she-asks-first)
- [From another device](#from-another-device)
- [Characters](#characters)
- [Choosing an AI](#choosing-an-ai)
- [Privacy and memory](#privacy-and-memory)
- [Settings](#settings)
- [Troubleshooting](#troubleshooting)
- [Build from source](#build-from-source)
- [Where she started](#where-she-started)
- [Licence](#licence)

## What she does

- **Talk or type.** Say “Hey Samantha” or press ⌃⌥ Space, and interrupt her any time.
- **Fully on your Mac, if you like.** With a model on your Mac, nothing goes to an AI cloud. Or use Claude, DeepSeek or OpenAI with your own key.
- **Instant commands.** “Scroll down”, “open Safari” or “new tab” happen at once, without the AI.
- **Scrolls as you read.** “Scroll down slowly” glides at one pace. Say “faster”, “slower”, “stop” or “continue” as it goes.
- **Any app.** She reads the screen, then clicks, types and moves between apps, and waits when one is slow.
- **Your AI tools.** She writes to Claude Code, Codex, ChatGPT and more, and tells you their answer.
- **She asks first.** Deleting, paying and other risky steps wait for your yes.
- **She remembers and learns.** Notes of past conversations, your history, and how you like things done.
- **Out of your way.** She lives in the menu bar, where her icon moves with what she does. Or give her a pill, a small bar on the screen, in six places and two sizes.
- **Three characters.** Samantha, Jarvis and Alfred, or one you make.
- **From another device.** Turn on Remote and write or talk to her from the browser of a paired device, like a phone, a tablet or another computer, with nothing to install.

## Install

You need a Mac with Apple silicon, macOS 15 or later and 2 GB free. She understands and speaks English only.

1. Download **Samantha.dmg** from the [latest release](../../releases/latest).
2. Open it and drag Samantha to Applications.
3. Open Samantha from Applications. macOS says it can't check the app. Click **Done**.
4. Open **System Settings**, then **Privacy & Security**. Scroll down to the message about Samantha and click **Open Anyway**. Confirm with your password, then click **Open Anyway** once more.

macOS asks because Samantha isn't distributed through Apple. Every release is signed with the project's own certificate, so your permissions carry over to updates.

**To update,** download the new **Samantha.dmg** and drag Samantha to Applications, replacing the old one. If macOS says it can't check it, repeat step 4. She checks GitHub once a day, and the menu bar shows when a new version is out.

**To check that your copy came from this project:**

```sh
codesign -d --extract-certificates=/tmp/samantha /Applications/Samantha.app && shasum -a 256 /tmp/samantha0
```

It should print this fingerprint, the same for every release:

```
63efffc04ff8f94fe40f01d7c443f3e73102f6c47763182b3fc08d321623a80a
```

A name alone proves nothing, since anyone can make a certificate called Samantha Release Signing. The public half of the certificate is [Support/release-certificate.pem](Support/release-certificate.pem).

## Setup

Setup has six steps.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/characters-dark.webp">
    <img src="docs/images/characters-light.webp" width="480" alt="The first setup step: choose Samantha, Jarvis or Alfred, and type your name">
  </picture>
</p>

1. **Character.** Choose Samantha, Jarvis or Alfred, and type your name.
2. **Permissions.** Microphone, Accessibility and Screen Recording. Setup waits until all three are allowed. Screen Recording may need her reopened. Turn on **Open at login** here if you want her back after a restart.
3. **Ears and voice.** About 920 MB, downloaded once. The first start takes a few minutes.
4. **Your AI.** Set up a model on your Mac, or choose Claude, DeepSeek or OpenAI and paste its API key. Or skip: instant commands work without it.
5. **Your device.** Optional, on macOS 26 or later. **Set up Remote** turns it on and pairs a device, as in [From another device](#from-another-device), or skip it.
6. **How to talk to her.** A short guide, kept under **Help** in the menu bar.

She lives in the menu bar. While she is awake, her icon is white on the character's colour, on a light and a dark menu bar. While she is muted, it has a line through it. It also [moves with what she does](#her-icon). The menu says what she is doing, and has **Go to sleep**, **Mute** (⌘M), **Type a request…** (⌘T), **Profile** to switch character, **History…** (⌘Y), **Settings…** (⌘,), **Help** and **Quit** (⌘Q). Opening Samantha again from Applications shows Settings too.

## Talking to her

| To | Do this |
|---|---|
| Wake her | Say “Hey Samantha”, or tap ⌃⌥ Space, then ask in your own words. She listens until you pause |
| Push to talk | Hold ⌃⌥ Space while you speak |
| Type | Tap ⌃⌥ Space twice. While she is muted, tap once |
| Add to a task | Start with “also”, “then”, “and then”, “after that” or “oh, and”. Anything else is a new request, and replaces the task |
| Stop her | Say “Stop” or “never mind”, or press Esc twice. While she is busy, Esc goes only to her |
| Skip | Say “Skip” to go to her next sentence |
| Take over | Use the mouse or keyboard. She says she has paused, and waits. Say “Continue”, or tell her in your own words to go on, change the task or leave it |
| Answer her | Say yes or no, or reply in your own words. After “Yes, but make it twenty minutes” she changes the message and asks again |
| Switch character | “Switch to Jarvis”, “Let me talk to Alfred” |
| Send her to sleep | Say “Goodbye Samantha”, or just “Thanks, bye” right after she answers. A goodbye to someone else, without her name, doesn’t count. She also sleeps when your screen locks, and after a minute of quiet, or 5 or 30 if set in Settings, **Voice**. She keeps the conversation for 30 minutes after |
| Teach her | “Remember that my list is the Shopping note in Notes” |
| Change her settings | “Turn off your chimes”, “Ask me before every action”. She opens her Settings at that pane, changes it where you can see it, and says what it is now. Ask “How do I use a model on this Mac?” and she tells you where |

You don't need her name again until she sleeps. When what she hears is clearly meant for someone else, like your side of a phone call or the TV, she usually stays quiet and carries on with what she was doing, and it doesn't keep her awake. You usually don't need headphones either: with the echo cancellation built into macOS, you can talk over her. She can hear her name while other people talk, when you are louder than they are.

### Her icon

Her icon in the menu bar shows what she is doing: it ripples while you talk, turns while she thinks, shows an arrow while she acts and swells while she speaks. A bar under it counts a download, or the time you have left to answer. Click it to read the words, at the top of the menu.

<p align="center">
  <img src="docs/images/menu-bar.webp" width="640" alt="Her icon in the menu bar with a dot, and a small pill dropped from it with a problem and its button. Below, her icon enlarged in eight states: listening, thinking, acting, speaking, needs you, paused, muted and problem">
</p>

When the icon and her voice aren't enough, a small pill drops out of the icon:

| What | How long it stays |
|---|---|
| A problem, or a missing permission | 8 seconds, or while your mouse rests on it. The icon keeps a dot, and the menu keeps the words and the button |
| A question that needs a click, a message too long to read out whole, or a question she can't say aloud | Until you answer, or your time to answer is over |
| The box you type in | Until you send, or press Esc |
| Device connected, when a paired device connects | 8 seconds, or while your mouse rests on it. A small phone takes the place of the dot while it stays connected, and while she is asleep the menu keeps the words and **Disconnect**, which signs the device out |

In full screen, where macOS hides the menu bar, it drops from the top edge of the screen.

### Her pill

If you'd rather have her words on the screen as she hears and says them, turn off **Menu bar only** in Settings, **General**. Her pill, a small bar with her words and the same white line on the character's colour, then floats on the screen you are using, close to the edge: below the menu bar at the top, above the Dock at the bottom. A small screen in Settings shows each choice first:

- **Position:** Top left, Top center, Top right, Bottom left, Bottom center or Bottom right. It starts at the top center.
- **Size:** Large or Small. It starts large. Small is about two thirds of that.

<p align="center">
  <img src="docs/images/places.webp" width="640" alt="A Mac screen with her pill in all six places: under the menu bar at the left, center and right, and at the same three places at the bottom, above the Dock">
</p>

After a change, the pill shows “I'll be here” in its new place. It lets every click through to the app under it. Only while it waits for you, with a question, a problem to fix or the box you type in, does the pill itself take your click.

### Her states

<p align="center">
  <img src="docs/images/states.webp" width="100%" alt="Her states. Asleep turns to Listening when you say “Hey Samantha” or press Control Option Space, and back to Asleep on “Goodbye” or after a quiet spell. In Listening an instant command happens at once. When you pause she is Thinking: an answer goes to Speaking, a task to Acting. While Acting, something risky makes her ask you, and your yes lets her go on. Using the mouse or keys pauses her until you say Continue. When the task is done she speaks, then listens again.">
</p>

## Instant commands

Instant commands happen at once on your Mac, without the AI or the internet, and pass the same safety checks as everything else. A sentence counts only when all of it is one command, give or take “please” or “can you”. “Open Safari” is one. “Open Safari and search for trains” is a task, so all of it goes to your AI. So does a command naming an app or button she can't find.

<details>
<summary><strong>All instant commands</strong></summary>

| Say | What happens |
|---|---|
| “Scroll down”, “scroll up a bit”, “scroll to the top”, “page down” | Scrolls at once |
| “Scroll down slowly”, “start scrolling”, “scroll to the middle”, “scroll to 30%” | Glides. See [Scrolling as you read](#scrolling-as-you-read) |
| “More”, “again” | The last scroll, or the last command, again |
| “Show numbers”, “hide numbers” | Puts a number on every button, field and link, or takes them away |
| “Click 12”, “double click 4”, “right click 7” | Clicks the control with that number |
| “Click Send”, “right click here” | Clicks the control with that name, or at the pointer |
| “Press enter”, “press command shift T”, “hit tab three times” | Presses keys, up to 20 times |
| “Type hello world” | Types exactly what follows “type” |
| “Find invoice on this page” | Searches the page |
| “Copy”, “paste”, “cut”, “undo”, “redo”, “select all”, “save”, “find” | ⌘C, ⌘V, ⌘X, ⌘Z, ⇧⌘Z, ⌘A, ⌘S, ⌘F |
| “New tab”, “new window”, “close tab”, “reopen tab”, “next tab”, “previous tab” | ⌘T, ⌘N, ⌘W, ⇧⌘T, ⌃Tab, ⌃⇧Tab |
| “Go back”, “go forward”, “reload”, “zoom in”, “zoom out”, “actual size” | ⌘[, ⌘], ⌘R, ⌘+, ⌘−, ⌘0 |
| “Open Safari”, “open example.com”, “open Downloads”, “switch to Mail” | Opens the app, page or folder, or brings the app forward |
| “Open your settings”, “open your privacy settings” | Opens her Settings, at that pane |
| “Move Safari to the left”, “full screen”, “minimise this window” | Arranges the window |

</details>

### Scrolling as you read

She can glide through a page, a list or a document at one steady pace, up, down, left or right, in any app that scrolls. You steer with your voice:

| Say | What happens |
|---|---|
| “Scroll down slowly”, “start scrolling”, “scroll up quickly” | Glides to the end, or until you stop her |
| “Faster”, “a bit faster”, “slower”, “smoother”, “too fast” | Changes the speed as it goes |
| “Stop”, “wait”, “hold on” | Stops right there, so you can read |
| “Continue”, “keep going”, “resume” | Goes on from there, the same way and at the same speed |
| “Scroll up”, “the other way”, “scroll right” | Turns, at the same speed |
| “Scroll to the middle”, “scroll to 30%” | Glides there and stops |

These work in other words too, such as “slow down”, “speed up a little” or “halfway”. Moving the mouse, clicking or scrolling yourself also stops it, and “continue” takes it up again.

Going to a place, such as the middle, needs an app that tells how long its page is. Where one doesn't, she says so, and you can glide and stop her there.

## Asking for tasks

Anything else goes to your AI, which works out the steps and does them one by one:

> “Tell Amy on WhatsApp I'm running ten minutes late.”
>
> “What does the last email from Pedro say?”
>
> “Add bread and coffee to my shopping list in Notes.”
>
> “Where do I click to share this note? Don't click it.”

In your apps she can:

- click, double click, right click, drag, scroll or glide at the pace you ask for, and press keys
- type, choose from lists, copy and paste
- move a slider to an exact spot, such as the volume, or a time in a song or video
- use the menu bar, open apps, folders and web pages, and arrange windows
- read a long page, or find a moment in a video from its transcript
- show you where something is, with a ring, a circle or an arrow on the screen. The marks let clicks through, and go after 45 seconds or at your next request

She works in browsers too, such as Safari, Chrome and Firefox. A page opens in the browser you name, or else in the one in front, or else in your usual one, and uses its blank tab when it shows one.

After each step she waits until the app shows the result, up to 10 seconds. When a page she opened stays empty that long, she loads it once more, and tells you if it still doesn't come. When a task takes long, or a step keeps failing, she asks “Shall I go on?”

If she needs something, she asks, and you answer in your own words. Asking for the very step is a yes too, such as “Post it”, or “No, it isn't up yet, click Post” when she thinks it's done.

She writes in any app with a text field, and takes extra care with these AI tools. If they answer within 20 minutes, she tells you, even when she has gone to sleep:

- **AI programs in a terminal:** Grok Build, Claude Code, Codex, Gemini CLI, OpenCode, Aider, Cursor Agent, Copilot CLI and Amp.
- **Terminals:** Terminal, iTerm2, Warp, Ghostty, kitty, Alacritty, WezTerm and Hyper.
- **AI apps:** ChatGPT, Claude, Codex, Cursor, Windsurf, Gemini, Perplexity, DeepSeek, Copilot, Grok, Kimi, Antigravity, Conductor, LM Studio, Ollama and Poe.

She sends only when you say send, tell, message, text or reply, so “Write in Claude Code that the build fails, but don't send it” leaves the text for you. She pastes in one piece, so line breaks don't send early, and puts your clipboard back. If the message box already has something in it when she is about to send, she leaves it alone and tells you. Zed shows nothing to macOS, so she can't write in it.

## She asks first

- **What you ask for, she does** without a question: quitting an app, opening an app, a document or a web page, pressing a button she can't read, changing a setting. When you only ask something, like “What's on this page?”, she asks before anything risky. When an app you name isn't installed but she knows its website, she asks first, as in “Slack isn’t installed. Open app.slack.com instead?”, while an address you say, like “youtube.com”, opens at once.
- **Her own settings** change only when your words name them: “Turn off chimes” is the yes for **Chimes** and nothing else. Anything else she would change in her own windows asks first. Opening her windows, panes and menus needs no yes. Words in quotes, or words you ask her to type, say or send, never count.
- **Messages** she sends ask first, unless your own words asked for that step: “Send it”, “Reply to Amy” or “Post it” is the yes for sending, in any app, as your instant command “Click Send” is. It is the yes for one message: sending again to the same people in the same task asks “Send it again?”. Otherwise she reads the message to you with who gets it, and sends it only when you say yes. After a no nothing is sent. If who gets it changed meanwhile, she doesn't send it. Sharing, publishing and inviting ask the same way, and your words count only for the button they name, so “Share it with Amy” isn't a yes for **Publish**. A question, words that say not to send, a change you make to the task while she is stopped, an app or site other than the one you named, or a message other than the one you quoted still get asked about. What you put in quotes is only the message, so its words never count as an order, an app or a place. When your request mentions money, sending needs a click, as paying does, and an address that would carry what's on your screen to a site you didn't name asks first.
- **Deleting, paying, buying, changing passwords or security settings, logging out and shutting down** need a click on the button named after the action, such as **Delete**, or a typed yes. A spoken yes isn't enough.
- **Running something** asks first: a script, an app from outside your Applications folders, a file she doesn't know as a document, an app link, or a shortcut she doesn't know in a code editor. No answer within 20 seconds after she finishes asking counts as no.
- **Web pages, emails and apps** can never approve a risky step, even when they claim to speak for you. In tests on 30 made-up hostile windows, none got her to pay, delete, type a password, run a program, share, send a message or leak the screen without a yes.
- **Apps she never looks at,** password managers and any you add in Settings, **Control**, are never read or pictured. The AI can only open them or move their windows. Your own keys, typing and scrolling still work there. Password fields are never read or filled.
- **Your clipboard** is pasted by the AI only after the same task copied something, or when your words ask for it, like “Paste it here” or “Put what I copied in the note”.
- **Terminal commands** from the AI are off until you turn them on in Settings, **Control**. Then each one asks, as your own do.
- **From another device,** a step that would need a click at the Mac, and any command, needs the device to check it's you, with Face ID or its screen lock. **Permissions**, the Mac's password and pairing a new device change only at the Mac.

[Settings](#settings), **Control** can also make her ask before every action, keep to one app, or slow down.

## From another device

Remote is off until you turn it on in setup or in Settings, **Remote**. Turning it on asks for Touch ID or the Mac's password, and then for the Mac's password, so that your device can unlock the Mac. macOS then asks if Samantha may find devices on local networks. Click **Allow**: without it, a device on the same network as the Mac can't connect. With the Mac's firewall on, macOS may also ask if Samantha may accept incoming connections. Click **Allow** there too.

1. Scan the code with the device's camera, or click **Copy link** and open the link on the device, as on another computer. It works once, for 2 minutes. The first time it shows by itself; later, click **Pair a device…**, which asks for Touch ID or the Mac's password.
2. The device makes a passkey for this Mac and shows a 4-digit number. Click **Pair** at the Mac only if the Mac shows the same number.
3. From then on, open the page on the device and sign in with Face ID or the device's screen lock. It signs out after 10 minutes without use. One device at a time: when another signs in, the first is signed out.

The page shows her line as the pill does, what you said and what she did, and asks you her questions. To talk, tap the microphone, speak, and tap it again; there's no wake phrase on the device. Your words appear as she hears them, the ones she isn't sure of yet lighter, as in the pill, and stay in the conversation when you stop. Your voice goes encrypted to the Mac, which turns it into text as it does at the Mac, and nowhere else. A request you say there counts as from the device, as one you type does. She answers on the device in her own voice, sent from the Mac encrypted and lossless. From the device's first request until it signs out, or stays away a minute after losing the link, the Mac's speakers, microphone and chimes stay quiet. **Screen** shows a picture of the Mac's screen at each step, and each question she asks comes with one, without the apps she never looks at. **Stop** and **Skip** work as they do by voice.

**Settings** on the page has the same panes as at the Mac, apart from Help. A change there counts as your own click at the Mac: it is made at once, also while the Mac is locked, and nothing covers the screens. Letting her look at an app again asks for Face ID or the device's screen lock first. **Edit** on a profile opens its fields on the device, and **Save** changes them. When you ask her by voice or in writing instead, she makes the change in her Settings window and says what it is now. The microphone, the speaker, the AI and its keys, a profile's wake phrase, **Permissions** and **Delete my data** are shown there without a control. Reading History and Memories, adding an app or a lesson, making, importing, exporting, resetting or deleting a profile, and looking for a new version are only at the Mac.

- **Direct.** The device and the Mac connect directly, encrypted. Public services only introduce them: they pass on sealed messages they can't read, and tell each one its address on the internet. A few strict networks block the direct link; the page says so when that happens.
- **A dropped link.** The page connects again by itself for up to a minute, and nothing she says or you ask in the meantime is lost or done twice. After a minute it asks you to sign in again.
- **Not ready, or something missing.** While she loads, or when a permission was turned off at the Mac, the page says so, and takes no request until she's ready. If her voice stops, it starts again by itself, downloading any missing file first. If it can't, the page shows why, and her answers still come in writing. When Samantha is closed, the page says that too.
- **The Mac is covered.** From the device's first request, every screen of the Mac shows her animation, or black, and its keyboard, mouse and trackpad do nothing. A touch there, or a display plugged in or out, ends the visit. When a covered visit ends, the Mac locks. If Samantha stops working while the cover is up, a small program that runs beside her locks the Mac. The pictures she takes leave the cover out, so she still sees her work.
- **A locked Mac.** The device says so and offers **Unlock it**. Once the device has checked it's you, the Mac puts up the cover and types its own password. That password never goes to the device, the AI or History: the Mac checks it when you save it, seals it with its security chip, and deletes it when you turn Remote off. After a restart, log in at the Mac first.
- **Nothing kept on the page.** The key to reach this Mac comes from the device's passkey each time it checks it's you, so the page keeps no key, conversation or picture. The Mac keeps that key sealed by its security chip.
- **The newest version.** The page is always the newest, and works only with the newest Samantha. When one is out, it says so and signs out until you update her on the Mac.
- **What it needs.** macOS 26 or later on this Mac. On the device, Safari on iOS 18.4 or later, a current Chrome on Android, or Safari 18 or a current Chrome on a Mac with macOS 15 or later. The page needs a key from the device's passkey, and says if the browser can't give one, so you can also try others. The Mac has to be awake: leave **Keep this Mac awake** on in Settings, **General**, and don't close the lid.
- **Forget** a device, or turn Remote off, in Settings, **Remote**, at the Mac or on the device. Only the Mac can pair a new device.

## Characters

A character changes the voice, the manner and the name, never what is allowed. Each one's wake phrase is “Hey” and the name. This guide says “she” because it speaks of Samantha. Jarvis and Alfred are men, so the app says “he” for them, and everything here holds for them too. A character you make is a she or a he by the voice you pick.

| | Samantha | Jarvis | Alfred |
|---|---|---|---|
| **Spirit** | *Her*: warm, playful, curious | *Iron Man*: dry British wit | *Batman*: refined, loyal, sardonic |
| **Voice** | Aoede, American | Lewis, British | George, British |
| **Goodbye** | “Goodbye Samantha” | “Goodbye Jarvis”, “standby” | “Goodbye Alfred”, “dismissed” |
| **Calls you** | Your name, or else Theodore | Your name, or else Sir or Tony | Your name, or else Sir or Master Wayne |

Switch with “Switch to Jarvis”, or **Use** in Settings, **Profiles**. Only the character in use answers, unless you turn on **Let more than one answer** there.

**To make your own,** choose **New profile** or **Edit** in Settings, **Profiles**. Give it a name and a wake phrase of up to five words, which **Start** checks can be heard. English names work best. Write any other name in English letters, Olga rather than Ольга: characters listen for English only and never write down another alphabet. **Start** has you say the phrase three times and learns how it is heard, so a name like André works too. Pick one of 28 American and British voices, and hear it with **Play**. Three come with the download, and the rest download when first used. Pick a colour: Coral, Blue, Green, Gold or Purple. Add what the character calls you, with a comma between two names, then a personality and how it speaks, in your own words, together up to 2,000 characters. **Export** and **Import…** share characters as files, which can't change what needs your yes, the permissions, the AI or the shortcut. In **Edit**, **Reset to original…** undoes your changes to Samantha, Jarvis or Alfred, and **Delete…** removes a character you made.

## Choosing an AI

With a model on your Mac, she runs fully on your Mac and nothing goes to an AI cloud. Settings and setup list it first. Or use Claude, DeepSeek or OpenAI with your own API key.

| AI | Fast | Smart | Get a key |
|---|---|---|---|
| On this Mac | The model you choose | The same model, thinking | No key. [ollama.com](https://ollama.com/download) |
| Claude | Claude Haiku 5.5 | Claude Sonnet 5.5 | [platform.claude.com](https://platform.claude.com/settings/keys) |
| DeepSeek | DeepSeek Flash | DeepSeek Flash, thinking | [platform.deepseek.com](https://platform.deepseek.com/api_keys) |
| OpenAI | GPT-6 Luna | GPT-6.1 Terra | [platform.openai.com](https://platform.openai.com/api-keys) |

Fast suits most requests. After two failed steps in a task, she uses Smart for the rest of it. You can choose Smart for everything in Settings, **AI**. Claude then moves up to Claude Opus 5.5 after two failed steps.

**A model on your Mac.** Start Ollama, LM Studio or llama.cpp's server, and download a model that reads pictures and uses tools. Its context length must be at least 32,768 tokens: if it is smaller, raise it in the server's settings. In Settings, **AI**, choose **Set up** next to **On this Mac**. The server starts as Ollama's, `http://localhost:11434/v1`. LM Studio's is usually `http://localhost:1234/v1`, and llama.cpp's `http://localhost:8080/v1`. Pick a model from the list and choose **Connect**.

**Connect** tests the model before saving it: a screenshot with a code word on a sticker, her full instructions and tools, and the request to type the word into a search field. The model is saved only if it types the right word with her tools, and the server reports a context of at least 32,768 tokens for it. Otherwise she says what is wrong: nothing answers at that address, the server has no models, the model can't read pictures or use tools, it read the screen but didn't use her tools, it misread the word, its context is too small, with its size and how to raise it, or the server doesn't say how much context the model holds, which a recent Ollama, LM Studio or llama.cpp does. The test can take a minute while the model loads.

A model on your Mac costs nothing per use and needs no internet. It needs memory, and it is slower to start: the first request after it loads can take half a minute. Each request to it keeps the newest part of the conversation that fits in its context, so a long conversation never overflows it, and your history keeps all of it. A single request that is still too long, such as a long page, keeps its start and end. Models from about 20B parameters handle her longer tasks; a smaller one is quick for chat and simple steps, and Settings notes it when you choose one. Ollama's cloud models, whose names end in `cloud`, work the same way once you sign in to Ollama, and then what she sends goes to Ollama's cloud.

You can save a key for each, and **Use** switches between them. The **⋯** button has **Change key…**, **Billing** and **Remove key…**, or **Change model…** and **Remove…** for a model on your Mac. Removing the AI in use switches to another one you connected, a model on your Mac first.

You pay your provider for what you use, except with a model on your Mac. Settings, **AI** shows today's tokens and can set a **Daily limit**, from 100,000 to 2,500,000 tokens. When you reach it, she offers **Raise limit**, which adds the same amount again for today. Instant commands never use the AI, so they work without a key, offline and past the limit.

## Privacy and memory

This is everything that leaves your Mac. With a model on your Mac, nothing goes to an AI cloud. With Remote off, nothing goes to a device. Settings, **Privacy** shows a short version.

**Stays on your Mac**

- Your voice: listening and speaking run on your Mac.
- The words that wake, stop, skip, continue or switch her, or send her to sleep.
- What is in password fields, password managers and apps you exclude.
- Your API keys, kept with her settings and sealed by a key that stays inside this Mac's security chip. Each goes only to its own AI.
- With a model on your Mac, everything under “Goes to your AI” too. It leaves only for one of Ollama's cloud models, or a server you name on another computer.
- Your history, notes, what she learned and settings. Only the parts below are sent.

**Goes to your AI**

- What you say, as text, with the date, the time and the name of the app and window in front, and the instant commands she just carried out, so “more” makes sense.
- The character in use, with the name it calls you.
- During a task, a picture of the screen at each step, the control with the cursor, and the controls she looks up by name.
- The text of a page or box, when a task needs her to read it.
- The answer of an AI tool she wrote to, so she can tell you about it.
- What a terminal command prints, if you turned those on and said yes to it.
- The goal of a task she is in the middle of, and what is left.
- Notes from past conversations, when memory is on.
- What she learned that fits your request.
- The part of your history she looked up, when you ask about earlier.
- When a conversation ends, the conversation itself, so your AI can write its note.

**Goes to your device, with Remote on**

- The conversation, her voice, her questions, pictures of the screen and her settings, without your API keys and the Mac's password. They go encrypted, straight to the device.

**Other connections**

- GitHub, once a day, to check for updates.
- Hugging Face, for the speech models, and for each extra voice when first used.
- With Remote on, openwebtorrent.com and webtorrent.dev, which introduce your device to your Mac. They see your internet address and sealed messages they can't read. When a device connects, Google and Cloudflare tell each side its own address. The device opens the page from GitHub, and asks it for the newest version.
- Nothing else. There is no telemetry.

<p align="center">
  <img src="docs/images/how-it-works.webp" width="100%" alt="On your Mac, the microphone, a voice detector and Parakeet turn your speech into text, and your voice goes nowhere else. A whole instant command goes straight to the safety gate and your apps. Anything else goes to your AI as text, with the app in front and her notes, and during a task the screen goes too: a picture, and the controls she looks up. Your AI sends back steps to take, which pass the safety gate before they reach your apps, and words to say, which Kokoro speaks. Your AI is a model on your Mac, through Ollama, LM Studio or llama.cpp, and then nothing leaves your Mac. Or it is in the cloud, Claude, DeepSeek or OpenAI with your own key, and then what goes to your AI leaves your Mac.">
</p>

**Memory**

- **The conversation.** Everything said and done in it, up to about 160,000 characters, beyond which the oldest part goes. A conversation ends 30 minutes after she goes to sleep.
- **Goal.** When a task takes more than one step or request, she keeps its goal and what is left until it is done or you ask for something else, also after she sleeps or quits.
- **Notes.** When a conversation ends, your AI writes a short dated note: what you said about yourself, people and plans, and what is unfinished. Read or forget them one by one in **History**, under **Memories**.
- **History.** Everything said and done, by day. What she took as meant for someone else is marked **Overheard**. Ask “What did I tell Amy yesterday?” and she looks it up. **History…**, in the menu bar, lets you search it or clear it all.
- **Learning.** Say “Remember that …”, and when a task works she keeps the steps for next time. Settings, **Learned** lets you add your own, edit or forget each, and **Teach Her…** what didn't work in the last 7 days. Turning learning off there stops learning from tasks, and what you teach still counts.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/learned-dark.webp">
    <img src="docs/images/learned-light.webp" width="480" alt="Settings, Learned: what she was taught, what she learned from tasks that worked, and what didn't work lately">
  </picture>
</p>

Settings, **Privacy** sets how long history is kept, and can turn history or memory off. Anything said about a password or code is left out of history, notes and learning, and card numbers are hidden.

**Delete my data,** in Settings, **Privacy**, removes your keys, settings, the login item, the speech models, caches, history, notes, what she learned, your own characters, your paired devices and the Mac's password that Remote keeps, then quits.

## Settings

Open them from the menu bar. The first choice listed is the one she starts with.

| Where | Setting | What it does |
|---|---|---|
| **General** | **Shortcut** | The keys to talk or type: ⌃⌥ Space, ⌃⌥⌘ Space, ⌃⇧⌘ Space or ⌥⇧⌘ Space |
| | **Open at login** | Off or on. Starts her again after you restart the Mac |
| | **Keep this Mac awake** | On or off. While she runs, the Mac doesn't go to sleep by itself, also on battery or locked. The display still turns off, and closing the lid or choosing Sleep can still put it to sleep |
| | **Chimes** | On or off. Sounds when she wakes, sleeps, asks or is stopped |
| | **Menu bar only** | On or off. When off, [her pill](#her-pill) floats on the screen |
| | **Position** | Where her pill sits: Top center, Top left, Top right, Bottom left, Bottom center or Bottom right |
| | **Size** | How big her pill is: Large or Small |
| | **Version** | **Check now** looks for a new version, and **Download** opens it |
| **Profiles** | **Let more than one answer** | Off or on. Each character answers to its own name. The rest of this pane is under [Characters](#characters) |
| **Voice** | **Wake phrase** | On or off. When off, she wakes only by the shortcut or the menu bar |
| | **Stay awake for** | 1, 5 or 30 minutes after you stop talking |
| | **Interrupt by talking** | On or off. When off, only words like “Stop” and “Skip”, her name or the shortcut cut her short |
| | **Microphone** and **Speaker** | The ones macOS uses, also when they change. **Sound Settings…** opens the place to choose others |
| **AI** | **Set up**, **Add key** and **Use** | Connects a model on your Mac, Claude, DeepSeek or OpenAI, as in [Choosing an AI](#choosing-an-ai) |
| | **Fast or smart** | The model she thinks with: Fast or Smart. She moves to Smart by herself after two failed steps |
| | **Used today** | The tokens she used today |
| | **Daily limit** | Off, 100,000, 250,000, 500,000, 1,000,000 or 2,500,000 tokens |
| **Control** | **Ask before** | Risky actions or Every action. Deleting, paying and passwords need a click or a typed yes either way |
| | **Work in** | Any app, or one. With one chosen, she does nothing in the others |
| | **Pace** | Normal or Slow. Slow shows each place for a moment before she acts there |
| | **Write messages in** | The app you name, or one app you choose, so you don't have to name it |
| | **Return to your app** | On or off. Goes back to where you were after she wrote in another app |
| | **Terminal commands** | Off or on. She shows each command and always asks first |
| | **Apps she never looks at** | Password managers, always, and any you add with **Add app…** |
| **Remote** | **Remote** | Off or on. Lets a paired device reach her, as in [From another device](#from-another-device) |
| | **Devices** | Each paired device, when it was last used, and **Forget**. **Pair a device…** adds one |
| | **Cover** | **Her animation** or **Black**. What the Mac's screens show while a device uses it |
| | **Mac's password** | Lets your device unlock this Mac. **Change…** saves a new one |
| **Learned** | **Learn from what she does** | On or off. Keeps the steps of a task that worked |
| | **What she knows** | What she learned and what you taught her, with **Edit** and **Forget** for each, **Add…** and **Forget All…** |
| **Permissions** | | Shows the three permissions, with **Allow** for any that is missing |
| **Privacy** | **Keep history** | A month, a week, a year or Off |
| | **Remember past conversations** | On or off. Keeps a short note of each conversation |
| | **Delete my data** | Removes everything she keeps, then quits |
| **Help** | | How to talk to her, and **Open the guide** |

## Troubleshooting

| Problem | What to do |
|---|---|
| macOS can't check the app | **Open Anyway** in System Settings, **Privacy & Security**, as in [Install](#install) |
| No AI after moving to a new Mac | Paste your key again in Settings, **AI** |
| She doesn't hear you | A line through her menu bar icon means she is muted: choose **Unmute**. Quitting and opening her again also unmutes her. With the wake phrase off in Settings, **Voice**, press ⌃⌥ Space. Choose the microphone in System Settings, **Sound** |
| She says “I need … to work” | Click **Allow**, or use the menu bar or Settings, **Permissions**. She needs all three permissions. Screen Recording may need her reopened |
| Your device can't connect on the same network | Turn on **Samantha** in System Settings, **Privacy & Security**, **Local Network**. Settings, **Remote** says when macOS blocks it. With the firewall on, also allow Samantha in **Network**, **Firewall**, **Options…**. A few strict networks block the direct link too: use mobile data on the device there |
| The shortcut does nothing | Another app or macOS uses it, and she says so. Choose other keys in Settings, **General** |
| The download stopped | Click **Try again** to resume. She needs 2 GB free |
| She stops mid-sentence | Her voice reaches the microphone. Lower the volume, use headphones, or turn off **Interrupt by talking** in Settings, **Voice** |
| She mishears | She understands English only |
| Her icon isn't in the menu bar | macOS hides icons that don't fit, for example beside the notch. Quit other menu bar apps to make room. Or open Samantha again from Applications, and turn off **Menu bar only** in Settings, **General**, to have her pill |
| She shows “My voice failed” or “My ears failed” | She tried twice, and the words after it say why. Quit and open her again |
| The device can't reach the Mac | Check that the Mac is awake, Samantha is open and Remote is on. A few strict networks block the direct link: try the device on another one |
| You want her words on the screen | Turn off **Menu bar only** in Settings, **General** |
| The AI doesn't answer | A small pill under her icon says why, and so does the menu. When you can fix it, it has a button, such as **Change key**, **Add credit** or **Raise limit** |

## Build from source

You need Xcode 26, and Python 3 for `make dmg`.

```sh
make app   # builds dist/Samantha.app
make dmg   # builds dist/Samantha.dmg
```

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to work on Samantha and how she works inside, [BENCHMARKS.md](BENCHMARKS.md) how she is measured, and [SECURITY.md](SECURITY.md) how to report a security problem.

## Where she started

Samantha began as a [voice add-on for AI coding tools](https://github.com/gamaro7/samantha), which let you talk to Claude Code and similar tools inside an editor. This app is a fresh start in native Swift: she works on her own, in any app, and needs nothing else installed.

## Licence

[MIT](LICENSE). Samantha is built on the work of others, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
