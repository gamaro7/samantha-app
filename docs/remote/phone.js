(() => {
  const SALT = new TextEncoder().encode('samantha link'), PICTURE = 1, VOICE = 2, ASKING = 30000, AWAY = 55000, KEPT = 200, STUCK = 700, BUSY = ['thinking', 'acting', 'speaking', 'needs']
  const [app, gate, guide] = ['app', 'gate', 'guide'].map(id => document.getElementById(id))
  const url = bytes => Link.base64(new Uint8Array(bytes)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '')
  const html = text => esc(String(text ?? ''))
  const state = {mac: 'your Mac', signals: null, channel: null, passkey: null, picture: null, asking: null, screen: false, settings: [], phones: [], pane: null, mic: null, clock: null, ending: null, key: null, visit: null, reaching: null, look: ['speaking', '', '']}
  const voice = {context: null, isStuck: false, playhead: 0, round: 0, decoding: Promise.resolve(), playing: new Map(), held: false, isOn: localStorage.getItem('voice') !== 'off'}
  const PANES = {General: 'gear', Profiles: 'people', Voice: 'wave', AI: 'spark', Control: 'cursor', Remote: 'phone', Learned: 'bulb', Permissions: 'lockshield', Privacy: 'hand'}
  const SECONDS_FROM_1970_TO_2001 = 978307200, WAITING = 20000

  const ua = navigator.userAgent
  const system = /iPhone/.test(ua) ? 'iPhone' : /iPad/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1) ? 'iPad' : /Android/.test(ua) ? 'Android' : /Mac/.test(ua) ? 'Mac' : /Windows/.test(ua) ? 'Windows' : /CrOS/.test(ua) ? 'Chromebook' : /Linux/.test(ua) ? 'Linux' : 'a device'
  const browser = navigator.brave ? 'Brave' : /EdgA?\/|EdgiOS/.test(ua) ? 'Edge' : /SamsungBrowser/.test(ua) ? 'Samsung Internet' : /Firefox|FxiOS/.test(ua) ? 'Firefox' : /CriOS|Chrome/.test(ua) ? 'Chrome' : /Safari/.test(ua) ? 'Safari' : 'Browser'
  const deviceName = `${browser} on ${system}`

  const button = (id, text, go = true) => `<button class="b${go ? ' go' : ''}" id="${id}">${html(text)}</button>`
  const listen = actions => { for (const [id, act] of Object.entries(actions)) document.getElementById(id).addEventListener('click', act) }
  const card = (look, title, text, {main = '', other = '', hint = '', ...actions} = {}) => {
    gate.hidden = false
    gate.querySelector('canvas').dataset.l = look
    for (const [slot, content] of Object.entries({title: html(title), text: html(text), main, other, hint})) gate.querySelector(`[data-slot=${slot}]`).innerHTML = content
    listen(actions)
  }
  const show = (...view) => {
    app.innerHTML = ''
    card(...view)
  }

  async function hmac(secret, label, more = new Uint8Array()) {
    const key = await crypto.subtle.importKey('raw', secret, {name: 'HMAC', hash: 'SHA-256'}, false, ['sign'])
    const data = new Uint8Array([...new TextEncoder().encode(label), ...more])
    return new Uint8Array(await crypto.subtle.sign('HMAC', key, data))
  }

  async function code(secret, passkey) {
    const mac = await hmac(secret, 'code', passkey)
    return String(new DataView(mac.buffer).getUint32(0) % 10000).padStart(4, '0')
  }

  function opening() {
    const challenge = new Uint8Array(32)
    new DataView(challenge.buffer).setBigUint64(0, BigInt(Date.now()))
    challenge.set(Link.random(24), 8)
    return challenge
  }

  async function asking(request) {
    const late = setTimeout(() => {
      document.getElementById('hint').textContent = 'No answer from your device. Restart it.'
    }, ASKING)
    try { return await request } finally { clearTimeout(late) }
  }

  const prf = credential => credential.getClientExtensionResults?.().prf?.results?.first

  async function missing() {
    const needs = []
    if (!window.isSecureContext || !crypto?.subtle) needs.push('a secure page')
    if (!window.RTCPeerConnection) needs.push('direct links (WebRTC)')
    if (!window.PublicKeyCredential) needs.push('passkeys')
    if (!window.CompressionStream) needs.push('compression streams')
    if (!window.AudioContext) needs.push('Web Audio')
    const capabilities = await PublicKeyCredential?.getClientCapabilities?.().catch(() => null)
    if (capabilities && capabilities['extension:prf'] === false) needs.push('passkey keys (PRF)')
    return needs
  }

  async function connect(secret) {
    state.signals ??= new Link.Signals()
    const room = await Link.Room.of(new Uint8Array(secret))
    state.signals.add(room)
    for (let i = 0; i < 50 && !state.signals.connected; i++) await Link.pause(100)
    const channel = await Link.dial(state.signals, room)
    state.signals.remove(room)
    if (!channel) return null
    channel.onText = text => { try { hear(JSON.parse(text)) } catch {} }
    channel.onBytes = (kind, bytes) => {
      if (bytes.length < 4 || !fresh(new DataView(bytes.buffer, bytes.byteOffset).getUint32(0))) return
      if (kind === PICTURE) {
        send({type: 'played', id: 'picture'})
        picture(bytes.subarray(4))
      }
      if (kind === VOICE) play(bytes.subarray(4))
    }
    channel.onClose = () => closed(channel)
    return channel
  }

  function send(message) {
    const visit = state.visit
    if (visit) {
      message.number = ++visit.sent
      visit.outbox.push(message)
      if (visit.outbox.length > KEPT) visit.outbox.shift()
    }
    state.channel?.send(JSON.stringify(message))
  }

  function fresh(number) {
    const visit = state.visit
    if (number === undefined || !visit) return true
    if (number <= visit.seen) return false
    visit.seen = number
    return true
  }

  function closed(channel) {
    if (state.channel !== channel && state.reaching !== channel) return
    state.channel = state.reaching = null
    channel.close()
    dropped()
  }

  async function dropped() {
    const visit = state.visit
    if (!visit) {
      quiet()
      return signIn('The link to your Mac closed.')
    }
    unmic()
    head('thinking', `Reconnecting to ${state.mac}…`)
    state.signals?.wake()
    for (let wait = 500, until = Date.now() + AWAY; Date.now() < until; wait = Math.min(wait * 2, 4000)) {
      const channel = await connect(visit.key)
      if (state.visit !== visit) return channel?.close()
      if (channel) {
        state.reaching = channel
        return channel.send(JSON.stringify({type: 'resume', token: visit.token, last: visit.seen}))
      }
      await Link.pause(wait)
    }
    state.visit = null
    quiet()
    signIn('The link to your Mac closed.')
  }

  function leave() {
    quiet()
    const channels = [state.channel, state.reaching]
    state.channel = state.reaching = state.visit = null
    channels.forEach(channel => channel?.close())
  }

  const pageOf = address => address.origin + address.pathname.replace(/index\.html$/, '')
  const pageBeside = repository => {
    const [owner, name] = repository.split('/')
    return `https://${owner.toLowerCase()}.github.io/${name}/remote/`
  }
  const HERE = pageOf(location), REPOSITORY_PAGE = REPOSITORY && pageBeside(REPOSITORY)

  const anew = button('new', 'Pair this device', false)

  function invitation(link) {
    try {
      const secret = Link.unbase64(new URLSearchParams(new URL(link).hash.slice(1)).get('pair') ?? '')
      return secret.length === 32 ? secret : null
    } catch {
      return null
    }
  }

  function join() {
    show('speaking', 'Pair this device', '', {
      main: '<form class="ask" id="paste"><input id="link" autocomplete="off" aria-label="Link from your Mac" placeholder="Link from your Mac"><button class="b go">Pair</button></form>',
      other: button('back', 'Back', false),
      back: () => signIn(),
    })
    document.getElementById('paste').addEventListener('submit', event => {
      event.preventDefault()
      const link = document.getElementById('link').value.trim()
      const secret = invitation(link)
      if (!secret) return document.getElementById('hint').textContent = 'That isn’t a pairing link.'
      const page = pageOf(new URL(link)), hash = new URL(link).hash
      if (page === HERE) {
        history.replaceState(null, '', hash)
        return pair(secret)
      }
      if (page === REPOSITORY_PAGE) return location.assign(page + hash)
      document.getElementById('hint').textContent = 'This link is for another page. Open it in your browser.'
    })
  }

  function unreachable(again, check = `Samantha is open on ${state.mac} with Remote on`) {
    show('problem', 'Can’t reach your Mac', `Check that ${check}. On a strict network, join the Mac’s Wi-Fi or use mobile data.`, {main: button('again', 'Try again'), other: anew, again, new: join})
  }

  const verified = (challenge, passkey) => asking(navigator.credentials.get({publicKey: {
    challenge, rpId: location.hostname, allowCredentials: passkey ? [{type: 'public-key', id: passkey}] : [], userVerification: 'required', extensions: {prf: {eval: {first: SALT}}},
  }}))
  const signed = got => ({passkey: url(got.rawId), clientData: url(got.response.clientDataJSON), authenticatorData: url(got.response.authenticatorData), signature: url(got.response.signature)})

  function pair(secret, why = 'Make a passkey on this device, then confirm on your Mac.') {
    show('speaking', 'Pair with your Mac', why, {main: button('make', 'Make a passkey'), make: async () => {
      document.getElementById('make').disabled = true
      try {
        const named = `Samantha, ${deviceName}, ${new Date().toLocaleString([], {dateStyle: 'medium', timeStyle: 'short'})}`
        const made = await asking(navigator.credentials.create({publicKey: {
          challenge: await hmac(secret, 'pair'),
          rp: {id: location.hostname, name: 'Samantha'},
          user: {id: Link.random(16), name: named, displayName: named},
          pubKeyCredParams: [{type: 'public-key', alg: -7}],
          authenticatorSelection: {residentKey: 'required', userVerification: 'required'},
          attestation: 'none',
          extensions: {prf: {eval: {first: SALT}}},
        }}))
        let key = prf(made)
        if (!key) {
          key = prf(await verified(Link.random(32), made.rawId))
        }
        if (!key) return show('problem', 'Can’t pair', 'This browser made the passkey but not the key Samantha needs. Try Safari or Chrome.')
        await offer(secret, made, key)
      } catch {
        pair(secret, 'That didn’t work. Try again.')
      }
    }})
  }

  async function offer(secret, made, key) {
    show('thinking', 'Connecting…', `Finding ${state.mac}.`)
    state.channel = await connect(secret)
    if (!state.channel) return unreachable(() => offer(secret, made, key), 'the code still shows there. It works once, for 2 minutes')
    state.passkey = made.rawId
    state.code = await code(secret, new Uint8Array(made.rawId))
    send({type: 'pair', name: deviceName, clientData: url(made.response.clientDataJSON), attestation: url(made.response.attestationObject), link: url(key)})
  }

  function signIn(why = '') {
    show('speaking', 'Sign in', why || `This device checks it’s you by face, fingerprint or screen lock, then connects straight to ${state.mac}.`, {main: button('go', 'Continue'), other: anew, hint: `${ic('lock')}Direct and encrypted`, new: join, go: async () => {
      document.getElementById('go').disabled = true
      try {
        const got = await verified(opening(), state.passkey)
        const key = prf(got)
        if (!key) return show('problem', 'Can’t sign in', 'Samantha needs a key from your passkey, and this browser didn’t give one. Try Safari or Chrome.')
        state.passkey = got.rawId
        show('thinking', 'Connecting…', `Finding ${state.mac}.`)
        state.channel = await connect(key)
        if (!state.channel) {
          state.passkey = null
          return unreachable(() => signIn())
        }
        state.key = key
        send({type: 'open', name: deviceName, ...signed(got)})
      } catch {
        state.passkey = null
        signIn('That didn’t work. Try again, or pair this device.')
      }
    }})
  }

  async function newer(version) {
    if (!REPOSITORY) return null
    try {
      const latest = await (await fetch(`https://api.github.com/repos/${REPOSITORY}/releases/latest`)).json()
      const tag = String(latest.tag_name ?? '').replace(/^v/, '')
      const parts = text => text.split('.').map(Number)
      const [a, b] = [parts(version), parts(tag)]
      for (let i = 0; i < 3; i++) if ((a[i] ?? 0) !== (b[i] ?? 0)) return (a[i] ?? 0) < (b[i] ?? 0) ? tag : null
    } catch {}
    return null
  }

  async function hear(message) {
    if (!fresh(message.number)) return
    switch (message.type) {
      case 'hello': {
        state.mac = message.name || state.mac
        const tag = await newer(message.version ?? '0')
        if (tag) {
          leave()
          show('needs', 'Update Samantha', `${state.mac} has Samantha ${message.version}. Update it to ${tag} there, then come back.`)
        }
        break
      }
      case 'offered': return show('needs', 'Confirm on your Mac', `Click Pair on ${state.mac} if it shows this number.`, {main: `<span class="big">${html(state.code)}</span>`})
      case 'paired':
        leave()
        history.replaceState(null, '', location.pathname)
        return signIn('Paired. Your device checks it’s you each time you open this page.')
      case 'declined':
        leave()
        return show('problem', 'Not paired', `Pairing was declined on ${state.mac}.`, {main: button('new', 'Pair this device'), new: join})
      case 'signedIn':
        state.visit = {key: state.key, token: message.token, seen: 0, sent: 0, outbox: []}
        state.key = null
        return talk()
      case 'resumed': {
        const visit = state.visit, channel = state.reaching
        if (!visit || !channel) return
        state.reaching = null
        state.channel = channel
        visit.token = message.token
        visit.outbox = visit.outbox.filter(sent => sent.number > (message.last ?? 0))
        for (const sent of visit.outbox) channel.send(JSON.stringify(sent))
        return head(...state.look)
      }
      case 'signedOut':
        leave()
        return signIn(message.text)
      case 'problem':
        leave()
        return show('problem', 'That didn’t work', message.text, {main: button('again', 'Try again'), other: anew, again: () => location.reload(), new: join})
      case 'state':
        state.look = [message.name ?? 'speaking', message.text ?? '', message.detail ?? '']
        ready(message.on !== false)
        return head(...state.look)
      case 'said': return say(message.name ?? 'her', message.text ?? '')
      case 'question': return question(message)
      case 'settings':
        state.settings = message.settings ?? []
        if (!editing()) settings(state.pane)
        return message.text && alert(message.text)
      case 'devices': state.phones = message.devices ?? []; return editing() || settings(state.pane)
      case 'locked': return locked(message)
      case 'hold': return hold(message.on === true)
      case 'silence': return hush()
    }
  }

  function focus() {
    if (matchMedia('(hover: hover) and (pointer: fine)').matches) document.getElementById('words')?.focus()
  }

  function talk() {
    gate.hidden = true
    app.innerHTML = `<div class="ptop"><button class="b" id="gear">Settings</button><b>${html(state.mac)}</b><button class="b" id="out">Sign Out</button></div>
      <div class="pill"><div class="top"><canvas data-l="speaking" aria-hidden="true"></canvas><div class="txt" id="said">I’m here.</div></div></div>
      <div class="chat" id="chat"></div><div id="asked"></div>
      <div class="tools"><button class="b" id="voice" aria-pressed="${voice.isOn}">Voice</button><button class="b" id="screen" aria-pressed="${state.screen}">Screen</button><button class="b" id="stop" disabled>Stop</button></div>
      <form class="ask" id="ask"><input id="words" autocomplete="off" enterkeyhint="send" aria-label="Ask" placeholder="Ask"><div class="rec" id="rec" hidden><span><i>●</i> Recording</span><span id="clock">0:00</span></div><button type="button" class="micb" id="mic" aria-label="Talk" aria-pressed="false"${navigator.mediaDevices ? '' : ' hidden'}>${ic('mic')}</button><button class="b go" id="sendit" hidden>Send</button></form>
      <div class="layer" id="layer" hidden></div>`
    listen({
      gear: () => settings(''),
      out: () => send({type: 'signOut'}),
      mic: () => talking(!state.mic),
      voice: event => {
        voice.isOn = !voice.isOn
        localStorage.setItem('voice', voice.isOn ? 'on' : 'off')
        event.currentTarget.setAttribute('aria-pressed', voice.isOn)
        if (!voice.isOn) skipSound()
      },
      screen: event => {
        state.screen = !state.screen
        event.currentTarget.setAttribute('aria-pressed', state.screen)
        if (!state.screen) hide()
        send({type: 'screen', on: state.screen})
      },
      stop: () => send({type: 'stop'}),
    })
    const words = document.getElementById('words'), chat = document.getElementById('chat')
    new ResizeObserver(() => toEnd(chat)).observe(chat)
    if (state.screen) send({type: 'screen', on: true})
    focus()
    words.addEventListener('input', () => {
      document.getElementById('sendit').hidden = !words.value.trim()
      document.getElementById('mic').hidden = !!words.value.trim() || !navigator.mediaDevices
    })
    document.getElementById('ask').addEventListener('submit', event => {
      event.preventDefault()
      const text = words.value.trim()
      if (!text) return
      words.value = ''
      words.dispatchEvent(new Event('input'))
      say('you', text)
      send({type: 'ask', text})
    })
  }

  function settings(pane) {
    state.pane = pane
    const layer = document.getElementById('layer')
    if (!layer) return
    layer.hidden = pane === null
    if (pane === null) return focus()
    const top = (back, title) => `<div class="ptop"><button class="lnk" id="back">${back}</button><b>${html(title)}</b><span class="lnk"></span></div>`
    const list = `<div class="group list">${Object.entries(PANES).map(([name, icon]) => `<button data-pane="${name}">${ic(icon)}<span>${name}</span><span class="chev">›</span></button>`).join('')}</div>`
    const cut = (pane ?? '').indexOf('/'), paneName = cut < 0 ? pane : pane.slice(0, cut), group = cut < 0 ? '' : pane.slice(cut + 1)
    const body = group ? top(`‹ ${paneName}`, group) + editor(paneName, group) : pane ? top('‹ Settings', pane) + (pane === 'Remote' ? remote() : rows(pane)) : top('Done', 'Settings') + list
    layer.innerHTML = `<div>${body}</div>`
    layer.querySelector('#back').addEventListener('click', () => settings(group ? paneName : pane ? '' : null))
    for (const button of layer.querySelectorAll('[data-edit]')) button.addEventListener('click', () => settings(`${pane}/${button.dataset.edit}`))
    layer.querySelector('#save')?.addEventListener('click', () => {
      const fields = {}
      for (const field of layer.querySelectorAll('[data-field]')) if (field.value !== field.dataset.was) fields[field.dataset.field] = field.value
      if (Object.keys(fields).length) send({type: 'edit', name: group, fields})
      settings(paneName)
    })
    for (const item of layer.querySelectorAll('[data-pane]')) item.addEventListener('click', () => settings(item.dataset.pane))
    const change = (control, id, wanted) => {
      control.setAttribute('aria-busy', 'true')
      control.disabled = true
      send({type: 'setting', name: id, text: wanted})
      setTimeout(() => state.pane === pane && settings(pane), WAITING)
    }
    for (const control of layer.querySelectorAll('[data-id]')) {
      if (control.tagName === 'SELECT') control.addEventListener('change', () => change(control, control.dataset.id, control.value))
      else control.addEventListener('click', () => change(control, control.dataset.id, control.getAttribute('aria-checked') === 'true' ? 'Off' : 'On'))
    }
    for (const button of layer.querySelectorAll('[data-list]')) button.addEventListener('click', () => change(button, button.dataset.list, button.dataset.item))
    layer.querySelector('#back2')?.addEventListener('click', () => settings(paneName))
    layer.querySelector('#remote-off')?.addEventListener('click', () => {
      if (confirm(`Turn off Remote? This visit ends, and ${state.mac} stops waiting for devices.`)) send({type: 'remoteOff'})
    })
    for (const forget of layer.querySelectorAll('[data-forget]')) forget.addEventListener('click', () => {
      if (confirm(`Forget ${forget.dataset.name}? It can only be paired again at the Mac.`)) send({type: 'forget', id: forget.dataset.forget})
    })
  }

  const idOf = setting => html(`${setting.pane}/${setting.label}`)
  const options = setting => (setting.options ?? []).map(option => `<option${option === setting.value ? ' selected' : ''}>${html(option)}</option>`).join('')

  function rows(pane) {
    const shown = state.settings.filter(setting => setting.pane === pane && !setting.group)
    const groups = [...new Set(state.settings.filter(setting => setting.pane === pane && setting.group).map(setting => setting.group))]
    if (!shown.length && !groups.length) return note(`Waiting for ${html(state.mac)}.`)
    const row = setting => {
      const label = html(setting.label), id = idOf(setting), sub = html(setting.note ?? (setting.isAtMacOnly ? 'Only at the Mac' : ''))
      const off = setting.isDisabled || setting.isAtMacOnly ? ' disabled' : ''
      if (setting.kind === 'toggle') return r(label, sub, `<button class="sw" role="switch" aria-checked="${setting.value === 'On'}" aria-label="${label}" data-id="${id}"${off}></button>`)
      if (setting.kind === 'choice' || setting.kind === 'profile') {
        return r(label, sub, `<select aria-label="${label}" data-id="${id}"${off}>${options(setting)}</select>`)
      }
      return r(label, sub, setting.value === 'Allowed' ? ok('Allowed') : val(html(setting.value || 'Only at the Mac')))
    }
    const list = setting => {
      const id = idOf(setting), items = setting.options ?? []
      const item = name => r(html(name), '', `<button class="b" data-list="${id}" data-item="${html(name)}">${html(setting.action)}</button>`)
      return sh(html(setting.label)) + g(...(setting.note ? [r(html(setting.note), '', '')] : []), ...(items.length ? items.map(item) : [r('None', '', '')]))
    }
    let out = '', plain = []
    for (const setting of shown) {
      if (setting.kind !== 'list') { plain.push(row(setting)); continue }
      if (plain.length) out += g(...plain)
      plain = []
      out += list(setting)
    }
    if (plain.length) out += g(...plain)
    if (groups.length) out += g(...groups.map(name => r(html(name), '', `<button class="b" data-edit="${html(name)}">Edit</button>`)))
      + note('New profile, Import, Export, Reset and Delete are only at the Mac.')
    return out + (pane === 'Permissions' ? note('Permissions change only at the Mac, in System Settings.') : '')
  }

  const editing = () => state.pane?.includes('/') === true

  function editor(pane, group) {
    const fields = state.settings.filter(setting => setting.pane === pane && setting.group === group)
    if (!fields.length) return note(`${html(group)} isn’t on ${html(state.mac)} any more.`)
    const field = setting => {
      const label = html(setting.label), was = html(setting.value), at = `data-field="${label}" data-was="${was}" aria-label="${label}"`
      if (setting.kind === 'paragraph') return `<div class="para"><span>${label}</span><textarea ${at} maxlength="2000" rows="6">${was}</textarea></div>`
      if (setting.kind === 'text') return r(label, html(setting.note ?? ''), `<input ${at} value="${was}" autocomplete="off">`)
      if (setting.kind === 'choice') return r(label, '', `<select ${at}>${options(setting)}</select>`)
      return r(label, html(setting.note ?? ''), val(was))
    }
    return g(...fields.map(field)) + `<div class="acts"><button class="b" id="back2">Cancel</button><button class="b go" id="save">Save</button></div>`
  }

  const shape = name => /iPad$/.test(name) ? 'tablet' : /(Mac|Windows|Linux|Chromebook)$/.test(name) ? 'laptop' : 'phone'

  function remote() {
    const day = seconds => {
      const used = new Date((seconds + SECONDS_FROM_1970_TO_2001) * 1000), midnight = date => new Date(date.toDateString())
      const days = Math.round((midnight(new Date()) - midnight(used)) / 864e5)
      return days === 0 ? 'today' : days === 1 ? 'yesterday' : used.toLocaleDateString()
    }
    const phones = state.phones.map(phone => r(`<span class="who">${ic(shape(phone.name))}${html(phone.name)}</span>`, phone.here ? 'This device, connected now' : `Last used ${day(phone.lastUsed)}`,
      `<button class="b" data-forget="${html(phone.id)}" data-name="${html(phone.name)}">Forget</button>`))
    return g(r('Remote', 'Turning it off ends this visit', '<button class="sw" role="switch" aria-checked="true" aria-label="Remote" id="remote-off"></button>'))
      + sh('While a device uses the Mac') + rows('Remote')
      + sh('Devices') + (phones.length ? g(...phones) : '') + g(r('Pair a new device', 'Only at the Mac', ''))
  }

  async function talking(on) {
    const clock = document.getElementById('clock')
    if (on) {
      if (!state.channel) return
      finishTalking()
      soundFor('play-and-record')
      try {
        state.mic = await navigator.mediaDevices.getUserMedia({audio: {echoCancellation: true, noiseSuppression: true, autoGainControl: true}})
      } catch {
        soundFor('playback')
        return say('step', 'This page isn’t allowed to use the microphone.')
      }
      await state.channel?.speak(state.mic.getAudioTracks()[0])
      send({type: 'talk', on: true})
      const started = Date.now()
      state.clock = setInterval(() => {
        const seconds = Math.floor((Date.now() - started) / 1000)
        if (clock) clock.textContent = `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`
      }, 250)
    } else {
      clearInterval(state.clock)
      state.ending = {tracks: state.mic?.getTracks() ?? [], timer: setTimeout(finishTalking, 300)}
      state.mic = null
    }
    showMic(on)
  }

  function showMic(on) {
    const mic = document.getElementById('mic'), rec = document.getElementById('rec'), clock = document.getElementById('clock')
    mic?.classList.toggle('on', on)
    mic?.setAttribute('aria-pressed', String(on))
    if (rec) rec.hidden = !on
    if (clock && !on) clock.textContent = '0:00'
  }

  function finishTalking() {
    const ending = state.ending
    if (!ending) return
    clearTimeout(ending.timer)
    state.ending = null
    send({type: 'talk', on: false})
    silence(ending.tracks)
  }

  function unmic() {
    clearTimeout(state.ending?.timer)
    clearInterval(state.clock)
    silence([...state.ending?.tracks ?? [], ...state.mic?.getTracks() ?? []])
    state.ending = state.mic = null
    showMic(false)
  }

  function quiet() {
    unmic()
    hush()
    hold(false)
  }

  function soundFor(use) { if (navigator.audioSession) navigator.audioSession.type = use }

  const standsStill = () => !voice.held && voice.context.state !== 'running'

  function wake() {
    if (!voice.context) soundFor('playback')
    voice.context ??= new AudioContext()
    if (!standsStill()) return voice.isStuck = false
    if (voice.isStuck) startAgain()
    voice.context.resume().catch(() => {})
  }

  function startAgain() {
    const unheard = [...voice.playing.values()]
    voice.context.close().catch(() => {})
    voice.playing.clear()
    Object.assign(voice, {context: new AudioContext(), isStuck: false, playhead: 0})
    for (const {id, sound} of unheard) sing(id, sound)
  }

  function sing(id, sound) {
    const source = voice.context.createBufferSource()
    source.buffer = sound
    source.connect(voice.context.destination)
    source.onended = () => { if (voice.playing.delete(source)) send({type: 'played', id}) }
    voice.playhead = Math.max(voice.playhead, voice.context.currentTime)
    source.start(voice.playhead)
    voice.playhead += sound.duration
    voice.playing.set(source, {id, sound})
  }

  function play(bytes) {
    const id = String(new DataView(bytes.buffer, bytes.byteOffset).getUint32(0)), round = voice.round
    voice.decoding = voice.decoding.then(async () => {
      if (!voice.isOn) return send({type: 'played', id})
      if (!voice.context) throw new Error('the page wasn’t tapped yet, so it may not play sound')
      const sound = await voice.context.decodeAudioData(bytes.slice(4).buffer)
      if (round !== voice.round) return
      if (!voice.isOn) return send({type: 'played', id})
      sing(id, sound)
      if (standsStill()) retry(round)
    }).catch(error => {
      say('step', `This browser couldn’t play part of her voice: ${error.message}`)
      send({type: 'played', id})
    })
  }

  async function retry(round) {
    const isSilent = () => !voice.isStuck && round === voice.round && voice.playing.size && standsStill()
    await Link.pause(STUCK)
    if (!isSilent()) return
    voice.context.resume().catch(() => {})
    await Link.pause(STUCK)
    if (!isSilent()) return
    voice.isStuck = true
    say('step', 'Tap anywhere to hear her.')
  }

  function hold(on) {
    voice.held = on
    if (on) voice.context?.suspend()
    else voice.context?.resume()
  }

  function hush() {
    voice.round += 1
    endSound()
  }

  function skipSound() { for (const {id} of endSound()) send({type: 'played', id}) }

  function endSound() {
    const unheard = [...voice.playing.values()]
    for (const source of voice.playing.keys()) { source.onended = null; source.stop() }
    voice.playing.clear()
    voice.playhead = 0
    return unheard
  }

  function silence(tracks) {
    state.channel?.speak(null)
    tracks.forEach(track => track.stop())
    if (tracks.length) soundFor('playback')
  }

  function ready(isReady) {
    const words = document.getElementById('words')
    if (!words || words.disabled !== isReady) return
    if (!isReady && state.mic) talking(false)
    for (const id of ['words', 'mic', 'sendit']) document.getElementById(id).disabled = !isReady
    if (isReady) focus()
  }

  function head(look, text, changing = '') {
    const canvas = app.querySelector('.pill canvas'), said = document.getElementById('said')
    if (canvas) canvas.dataset.l = look
    if (!said) return
    document.getElementById('stop').disabled = !BUSY.includes(look)
    const unsure = document.createElement('span')
    unsure.className = 'un'
    unsure.textContent = changing && (text ? ' ' : '') + changing
    said.replaceChildren(text, unsure)
    toEnd(said)
  }

  function say(who, text) {
    const chat = document.getElementById('chat')
    if (!chat) return
    const line = document.createElement('p')
    line.className = ['you', 'her', 'step'].includes(who) ? who : 'her'
    line.textContent = text
    chat.append(line)
    toEnd(chat)
  }

  function toEnd(list) { list.scrollTop = list.scrollHeight }

  function picture(bytes) {
    if (state.screen) draw(bytes)
    else state.asking = bytes
  }

  function drop(image) {
    if (!image) return
    image.remove()
    URL.revokeObjectURL(image.src)
  }

  function hide() {
    state.picture = null
    drop(document.querySelector('.shot'))
  }

  function asked() {
    document.getElementById('asked')?.replaceChildren()
    if (!state.screen) hide()
  }

  async function draw(bytes) {
    const image = new Image(), chat = document.getElementById('chat')
    if (!chat) return
    image.className = 'shot'
    image.alt = `A picture of ${state.mac}’s screen`
    image.decoding = 'sync'
    image.src = URL.createObjectURL(new Blob([bytes], {type: 'image/jpeg'}))
    state.picture = image
    await image.decode()
    if (state.picture !== image) return URL.revokeObjectURL(image.src)
    const old = chat.querySelector('.shot'), isAtEnd = chat.scrollHeight - chat.scrollTop - chat.clientHeight < 40
    if (old && !isAtEnd) old.before(image)
    else chat.append(image)
    drop(old)
    if (isAtEnd) toEnd(chat)
  }

  async function proof(message) {
    try {
      return {type: 'answer', id: message.id, yes: true, ...signed(await verified(Link.unbase64(message.challenge), state.passkey))}
    } catch {
      return null
    }
  }

  function locked(message) {
    if (!message.on) return gate.hidden = Boolean(state.visit)
    unmic()
    asked()
    card('speaking', 'Your Mac is locked', message.text, message.challenge ? {main: button('unlock', 'Unlock it'), hint: 'Its password stays on your Mac', unlock: async event => {
      const pressed = event.currentTarget
      pressed.disabled = true
      const signed = await proof(message)
      if (!signed) return pressed.disabled = false
      pressed.textContent = 'Unlocking…'
      send(signed)
    }} : {})
  }

  function question(message) {
    const place = document.getElementById('asked')
    if (!place) return
    if (state.asking) draw(state.asking)
    state.asking = null
    const shown = Date.now()
    place.innerHTML = `<div class="card"><b>${html(message.text)}</b>${message.detail ? `<q>${html(message.detail)}</q>` : ''}${message.faceID ? '<span class="hint">Your device checks it’s you first.</span>' : ''}<div class="acts"><button class="b" id="no">${html(message.choices?.[0] ?? 'No')}</button><button class="b go" id="yes">${html(message.choices?.[1] ?? 'Yes')}</button></div></div>`
    const answer = async yes => {
      if (Date.now() - shown < 600) return
      asked()
      if (!yes || !message.faceID) return send({type: 'answer', id: message.id, yes})
      send(await proof(message) ?? {type: 'answer', id: message.id, yes: false})
    }
    document.getElementById('yes').addEventListener('click', () => answer(true))
    document.getElementById('no').addEventListener('click', () => answer(false))
  }

  async function start() {
    tick(drawLines)
    for (const row of guide.querySelectorAll('[data-ic]')) row.insertAdjacentHTML('afterbegin', ic(row.dataset.ic))
    document.getElementById('how').addEventListener('click', () => guide.showModal())
    guide.addEventListener('click', event => event.target === guide && guide.close())
    const needs = await missing()
    if (needs.length) return show('problem', 'Can’t connect', `This browser lacks ${needs.join(', ')}. Use a current Safari or Chrome.`)
    const secret = invitation(location.href)
    if (secret) pair(secret)
    else signIn()
  }

  window.addEventListener('hashchange', () => { if (invitation(location.href)) location.reload() })
  window.addEventListener('pageshow', () => state.signals?.wake())
  for (const gesture of ['click', 'touchend', 'keydown']) document.addEventListener(gesture, wake, true)
  start()
})()
