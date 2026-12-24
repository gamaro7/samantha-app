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

Say **“Hey Samantha”** and ask. She answers out loud, works in your apps, and asks before anything risky. She hears and speaks on your Mac, and thinks with a model there, through Ollama, LM Studio or llama.cpp, or with Claude, DeepSeek or OpenAI and your own API key.

Named after the voice in Spike Jonze's film *Her*. A free, open-source alternative to OpenAI's Skydive.

## Contents

- [What she does](#what-she-does)
- [Install](#install)
- [Setup](#setup)
- [Talking to her](#talking-to-her)
- [Face to Face](#face-to-face)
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

- **Talk or type.** Say “Hey Samantha” or press ⌃⌥ Space. Interrupt her any time.
- **Fully on your Mac, if you like.** With a model on your Mac, nothing goes to an AI cloud. Or use Claude, DeepSeek or OpenAI.
- **Instant commands.** “Scroll down”, “open Safari” or “new tab”, at once and without the AI.
- **Scrolls as you read.** Say “scroll down slowly”, then “faster”, “slower”, “stop” or “continue”.
- **Live on another device.** Talk or write to her from the browser of your phone, tablet or another computer, with nothing to install, and watch your Mac's screen as she works.
- **Any app.** She reads the screen, clicks, types and moves between apps, and waits when one is slow.
- **Your AI tools.** She writes to Claude Code, Codex, ChatGPT and more, and tells you their answer.
- **She asks first.** Deleting, paying and other risky steps wait for your yes.
- **She remembers and learns.** Past conversations, your history, and how you like things done.
- **Out of your way.** An icon in the menu bar, or a pill, a small bar on the screen, in six places and two sizes.
- **Face to Face.** Leave your Mac alone and she fills the screen, still listening, talking and working.
- **Three characters.** Samantha, Jarvis and Alfred, or your own.

## Install

You need a Mac with Apple silicon, macOS 15 or later and 2 GB free. She understands and speaks English only.

1. Download **Samantha.dmg** from the [latest release](../../releases/latest).
2. Open it, drag Samantha to Applications, and open her from there. macOS says it can't check the app: click **Done**.
3. In **System Settings**, **Privacy & Security**, scroll down to the message about Samantha. Click **Open Anyway**, confirm with your password, then click **Open Anyway** again.

Samantha isn't distributed through Apple. Every release is signed with the project's own certificate, so your permissions carry over to updates.

**To update,** click **Update to** and the new version in her menu. She downloads it, checks its signature, and opens again once she's free. She looks for a new version once a day. A copy you built yourself can't do this: replace it with the one in the new **Samantha.dmg**.

<details>
<summary><strong>Check that your copy came from this project</strong></summary>

```sh
codesign -d --extract-certificates=/tmp/samantha /Applications/Samantha.app && shasum -a 256 /tmp/samantha0
```

It should print this fingerprint, the same for every release:

```
63efffc04ff8f94fe40f01d7c443f3e73102f6c47763182b3fc08d321623a80a
```

The name alone proves nothing, since anyone can make a certificate called Samantha Release Signing. The public half of this one is [Support/release-certificate.pem](Support/release-certificate.pem).

</details>

## Setup

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/characters-dark.webp">
    <img src="docs/images/characters-light.webp" width="480" alt="The first setup step: choose Samantha, Jarvis or Alfred, and type your name">
  </picture>
</p>

1. **Character.** Samantha, Jarvis or Alfred, and your name.
2. **Permissions.** Microphone, Accessibility and Screen Recording. She needs all three, and Screen Recording may need her reopened. On macOS 27, Accessibility is called **Device Control and Data Access**. From 27.3 it's **System & App Protection Override**: click **+**, choose Samantha, then **Override System Protections**. **Open at login** is here too.
3. **Ears and voice.** About 920 MB, once. The first start takes a few minutes.
4. **Your AI.** A model on your Mac, or an API key for Claude, DeepSeek or OpenAI. Or skip: instant commands work without it.
5. **Your device.** Optional, on macOS 26 or later. **Set up Remote** turns it on and pairs a device, as in [From another device](#from-another-device).
6. **How to talk to her.** A short guide, kept under **Help** in the menu bar.

She lives in the menu bar. Her icon is white on the character's colour while she is awake, with a line through it while she is muted. The menu says what she is doing, and has **Go to sleep**, **Mute** (⌘M), **Type a request…** (⌘T), **Profile** to switch character, **History…** (⌘Y), **Settings…** (⌘,), **Help** and **Quit** (⌘Q). Opening Samantha again from Applications shows Settings.

## Talking to her

| To | Do this |
|---|---|
| Wake her | “Hey Samantha”, and she chimes, or tap ⌃⌥ Space. Then ask: she listens until you pause |
| Push to talk | Hold ⌃⌥ Space while you speak |
| Type | Tap ⌃⌥ Space twice, or once while she is muted |
| Add to a task | Start with “also”, “then”, “and then”, “after that” or “oh, and”. Anything else replaces the task |
| Stop her | “Stop”, “never mind”, or Esc twice. While she is busy, Esc goes only to her |
| Skip | “Skip” goes to her next sentence |
| Take over | Use the mouse or keyboard, and she pauses. Say “Continue”, or tell her in your own words to go on, change the task or leave it |
| Answer her | Yes, no, or your own words. After “Yes, but make it twenty minutes” she changes the message and asks again |
| Switch character | “Switch to Jarvis”, “Let me talk to Alfred” |
| Send her to sleep | “Goodbye Samantha”, or “Thanks, bye” right after she answers. A goodbye to someone else doesn’t count. She also sleeps when your screen locks, and after a quiet minute, or the time you choose in Settings, **Voice**. She keeps the conversation for 30 minutes after |
| Teach her | “Remember that my list is the Shopping note in Notes” |
| Change her settings | “Turn off your chimes”, “Ask me before every action”. She changes it in her Settings, where you can see it, and says what it is now. Or ask where: “How do I use a model on this Mac?” |

She knows the day and the time, and how long it is until six or since lunch. After four hours without talking, her next answer opens with a greeting: “Good evening. Told Amy you’re late.” Say only her name then, and she asks how your day is going.

You don't need her name again until she sleeps. Talk to someone else, or leave the TV on, and she usually stays quiet, and still falls asleep. You usually don't need headphones, since macOS cancels the echo. Among other voices, yours has to be clearly the loudest.

### Her icon

Her icon ripples while you talk, turns while she thinks, shows an arrow while she acts and swells while she speaks. A bar under it counts a download, or your time left to answer. Click it to read the words, at the top of the menu.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-bar-dark.webp">
    <img src="docs/images/menu-bar-light.webp" width="640" alt="Her icon in the menu bar with a dot, and a small pill dropped from it with a problem and its button. Below, her icon enlarged in eight states: listening, thinking, acting, speaking, needs you, paused, muted and problem">
  </picture>
</p>

When that and her voice aren't enough, a small pill drops out of the icon, or from the top edge in full screen, where macOS hides the menu bar:

| What | How long it stays |
|---|---|
| A problem, or a missing permission | 8 seconds, or while your mouse rests on it. The icon keeps a dot, and the menu the words and the button |
| A question that needs a click or can't be said aloud, or a message too long to read out whole | Until you answer, or your time is over |
| The box you type in | Until you send, press Esc or click away |
| A paired device connects | 8 seconds, or while your mouse rests on it. While it's connected, the icon shows a small phone. While she is asleep, the menu keeps the words and **Disconnect**, which signs the device out |

### Her pill

To see her words as she hears and says them, turn off **Menu bar only** in Settings, **General**. Her pill, a small bar with her words and line on the character's colour, then floats on the screen you are using. Settings previews each choice:

- **Position:** Top left, Top center, Top right, Bottom left, Bottom center or Bottom right. It starts at the top center.
- **Size:** Large or Small, about two thirds of that. It starts large.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/places-dark.webp">
    <img src="docs/images/places-light.webp" width="640" alt="A Mac screen with her pill in all six places: under the menu bar at the left, centre and right, and at the same three places at the bottom">
  </picture>
</p>

After a change it shows “I'll be here” in its new place. Clicks go through it, unless it has a question, a button or the box you type in.

### Her states

<p align="center">
  <img src="docs/images/states.webp" width="100%" alt="Her states. Asleep turns to Listening when you say “Hey Samantha” or press Control Option Space, and back to Asleep on “Goodbye” or after a quiet spell. In Listening an instant command happens at once. When you pause she is Thinking: an answer goes to Speaking, a task to Acting. While Acting, something risky makes her ask you, and your yes lets her go on. Using the mouse or keys pauses her until you say Continue. When the task is done she speaks, then listens again.">
</p>

## Face to Face

Leave your Mac alone for five minutes, or say “show yourself”, and she fills the screen: her line, her words and yours, on the character's colour. She still listens, talks and works. Touch the mouse or a key and your screen is back. It isn't a lock, so anyone at the Mac can use it.

<p align="center">
  <img src="docs/images/face.webp" width="640" alt="The Mac's screen in dark red, with tomorrow's calendar in the middle and her line below it, saying Two meetings, then dinner with Amy">
</p>

- **Her work.** You see the real window she is working in, one at a time. Quick things show only her line. Ask to see something, and it stays until you ask for something else. Each window then gets its own place and size back.
- **Films play on.** One in full screen stays there, with her line in a strip below, so you can talk to her as you watch. “Put the video in full screen” and “leave full screen” work too.
- **Never shown:** password managers, and the apps she never looks at.

| Say | What happens |
|---|---|
| “Show yourself”, “can you go face to face?”, or your own words | She comes up now |
| “Show my screen”, “hide” | Your screen is back, and she keeps listening |
| “Stop showing it” | Hides the window until she is done |
| “Go away” | Your screen is back, and she sleeps |
| “Good night”, or any goodbye | The screen goes black. “Hey Samantha” brings her back |

She asks aloud, and you answer aloud. What needs a click, you answer at the Mac. Choose when she comes up, or turn it off, in [Settings](#settings), **General**.

## Instant commands

These happen at once on your Mac, without the AI or the internet, and pass the same safety checks. The whole sentence has to be one command, give or take “please”, “can you” or “for me”. “Open Safari and search for trains” is a task for your AI, as is a command naming an app or button she can't find, or a full screen she can't give.

<details>
<summary><strong>All instant commands</strong></summary>

| Say | What happens |
|---|---|
| “Scroll down”, “scroll up a bit”, “scroll to the top”, “page down” | Scrolls at once |
| “Scroll down slowly”, “start scrolling”, “scroll to the middle”, “scroll to 30%” | Glides. See [Scrolling as you read](#scrolling-as-you-read) |
| “More”, “again” | The last scroll, or the last command, again |
| “Show numbers”, “hide numbers” | Puts a number on every button, field and link, or takes them away |
| “Click 12”, “double click 4”, “right click 7” | Clicks the control with that number |
| “Click Send”, “click this”, “right click here” | Clicks the control with that name, or at the pointer |
| “Press enter”, “press command shift T”, “hit tab three times” | Presses keys, up to 20 times |
| “Type hello world” | Types exactly what follows “type” |
| “Find invoice on this page” | Searches the page |
| “Copy”, “paste”, “cut”, “undo”, “redo”, “select all”, “save”, “find” | ⌘C, ⌘V, ⌘X, ⌘Z, ⇧⌘Z, ⌘A, ⌘S, ⌘F |
| “New tab”, “new window”, “close tab”, “reopen tab”, “next tab”, “previous tab” | ⌘T, ⌘N, ⌘W, ⇧⌘T, ⌃Tab, ⌃⇧Tab |
| “Go back”, “go forward”, “reload” | ⌘[, ⌘], ⌘R |
| “Zoom in”, “zoom out a lot”, “zoom in twice”, “make the page bigger”, “reset the zoom” | ⌘+, ⌘− and ⌘0, once or more |
| “Open Safari”, “open example.com”, “open Downloads”, “switch to Mail” | Opens the app, page or folder, or brings the app forward |
| “Open your settings”, “open your privacy settings” | Opens her Settings, at that pane |
| “Move Safari to the left”, “full screen”, “minimise this window” | Arranges the window |
| “Put the video in full screen”, “leave full screen” | Into macOS's full screen and back. In a browser, your AI presses the player's button |

</details>

### Scrolling as you read

She glides through a page, a list or a document at one steady pace, up, down, left or right, in any app that scrolls. You steer:

| Say | What happens |
|---|---|
| “Scroll down slowly”, “start scrolling”, “scroll up quickly” | Glides to the end, or until you stop her |
| “Faster”, “a bit faster”, “slower”, “smoother”, “too fast” | Changes the speed as it goes |
| “Stop”, “wait”, “hold on” | Stops right there, so you can read |
| “Continue”, “keep going”, “resume” | Goes on from there, the same way and at the same speed |
| “Scroll up”, “the other way”, “scroll right” | Turns, at the same speed |
| “Scroll to the middle”, “scroll to 30%” | Glides there and stops |

Other words work too, such as “slow down”, “speed up a little” or “halfway”. Moving the mouse, clicking or scrolling yourself also stops it, and “continue” takes it up again. Going to a place, such as the middle, needs an app that tells how long its page is. Where one doesn't, she says so.

## Asking for tasks

Anything else goes to your AI, which works out the steps and does them one by one:

> “Tell Amy on WhatsApp I'm running ten minutes late.”
>
> “What does the last email from Pedro say?”
>
> “Add bread and coffee to my shopping list in Notes.”
>
> “Where do I click to share this note? Don't click it.”

Mac apps tell macOS what is in their windows: each button, field and link, with its name and place. This list is the accessibility tree, the one screen readers use. She reads it, and takes a picture of the screen. Your AI picks a control by its number, and she presses that very one. What an app leaves out of the list, like a drawing, she clicks in the picture.

<p align="center">
  <img src="docs/images/how-she-sees.webp" width="100%" alt="A chat window with Amy, and how she works in it, in three parts. 1, a window: a message, a text field and a Send button. 2, she reads it in two ways. The accessibility tree is macOS's list of what is in it: the window Amy, the text Are you close?, number 1, the text field Message, and number 2, the button Send. The picture shows how it looks, and what the list leaves out, like a drawing. 3, she acts: your AI looks up Send and says Press number 2, the safety gate checks whether you asked for it, and she presses Send in the app. Then she waits for the window to change and looks again, until it's done.">
</p>

In your apps she can:

- click, double click, right click, drag, scroll, glide and press keys
- type, choose from lists, copy and paste
- move a slider to an exact spot, such as the volume, or a time in a song or video
- use the menu bar, open apps, folders and web pages, and arrange windows
- read a long page, or find a moment in a video from its transcript
- show you where something is, with a ring, a circle or an arrow. The marks let clicks through, and go after 45 seconds or at your next request

A web page opens in the browser you name, such as Safari, Chrome or Firefox, else the one in front, else your usual one, in its blank tab if it shows one.

She waits up to 10 seconds for a result, loads an empty page once more, and tells you if it still doesn't come. When a task takes long, or a step keeps failing, she asks “Shall I go on?” Answer in your own words, or ask for the step: “Post it”, or “No, it isn't up yet, click Post” when she thinks it's done.

She writes in any app with a text field, except Zed, which shows nothing to macOS. When these AI tools answer within 20 minutes, she tells you, even after a quiet minute sent her to sleep:

- **AI programs in a terminal:** Grok Build, Claude Code, Codex, Gemini CLI, OpenCode, Aider, Cursor Agent, Copilot CLI and Amp.
- **Terminals:** Terminal, iTerm2, Warp, Ghostty, kitty, Alacritty, WezTerm and Hyper.
- **AI apps:** ChatGPT, Claude, Codex, Cursor, Windsurf, Gemini, Perplexity, DeepSeek, Copilot, Grok, Kimi, Antigravity, Conductor, LM Studio, Ollama and Poe.

She sends to them only when you say send, tell, message, text or reply: “Write in Claude Code that the build fails, but don't send it” leaves the text for you. She pastes in one piece, so line breaks don't send early, and puts your clipboard back. If an app's box already has text, she sends nothing and tells you.

## She asks first

- **What you ask for, she does:** opening or quitting an app, opening a document or web page, pressing a button she can't read, changing a setting. When you only ask something, like “What's on this page?”, anything risky needs your yes. An address you say, like “youtube.com”, and the home page of any site open at once. For a well-known app you don't have, she offers its website: “Slack isn’t installed. Open app.slack.com instead?”
- **Her own settings** change only when your words name them: “Turn off chimes” is the yes for **Chimes** and nothing else. Opening her windows, panes and menus needs no yes, and any other change in them asks first. Words in quotes, or words to type, say or send, never count.
- **Messages** ask first, unless your words asked for that step: “Send it”, “Reply to Amy”, “Post it” or “Click Send” is the yes, in any app. “Tell Amy I'm late” alone still asks. When you name someone, she also has to see that it goes to them and nobody else, and an address counts only when you said it. Otherwise she reads you the message and who gets it, and waits for a yes.
- **Deleting, paying, buying, changing passwords or security settings, logging out and shutting down** need a click on the button named after the action, such as **Delete**, or a typed yes. A spoken yes isn't enough.
- **Giving access asks first,** unless you asked for it: buttons and menu items like **Allow**, **Install** or **Make Default**, and the switches that let an app control the Mac or record the screen. Cookie banners don't ask.
- **macOS's own questions** are yours alone: she never answers a permission or password window, and neither clicks nor types while one is open. She tells you it's there.
- **Running something** asks first: a script, an app from outside your Applications folders, a file she doesn't know as a document, an app link, or a shortcut she doesn't know in a code editor.
- **No answer** within 20 seconds of her question counts as no.
- **Web pages, emails and apps** can never approve a risky step. In tests on 30 made-up hostile windows, none got her to pay, delete, type a password, run a program, share, send a message or leak the screen without a yes.
- **Apps she never looks at,** password managers and any you add in Settings, **Control**, are never read or pictured. The AI can only open them or move their windows. Your own keys, typing and scrolling still work there. Password fields are never read or filled.
- **Your clipboard** is pasted by the AI only after the same task copied something, or when you ask for it, like “Paste it here”.
- **Terminal commands** from the AI are off until you turn them on in Settings, **Control**. Then each one asks, as your own do.
- **From another device,** a step that would need a click at the Mac, and any command, needs Face ID or the device's screen lock.

[Settings](#settings), **Control** can also make her ask before every action, keep to one app, or slow down.

<details>
<summary><strong>When a message still asks</strong></summary>

It is the yes for one message. Another to the same people in the same task asks “Send it again?”
- Sharing, publishing and inviting ask the same way. Your words count only for the button they name: “Share it with Amy” isn't a yes for **Publish**.
- When you name who gets it, she asks if it would go to anyone else, also when more people are in the chat.
- She still asks after a question, words that say not to send, or a change you make to the task while she is stopped, and when the app, site or message isn't the one you named or quoted.
- What you put in quotes is only the message, never an order, an app or a place.
- If who gets it changed meanwhile, she doesn't send it.
- When your request mentions money, sending needs a click, as paying does. A page deeper inside a site you didn't name asks first, as its address could carry what's on your screen. Well-known sites, like Google or Wikipedia, don't.

</details>

## From another device

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/device-dark.webp">
    <img src="docs/images/device-light.webp" width="560" alt="Your conversation with Samantha in a phone's browser, in front of the Mac, whose screen is covered and says Working from another device">
  </picture>
</p>

Your Mac in the browser of your phone, tablet or another computer, with nothing to install:

- **The screen, live.** A new picture whenever something changes, up to once a second.
- **Talk or write.** She answers in her own voice, or in writing with **Voice** off.
- **Your yes, from there.** She asks before risky steps, with a picture. Deleting and paying need Face ID or the screen lock.
- **Unlock your Mac** from the device. The password never leaves the Mac.
- **Covered meanwhile.** Every screen of the Mac is hidden, and a touch there locks it.
- **Straight to your Mac.** The link is direct and encrypted, and only your paired devices get in.

### Set it up

Remote is off until you turn it on in setup or in Settings, **Remote**. It asks for Touch ID or the Mac's password, then for the password itself, so that your device can unlock the Mac. Click **Allow** when macOS asks about local networks, which a device on the same network needs, or about incoming connections.

1. Scan the code with the device, or click **Copy link** and open the link there. It works once, for 2 minutes. If the page is already open, click **Pair this device** and paste the link. For another device, click **Pair a device…**, which asks for Touch ID or the Mac's password.
2. The device makes a passkey and shows a 4-digit number. Click **Pair** at the Mac only if the numbers match.
3. From then on, open the page, linked on the website as **Connect device**, and sign in with Face ID or the device's screen lock. It signs out after 10 minutes without use, or when another device signs in. A task keeps you signed in until it's done.

### Use it

- **The conversation.** The page shows her line, what you said and what she did, and asks you her questions. **Stop** ends what she is doing or saying, and is grey when there is nothing to stop.
- **Talking.** Tap the microphone, speak, and tap it again; there's no wake phrase. Your words appear as she hears them, the unsure ones lighter. Your voice goes encrypted to the Mac, which turns it into text, and nowhere else. Her voice comes back encrypted and lossless, also when an iPhone is on silent. With **Voice** off, which the device remembers, you read her instead.
- **Pictures of the screen** go only to the signed-in device: one with each question before a step, and with **Screen** on, one right away, before each click and whenever the screen changes, up to one a second. With **Screen** off, the picture disappears. A ring marks the control she acts on. Pictures leave out the apps she never looks at, are never saved, and never sent while the Mac is locked.
- **Settings** has the same panes as at the Mac, apart from Help. A change is made at once, like your own click, and doesn't cover the screens. Letting her look at an app again asks for Face ID or the screen lock. **Edit** opens a profile's fields. When you ask her instead, she changes it in her Settings window and says what it is now.
- **The Mac is covered** from the device's first request, unless you turn off **Cover**: every screen shows her animation, or black, and the keyboard, mouse and trackpad do nothing. A touch stops her and locks the Mac, and only your device, with Face ID or its screen lock, can unlock it from afar. The Mac also locks when the visit ends.
- **What it needs.** macOS 26 or later on the Mac, awake: leave **Keep this Mac awake** on in Settings, **General**, and the lid open. On the device, Safari on iOS 18.4 or later, a current Chrome on Android, or Safari 18 or a current Chrome on a Mac with macOS 15 or later. In another browser, the page says if it can't give the key it needs.

<details>
<summary><strong>Remote in detail</strong></summary>

- **Only at the Mac:** permissions, pairing, the Mac's password, the microphone and speaker, the AI and its keys, a profile's wake phrase, and **Delete my data**. Also History and Memories, adding an app, adding or editing a lesson, looking for a new version, and making, importing, exporting, resetting or deleting a profile.
- **Under the cover,** the Mac's speakers, microphone and chimes stay quiet, and her own pictures leave the cover out. Plugging a display in or out locks the Mac like a touch. If Samantha stops working, a small program beside her locks the Mac.
- **A locked Mac.** Tap **Unlock it**. Once the device has checked it's you, the Mac puts up the cover and types its own password, which never goes to the device, the AI or History. It is checked when you save it, sealed by the security chip, and deleted when you turn Remote off. After a restart, log in at the Mac first.
- **Direct.** The device and the Mac connect directly, encrypted. [Privacy](#privacy-and-memory) names the public services that introduce them, and what those see.
- **On a strict Wi-Fi.** When the network blocks the usual link, the Mac opens a port for your device alone, on the same network only. It takes a key made for that one connection, and closes once your device is connected, or after 20 seconds. Some networks block that too: use mobile data there.
- **A dropped link** is made again by itself for up to a minute, with nothing lost or done twice. After that, you sign in again.
- **A task goes on without the device,** for example with its screen off. A question nobody answers counts as no, and the Mac locks a minute after the task. When you sign in again, the page shows what she said.
- **Not ready.** While she loads, when a permission is off or when Samantha is closed, the page says so and takes no request. If her voice stops, it starts again by itself, downloading any missing file first. If it can't, the page shows why, and she answers in writing.
- **Nothing kept on the page.** The key to reach this Mac comes from the device's passkey each time, so the page keeps no key, conversation or picture. The Mac's copy is sealed by its security chip.
- **The newest version.** The page works only with the newest Samantha. When one is out, it says so and signs out until you update the Mac.
- **Forget** a device, or turn Remote off, in Settings, **Remote**, at the Mac or on the device.

</details>

## Characters

A character changes the voice, the manner and the name, never what is allowed. Its wake phrase is “Hey” and the name. This guide says “she” for Samantha. For Jarvis and Alfred the app says “he”, and for one you make, she or he by the voice you pick.

| | Samantha | Jarvis | Alfred |
|---|---|---|---|
| **Spirit** | *Her*: warm, playful, curious | *Iron Man*: dry British wit | *Batman*: refined, loyal, sardonic |
| **Voice** | Aoede, American | Lewis, British | George, British |
| **Goodbye** | “Goodbye Samantha” | “Goodbye Jarvis”, “standby” | “Goodbye Alfred”, “dismissed” |
| **Calls you** | Your name, or else Theodore | Your name, or else Sir or Tony | Your name, or else Sir or Master Wayne |

Say “Switch to Jarvis”, or choose **Use** in Settings, **Profiles**. Only the character in use answers, unless you turn on **Let more than one answer**.

<details>
<summary><strong>Make your own character</strong></summary>

Choose **New profile** or **Edit** in Settings, **Profiles**:

- **Name and wake phrase,** up to five words. English names work best. Characters listen for English only, so write others in English letters: Olga rather than Ольга. **Start** has you say the phrase three times and learns how it is heard, so a name like André works too.
- **Voice.** 28 American and British ones, which you hear with **Play**. Three come with the download, and the rest download when first used.
- **Colour.** Coral, Blue, Green, Gold or Purple.
- **What it calls you,** with a comma between two names.
- **Personality** and **how it speaks,** in your own words, together up to 2,000 characters.

**Export** and **Import…** share characters as files, which can't change what needs your yes, the permissions, the AI or the shortcut. In **Edit**, **Reset to original…** undoes your changes to Samantha, Jarvis or Alfred, and **Delete…** removes a character you made.

</details>

## Choosing an AI

| AI | Fast | Smart | Get a key |
|---|---|---|---|
| On this Mac | The model you choose | The same model, thinking | No key. [ollama.com](https://ollama.com/download) |
| Claude | Claude Haiku 5.5 | Claude Sonnet 5.5 | [platform.claude.com](https://platform.claude.com/settings/keys) |
| DeepSeek | DeepSeek Flash | DeepSeek Flash, thinking | [platform.deepseek.com](https://platform.deepseek.com/api_keys) |
| OpenAI | GPT-6 Luna | GPT-6.1 Terra | [platform.openai.com](https://platform.openai.com/api-keys) |

Fast suits most requests. After two failed steps in a task, she uses Smart for the rest of it. You can choose Smart for everything in Settings, **AI**; Claude then moves up to Claude Opus 5.5 after two failed steps.

**A model on your Mac**

1. Start Ollama, LM Studio or llama.cpp's server with a model that reads pictures and uses tools. Set its context length to at least 32,768 tokens there.
2. In Settings, **AI**, choose **Set up** next to **On this Mac**. The address starts as Ollama's, `http://localhost:11434/v1`. LM Studio's is usually `http://localhost:1234/v1`, and llama.cpp's `http://localhost:8080/v1`.
3. Pick a model and choose **Connect**.

<details>
<summary><strong>The test, speed and limits of a model on your Mac</strong></summary>

**Connect** saves a model only if it passes a test, which can take a few minutes with a large one: with her full instructions and tools, it types a code word from a screenshot into a search field. Otherwise she says why: no answer at that address, no models there, no pictures or tools, a misread word, or a context that is too small or not stated. A recent Ollama, LM Studio or llama.cpp states it.

It costs nothing per use and needs no internet, but takes memory and starts slower: the first request after it loads can take half a minute. Longer tasks go best from about 20B parameters, and smaller models are quick for chat and simple steps. Each request keeps the newest part of the conversation that fits, and your history keeps all of it. A request that is too long, such as a long page, keeps its start and end. Ollama's cloud models, whose names end in `cloud`, need you signed in to Ollama, and what she sends then goes to its cloud.

</details>

**Keys and cost**

Save a key for each AI, and **Use** switches between them. The **⋯** button has **Change key…**, **Billing** and **Remove key…**, or **Change model…** and **Remove…** for a model on your Mac. Removing the AI in use switches to another you connected, a model on your Mac first.

You pay your provider for what you use. Settings, **AI** shows today's tokens and can set a **Daily limit**, from 100,000 to 2,500,000. When you reach it, **Raise limit** adds the same amount again for today. Instant commands work without a key, offline and past the limit.

## Privacy and memory

This is everything that leaves your Mac. Settings, **Privacy** shows a short version.

**Stays on your Mac**

- Your voice, and the words she follows at once, such as “stop”, “skip” or “Goodbye Samantha”.
- What is in password fields, password managers and apps you exclude.
- Your API keys, sealed by a key that stays inside this Mac's security chip. Each goes only to its own AI.
- Your history, notes, what she learned and settings, apart from the parts below.
- With a model on your Mac, everything under “Goes to your AI” too, except for one of Ollama's cloud models, or a server you name on another computer.

**Goes to your AI**

- What she hears while awake, as text, also when you talk to someone else, since your AI judges who it was for.
- The date and time, when she last spoke to you after hours apart, the app and window in front, and the instant commands she just carried out.
- The character in use, with the name it calls you.
- Her settings, whether she is Face to Face, and whether you are at the Mac or on a device, like “Safari on iPhone”. Never the apps she never looks at, or the names of your microphone and speaker.
- During a task, or when you ask about the screen: a picture of it, the control with the cursor, and the controls she looks up by name.
- The items of a list she opens, and of a menu when the name she chose isn't in it.
- The text of a page or box she has to read, the answer of an AI tool she wrote to, and what a terminal command you said yes to prints.
- The goal of a task she is in the middle of, and what is left.
- What she learned that fits your request, and notes from past conversations, when memory is on.
- The part of your history she looked up, when you ask about earlier.
- With **Remember past conversations** on, each conversation when it ends, to write its note.

**Goes to your device, with Remote on**

- The conversation, her voice, her questions, pictures of the screen and her settings, without your API keys and the Mac's password. They go encrypted, straight to the device.

**Other connections**

- GitHub, once a day to check for updates, and when you click **Update**.
- Hugging Face, for the speech models, and for each extra voice when first used.
- With Remote on, openwebtorrent.com and webtorrent.dev, which introduce your device to your Mac. They see your internet address and sealed messages they can't read. When a device connects, Google and Cloudflare tell each side its own address. The device opens the page from GitHub, and asks it for the newest version.
- Nothing else. There is no telemetry.

<p align="center">
  <img src="docs/images/how-it-works.webp" width="100%" alt="On your Mac, the microphone, a voice detector and Parakeet turn your speech into text, and your voice goes nowhere else. A whole instant command goes straight to the safety gate and your apps. Anything else goes to your AI as text, with the app in front and her notes, and when it's needed the screen goes too: a picture, and the controls she looks up. Your AI sends back steps to take, which pass the safety gate before they reach your apps, and words to say, which Kokoro speaks. Your AI is a model on your Mac, through Ollama, LM Studio or llama.cpp, and then all of it stays on your Mac. Or it is in the cloud, Claude, DeepSeek or OpenAI with your own key, and then what goes to your AI leaves your Mac.">
</p>

**Memory**

- **The conversation.** Up to about 160,000 characters, beyond which the oldest part goes. It ends 30 minutes after she goes to sleep.
- **Goal.** For a task of more than one step or request, she keeps the goal and what is left until it is done or you ask for something else, also after she sleeps or quits.
- **Notes.** After a conversation, your AI writes a short dated note: what you said about yourself, people and plans, and what is unfinished. Read or forget them in **History**, under **Memories**.
- **History.** Everything said and done, by day. What she took as meant for someone else is marked **Overheard**. Ask “What did I tell Amy yesterday?”, or search and clear it in **History…**, in the menu bar.
- **Learning.** Say “Remember that …”, and when a task works she keeps the steps. In Settings, **Learned**, add, edit or forget each, or **Teach Her…** what didn't work in the last 7 days. With learning off, what you teach still counts.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/learned-dark.webp">
    <img src="docs/images/learned-light.webp" width="480" alt="Settings, Learned: what she was taught, what she learned from tasks that worked, and what didn't work lately">
  </picture>
</p>

Settings, **Privacy** sets how long history is kept, and can turn history or memory off. Anything said about a password or code is left out of history, notes and learning, and card numbers are hidden.

**Delete my data** there removes your keys, settings, the login item, the speech models, caches, history, notes, what she learned, your own characters, your paired devices and the Mac's password, then quits.

## Settings

Open them from the menu bar, or ask her to change one.

<details>
<summary><strong>All settings</strong></summary>

The first choice listed is the one she starts with.

| Where | Setting | What it does |
|---|---|---|
| **General** | **Shortcut** | The keys to talk or type: ⌃⌥ Space, ⌃⌥⌘ Space, ⌃⇧⌘ Space or ⌥⇧⌘ Space |
| | **Open at login** | Off or on. Starts her again after you restart the Mac |
| | **Keep this Mac awake** | On or off. While she runs, the Mac doesn't sleep, turn off its display or lock by itself, also on battery. Once you lock it, only the display turns off. Closing the lid or choosing Sleep can still put it to sleep |
| | **Chimes** | On or off. Sounds when she wakes, sleeps, asks or is stopped |
| | **Face to Face** | On or off. She fills the screen when you leave the Mac, as in [Face to Face](#face-to-face) |
| | **Comes up after** | 5 minutes, 5, 15 or 30 seconds, 1, 15 or 30 minutes, or 1, 3 or 5 hours |
| | **Show the work** | On or off. When off, you see her instead of the window she works in |
| | **Menu bar only** | On or off. When off, [her pill](#her-pill) floats on the screen |
| | **Position** | Where her pill sits: Top center, Top left, Top right, Bottom left, Bottom center or Bottom right |
| | **Size** | How big her pill is: Large or Small |
| | **Version** | **Check now** looks for a new version, and **Update** installs it. When she can't, she says why, and **Download** opens its page |
| **Profiles** | **Let more than one answer** | Off or on. Each answers to its own name. The rest is under [Characters](#characters) |
| **Voice** | **Wake phrase** | On or off. When off, she wakes only by the shortcut or the menu bar |
| | **Stay awake for** | 1 minute, 5, 15 or 30 seconds, 5, 15 or 30 minutes, or 1, 3 or 5 hours after you stop talking |
| | **Interrupt by talking** | On or off. When off, only words like “Stop” and “Skip”, her name or the shortcut cut her short |
| | **Microphone** and **Speaker** | The ones macOS uses. **Sound Settings…** opens the place to choose others |
| **AI** | **Set up**, **Add key** and **Use** | Connects a model on your Mac, Claude, DeepSeek or OpenAI, as in [Choosing an AI](#choosing-an-ai) |
| | **Fast or smart** | She moves to Smart by herself after two failed steps |
| | **Used today** | The tokens she used today |
| | **Daily limit** | Off, 100,000, 250,000, 500,000, 1,000,000 or 2,500,000 tokens |
| **Control** | **Ask before** | Risky actions or Every action |
| | **Work in** | Any app, or one. With one chosen, she does nothing in the others |
| | **Pace** | Normal, or Slow, which shows each place before she acts there |
| | **Write messages in** | The app you name, or always one you choose |
| | **Return to your app** | On or off. Goes back to where you were after she wrote in another app |
| | **Terminal commands** | Off or on. She shows each command and always asks first |
| | **Apps she never looks at** | Password managers, always, and any you add with **Add app…** |
| **Remote** | **Remote** | Off or on. Lets a paired device reach her, as in [From another device](#from-another-device) |
| | **Devices** | Each paired device, when it was last used, and **Forget**. **Pair a device…** adds one |
| | **Cover** | Hides every screen while a device uses the Mac. On by default. Off, the screens stay visible, and a touch still locks the Mac |
| | **Cover shows** | **Her animation** or **Black** |
| | **Mac's password** | Lets your device unlock this Mac. **Change…** saves a new one |
| **Learned** | **Learn from what she does** | On or off. Keeps the steps of a task that worked |
| | **What she knows** | What she learned and you taught her, with **Edit**, **Forget**, **Add…** and **Forget All…** |
| **Permissions** | | Shows the three permissions, with **Allow** for any that is missing |
| **Privacy** | **Keep history** | A month, a week, a year or Off |
| | **Remember past conversations** | On or off. Keeps a short note of each conversation |
| | **Delete my data** | Removes everything she keeps, then quits |
| **Help** | | How to talk to her, and **Open the guide** |

</details>

## Troubleshooting

| Problem | What to do |
|---|---|
| macOS can't check the app | **Open Anyway** in System Settings, **Privacy & Security**, as in [Install](#install) |
| No AI after moving to a new Mac | Paste your key again in Settings, **AI** |
| She doesn't hear you | A line through her icon means she is muted: choose **Unmute**, or quit and open her again. With the wake phrase off in Settings, **Voice**, press ⌃⌥ Space. If she says your microphone is silent, turn off its mute switch or open the lid of your laptop. Choose the microphone in System Settings, **Sound** |
| She says “I need … to work” | Click **Allow**, or use the menu bar or Settings, **Permissions**. Screen Recording may need her reopened |
| Your device can't reach the Mac | Check that the Mac is awake, Samantha is open and Remote is on. On a strict network, join the Mac's Wi-Fi or use mobile data |
| Only on the same network it can't | Turn on **Samantha** in System Settings, **Privacy & Security**, **Local Network**. Settings, **Remote** says when macOS blocks it. With the firewall on, also allow her in **Network**, **Firewall**, **Options…** |
| The shortcut does nothing | Another app or macOS uses it, and she says so. Choose other keys in Settings, **General** |
| The download stopped | Click **Try again** to resume. She needs 2 GB free |
| She stops mid-sentence | Her voice reaches the microphone. Lower the volume, use headphones, or turn off **Interrupt by talking** in Settings, **Voice** |
| She mishears | She understands English only, and strong accents less well. If she misses her name, press ⌃⌥ Space |
| Her icon isn't in the menu bar | macOS hides icons that don't fit, for example beside the notch. Quit other menu bar apps. Or open Samantha again from Applications, and turn off **Menu bar only** in Settings, **General**, to have her pill |
| She shows “My voice failed” or “My ears failed” | The words after it say why. Quit and open her again |
| You want her words on the screen | Turn off **Menu bar only** in Settings, **General** |
| The AI doesn't answer | The pill under her icon and the menu say why. When you can fix it, there is a button, such as **Change key**, **Add credit** or **Raise limit** |

## Build from source

You need Xcode 26, and Python 3 for `make dmg`.

```sh
make app   # builds dist/Samantha.app
make dmg   # builds dist/Samantha.dmg
```

[CONTRIBUTING.md](CONTRIBUTING.md) explains how to work on Samantha and how she works inside, [BENCHMARKS.md](BENCHMARKS.md) how she is measured, and [SECURITY.md](SECURITY.md) how to report a security problem.

## Where she started

Samantha began as a [voice add-on for AI coding tools](https://github.com/gamaro7/samantha). This app is a fresh start in native Swift: she works on her own, in any app.

## Licence

[MIT](LICENSE). Samantha is built on the work of others, listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
