(() => {
  const SALT = new TextEncoder().encode('samantha link'), PICTURE = 1, VOICE = 2, ASKING = 30000, AWAY = 55000, KEPT = 200
  const app = document.getElementById('app')
  const url = bytes => Link.base64(new Uint8Array(bytes)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '')
  const html = text => esc(String(text ?? ''))
  const state = {mac: 'your Mac', signals: null, channel: null, passkey: null, picture: null, screen: false, question: null, settings: [], phones: [], pane: null, mic: null, clock: null, ending: null, key: null, visit: null, reaching: null, look: ['speaking', '', '']}
  const voice = {context: null, playhead: 0, round: 0, decoding: Promise.resolve(), playing: new Set(), held: false}
  const PANES = {General: 'gear', Profiles: 'people', Voice: 'wave', AI: 'spark', Control: 'cursor', Remote: 'phone', Learned: 'bulb', Permissions: 'lockshield', Privacy: 'hand'}
  const SECONDS_FROM_1970_TO_2001 = 978307200, WAITING = 20000

  const ua = navigator.userAgent
  const system = /iPhone/.test(ua) ? 'iPhone' : /iPad/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1) ? 'iPad' : /Android/.test(ua) ? 'Android' : /Mac/.test(ua) ? 'Mac' : /Windows/.test(ua) ? 'Windows' : 'phone'
  const browser = navigator.brave ? 'Brave' : /EdgA?\/|EdgiOS/.test(ua) ? 'Edge' : /SamsungBrowser/.test(ua) ? 'Samsung Internet' : /Firefox|FxiOS/.test(ua) ? 'Firefox' : /CriOS|Chrome/.test(ua) ? 'Chrome' : /Safari/.test(ua) ? 'Safari' : 'Browser'
  const deviceName = `${browser} on ${system}`

  const logo = (look = 'speaking') => `<canvas data-l="${look}" data-still aria-hidden="true"></canvas>`
  const center = (title, text, more = '') => `<div class="mid2">${logo()}<h3>${html(title)}</h3><p>${html(text)}</p>${more}</div>`
  const button = (id, text, go = true) => `<button class="b${go ? ' go' : ''}" id="${id}">${html(text)}</button>`
  const show = (body, actions = {}) => {
    document.getElementById('locked')?.remove()
    app.innerHTML = body
    for (const [id, act] of Object.entries(actions)) document.getElementById(id)?.addEventListener('click', act)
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
      const hint = document.getElementById('hint')
      if (hint) hint.textContent = 'Your phone hasn’t answered. Restart it, then try again.'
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

  async function connect(secret, name) {
    state.signals ??= new Link.Signals(() => {})
    const room = await Link.Room.of(new Uint8Array(secret), name)
    state.signals.add(room)
    for (let i = 0; i < 50 && !state.signals.connected; i++) await Link.pause(100)
    const channel = await Link.dial(state.signals, room)
    state.signals.remove(room)
    if (!channel) return null
    channel.onText = text => { try { hear(JSON.parse(text)) } catch {} }
    channel.onBytes = (kind, bytes) => {
      if (bytes.length < 4 || !fresh(new DataView(bytes.buffer, bytes.byteOffset).getUint32(0))) return
      if (kind === PICTURE) picture(bytes.subarray(4))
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
      const channel = await connect(visit.key, 'phone')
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

  function unreachable(retry) {
    show(center(`Can’t reach ${state.mac}`, 'Check that Samantha is open with Remote on. A few strict networks block the direct link.', button('again', 'Try again')), {again: retry})
  }

  async function pair(secret) {
    show(center('Pair with this Mac', 'Make a passkey on this phone, then confirm on your Mac.', button('make', 'Make a passkey') + '<span class="hint" id="hint"></span>'), {make: async () => {
      document.getElementById('make').disabled = true
      try {
        const made = await asking(navigator.credentials.create({publicKey: {
          challenge: await hmac(secret, 'pair'),
          rp: {id: location.hostname, name: 'Samantha'},
          user: {id: Link.random(16), name: 'Samantha', displayName: 'Samantha'},
          pubKeyCredParams: [{type: 'public-key', alg: -7}],
          authenticatorSelection: {residentKey: 'required', userVerification: 'required'},
          attestation: 'none',
          extensions: {prf: {eval: {first: SALT}}},
        }}))
        let key = prf(made)
        if (!key) {
          const checked = await asking(navigator.credentials.get({publicKey: {challenge: Link.random(32), rpId: location.hostname, allowCredentials: [{type: 'public-key', id: made.rawId}], userVerification: 'required', extensions: {prf: {eval: {first: SALT}}}}}))
          key = prf(checked)
        }
        if (!key) return show(center('This browser can’t pair', 'It made the passkey but not the key Samantha needs. Try Safari or Chrome.'))
        show(center('Connecting…', `Finding ${state.mac}.`))
        state.channel = await connect(secret, 'invitation')
        if (!state.channel) return unreachable(() => pair(secret))
        state.code = await code(secret, new Uint8Array(made.rawId))
        send({type: 'pair', name: deviceName, clientData: url(made.response.clientDataJSON), attestation: url(made.response.attestationObject), link: url(key)})
      } catch {
        pair(secret)
      }
    }})
  }

  function signIn(why = '') {
    show(center(state.mac === 'your Mac' ? 'Samantha' : state.mac, why || 'Your phone checks it’s you.', button('go', 'Continue') + '<span class="hint" id="hint"></span>'), {go: async () => {
      document.getElementById('go').disabled = true
      try {
        const got = await asking(navigator.credentials.get({publicKey: {challenge: opening(), rpId: location.hostname, userVerification: 'required', extensions: {prf: {eval: {first: SALT}}}}}))
        const key = prf(got)
        if (!key) return show(center('This browser can’t sign in', 'Samantha needs a key from your passkey, and this browser didn’t give one. Try Safari or Chrome.'))
        state.passkey = got.rawId
        show(center('Connecting…', `Finding ${state.mac}.`))
        state.channel = await connect(key, 'phone')
        if (!state.channel) return unreachable(() => signIn())
        state.key = key
        send({type: 'open', passkey: url(got.rawId), clientData: url(got.response.clientDataJSON), authenticatorData: url(got.response.authenticatorData), signature: url(got.response.signature)})
      } catch {
        signIn('That didn’t work. Try again.')
      }
    }})
  }

  async function newer(version) {
    if (!location.hostname.endsWith('.github.io')) return null
    const repository = location.pathname.split('/')[1]
    try {
      const latest = await (await fetch(`https://api.github.com/repos/${location.hostname.split('.')[0]}/${repository}/releases/latest`)).json()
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
          show(center('Update Samantha', `${state.mac} has Samantha ${message.version}. Update it to ${tag} on your Mac, then come back.`))
        }
        break
      }
      case 'offered': return show(center('Confirm on your Mac', `Click Pair on ${state.mac} if it shows this number.`, `<span class="big">${html(state.code)}</span>`))
      case 'paired':
        leave()
        history.replaceState(null, '', location.pathname)
        return signIn('Paired. Your phone checks it’s you each time you open this page.')
      case 'declined': return show(center('Not paired', `Pairing was declined on ${state.mac}.`))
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
      case 'problem': return show(center('That didn’t work', message.text ?? '', button('again', 'Try again')), {again: () => location.reload()})
      case 'state':
        state.look = [message.name ?? 'speaking', message.text ?? '', message.detail ?? '']
        return head(...state.look)
      case 'said': return say(message.name ?? 'her', message.text ?? '')
      case 'question': return question(message)
      case 'settings': state.settings = message.settings ?? []; return editing() || settings(state.pane)
      case 'devices': state.phones = message.devices ?? []; return editing() || settings(state.pane)
      case 'locked': return locked(message)
      case 'hold': return hold(message.on === true)
      case 'silence': return hush()
    }
  }

  function talk() {
    show(`<div class="ptop"><button class="b" id="gear">Settings</button><button class="b" id="out">Sign Out</button></div>
      <div class="pill"><div class="top"><canvas data-l="speaking" aria-hidden="true"></canvas><div class="txt" id="said">${html(`I’m here, on ${state.mac}.`)}</div></div></div>
      <div class="chat" id="chat"></div><div id="asked"></div>
      <div class="tools"><button class="b" id="screen" aria-pressed="${state.screen}">Screen</button><button class="b" id="stop">Stop</button><button class="b" id="skip">Skip</button></div>
      <div class="rec" id="rec" hidden><span>● Recording</span><span id="clock">0:00</span></div>
      <form class="ask" id="ask"><input id="words" autocomplete="off" enterkeyhint="send" aria-label="Ask" placeholder="Ask"><button type="button" class="micb" id="mic" aria-label="Talk" aria-pressed="false"${navigator.mediaDevices ? '' : ' hidden'}>${ic('mic')}</button><button class="b go" id="sendit" hidden>Send</button></form>
      <div class="layer" id="layer" hidden></div>`, {
      gear: () => settings(''),
      out: () => send({type: 'signOut'}),
      mic: () => talking(!state.mic),
      screen: event => { state.screen = !state.screen; event.currentTarget.setAttribute('aria-pressed', state.screen); send({type: 'screen', on: state.screen}) },
      stop: () => send({type: 'stop'}),
      skip: () => send({type: 'skip'}),
    })
    const words = document.getElementById('words')
    words.addEventListener('input', () => {
      document.getElementById('sendit').hidden = !words.value.trim()
      document.getElementById('mic').hidden = !!words.value.trim() || !navigator.mediaDevices
    })
    document.getElementById('ask').addEventListener('submit', event => {
      event.preventDefault()
      const words = document.getElementById('words'), text = words.value.trim()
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
    if (pane === null) return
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
      if (Object.values(fields).some(value => /[“”"]/.test(value))) return document.getElementById('why').textContent = 'Double quotation marks can’t be sent. Use single ones.'
      if (Object.values(fields).some(value => !value.trim())) return document.getElementById('why').textContent = 'A field can’t be left empty here.'
      if (Object.keys(fields).length) send({type: 'edit', name: group, fields})
      settings(paneName)
    })
    for (const item of layer.querySelectorAll('[data-pane]')) item.addEventListener('click', () => settings(item.dataset.pane))
    for (const control of layer.querySelectorAll('[data-id]')) {
      const change = wanted => {
        control.setAttribute('aria-busy', 'true')
        control.disabled = true
        send({type: 'setting', name: control.dataset.id, text: wanted})
        setTimeout(() => state.pane === pane && settings(pane), WAITING)
      }
      if (control.tagName === 'SELECT') control.addEventListener('change', () => change(control.value))
      else control.addEventListener('click', () => change(control.getAttribute('aria-checked') === 'true' ? 'Off' : 'On'))
    }
    for (const button of layer.querySelectorAll('[data-list]')) button.addEventListener('click', () => {
      if (!confirm(`${button.textContent} “${button.dataset.item}”?`)) return
      button.setAttribute('aria-busy', 'true')
      button.disabled = true
      send({type: 'setting', name: button.dataset.list, text: button.dataset.item})
      setTimeout(() => state.pane === pane && settings(pane), WAITING)
    })
    layer.querySelector('#back2')?.addEventListener('click', () => settings(paneName))
    layer.querySelector('#remote-off')?.addEventListener('click', () => {
      if (confirm(`Turn off Remote? This visit ends, and ${state.mac} stops waiting for phones.`)) send({type: 'remoteOff'})
    })
    for (const forget of layer.querySelectorAll('[data-forget]')) forget.addEventListener('click', () => {
      if (confirm(`Forget ${forget.dataset.name}? It can only be paired again at the Mac.`)) send({type: 'forget', id: forget.dataset.forget})
    })
  }

  function rows(pane) {
    const shown = state.settings.filter(setting => setting.pane === pane && !setting.group)
    const groups = [...new Set(state.settings.filter(setting => setting.pane === pane && setting.group).map(setting => setting.group))]
    if (!shown.length && !groups.length) return note(`Waiting for ${html(state.mac)}.`)
    const row = setting => {
      const label = html(setting.label), id = html(`${setting.pane}/${setting.label}`), sub = html(setting.note ?? (setting.isAtMacOnly ? 'Only at the Mac' : ''))
      const off = setting.isDisabled || setting.isAtMacOnly ? ' disabled' : ''
      if (setting.kind === 'toggle') return r(label, sub, `<button class="sw" role="switch" aria-checked="${setting.value === 'On'}" aria-label="${label}" data-id="${id}"${off}></button>`)
      if (setting.kind === 'choice' || setting.kind === 'profile') {
        const options = (setting.options ?? []).map(option => `<option${option === setting.value ? ' selected' : ''}>${html(option)}</option>`).join('')
        return r(label, sub, `<select aria-label="${label}" data-id="${id}"${off}>${options}</select>`)
      }
      return r(label, sub, setting.value === 'Allowed' ? ok('Allowed') : val(html(setting.value || 'Only at the Mac')))
    }
    const list = setting => {
      const id = html(`${setting.pane}/${setting.label}`), items = setting.options ?? []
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
      if (setting.kind === 'choice') return r(label, '', `<select ${at}>${(setting.options ?? []).map(option => `<option${option === setting.value ? ' selected' : ''}>${html(option)}</option>`).join('')}</select>`)
      return r(label, html(setting.note ?? ''), val(was))
    }
    return g(...fields.map(field)) + `<p class="sub" id="why">${html(state.mac)} makes the change in ${html(group)}’s editor, then saves it.</p><div class="acts"><button class="b" id="back2">Cancel</button><button class="b go" id="save">Save</button></div>`
  }

  function remote() {
    const day = seconds => {
      const used = new Date((seconds + SECONDS_FROM_1970_TO_2001) * 1000), midnight = date => new Date(date.toDateString())
      const days = Math.round((midnight(new Date()) - midnight(used)) / 864e5)
      return days === 0 ? 'today' : days === 1 ? 'yesterday' : used.toLocaleDateString()
    }
    const phones = state.phones.map(phone => r(`<span class="who">${ic('phone')}${html(phone.name)}</span>`, phone.here ? 'This phone, connected now' : `Last used ${day(phone.lastUsed)}`,
      `<button class="b" data-forget="${html(phone.id)}" data-name="${html(phone.name)}">Forget</button>`))
    return g(r('Remote', 'Turning it off ends this visit', '<button class="sw" role="switch" aria-checked="true" aria-label="Remote" id="remote-off"></button>'))
      + sh('While a phone uses the Mac') + rows('Remote')
      + sh('Phones') + (phones.length ? g(...phones) : '') + g(r('Pair a new phone', 'Only at the Mac', ''))
  }

  async function talking(on) {
    const clock = document.getElementById('clock')
    if (on) {
      if (!state.channel) return
      finishTalking()
      try {
        state.mic = await navigator.mediaDevices.getUserMedia({audio: {echoCancellation: true, noiseSuppression: true, autoGainControl: true}})
      } catch {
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

  function wake() {
    voice.context ??= new AudioContext()
    if (!voice.held) voice.context.resume()
  }

  function play(bytes) {
    const id = String(new DataView(bytes.buffer, bytes.byteOffset).getUint32(0)), round = voice.round
    voice.decoding = voice.decoding.then(async () => {
      if (!voice.context) throw new Error('the page wasn’t tapped yet, so it may not play sound')
      const sound = await voice.context.decodeAudioData(bytes.slice(4).buffer)
      if (round !== voice.round) return
      const source = voice.context.createBufferSource()
      source.buffer = sound
      source.connect(voice.context.destination)
      source.onended = () => { voice.playing.delete(source); send({type: 'played', id}) }
      voice.playhead = Math.max(voice.playhead, voice.context.currentTime)
      source.start(voice.playhead)
      voice.playhead += sound.duration
      voice.playing.add(source)
    }).catch(error => {
      say('step', `This browser couldn’t play part of her voice: ${error.message}`)
      send({type: 'played', id})
    })
  }

  function hold(on) {
    voice.held = on
    if (on) voice.context?.suspend()
    else voice.context?.resume()
  }

  function hush() {
    voice.round += 1
    for (const source of voice.playing) { source.onended = null; source.stop() }
    voice.playing.clear()
    voice.playhead = 0
  }

  function silence(tracks) {
    state.channel?.speak(null)
    tracks.forEach(track => track.stop())
  }

  function head(look, text, changing = '') {
    const canvas = app.querySelector('.pill canvas'), said = document.getElementById('said')
    if (canvas) canvas.dataset.l = look
    if (!said) return
    said.textContent = text
    if (!changing) return
    const unsure = document.createElement('span')
    unsure.className = 'un'
    unsure.textContent = (text ? ' ' : '') + changing
    said.append(unsure)
  }

  function say(who, text) {
    const chat = document.getElementById('chat')
    if (!chat) return
    const line = document.createElement('p')
    line.className = ['you', 'her', 'step'].includes(who) ? who : 'her'
    line.textContent = text
    chat.append(line)
    line.scrollIntoView({block: 'end'})
  }

  function picture(bytes) {
    if (state.picture) URL.revokeObjectURL(state.picture)
    state.picture = URL.createObjectURL(new Blob([bytes], {type: 'image/jpeg'}))
    const chat = document.getElementById('chat')
    if (!chat) return
    chat.querySelector('img.shot')?.remove()
    const image = document.createElement('img')
    image.className = 'shot'
    image.alt = `A picture of ${state.mac}’s screen`
    image.src = state.picture
    chat.append(image)
    image.scrollIntoView({block: 'end'})
  }

  async function proof(message) {
    try {
      const got = await asking(navigator.credentials.get({publicKey: {challenge: Link.unbase64(message.challenge), rpId: location.hostname, allowCredentials: state.passkey ? [{type: 'public-key', id: state.passkey}] : [], userVerification: 'required'}}))
      return {type: 'answer', id: message.id, yes: true, passkey: url(got.rawId), clientData: url(got.response.clientDataJSON), authenticatorData: url(got.response.authenticatorData), signature: url(got.response.signature)}
    } catch {
      return null
    }
  }

  function locked(message) {
    let layer = document.getElementById('locked')
    if (!message.on) return layer?.remove()
    if (!layer) {
      layer = document.createElement('div')
      layer.id = 'locked'
      layer.className = 'layer'
      document.body.append(layer)
    }
    const unlock = message.challenge ? button('unlock', 'Unlock it') + '<span class="hint" id="hint">Its password stays on your Mac</span>' : ''
    layer.innerHTML = center('Your Mac is locked', message.text ?? '', unlock)
    document.getElementById('unlock')?.addEventListener('click', async event => {
      const pressed = event.currentTarget
      pressed.disabled = true
      const signed = await proof(message)
      if (!signed) return pressed.disabled = false
      pressed.textContent = 'Unlocking…'
      send(signed)
    })
  }

  function question(message) {
    const asked = document.getElementById('asked')
    if (!asked) return
    const shown = Date.now()
    asked.innerHTML = `<div class="card"><b>${html(message.text)}</b>${message.detail ? `<q>${html(message.detail)}</q>` : ''}${message.faceID ? '<span class="hint">Your phone checks it’s you first.</span>' : ''}<div class="acts"><button class="b" id="no">${html(message.choices?.[0] ?? 'No')}</button><button class="b go" id="yes">${html(message.choices?.[1] ?? 'Yes')}</button></div><span class="hint" id="hint"></span></div>`
    const answer = async yes => {
      if (Date.now() - shown < 600) return
      asked.innerHTML = ''
      if (!yes || !message.faceID) return send({type: 'answer', id: message.id, yes})
      send(await proof(message) ?? {type: 'answer', id: message.id, yes: false})
    }
    document.getElementById('yes').addEventListener('click', () => answer(true))
    document.getElementById('no').addEventListener('click', () => answer(false))
  }

  async function start() {
    const dark = matchMedia('(prefers-color-scheme: dark)'), look = () => { document.documentElement.dataset.look = dark.matches ? 'dark' : 'light'; tint() }
    look()
    dark.addEventListener('change', look)
    tick(drawLines)
    const needs = await missing()
    if (needs.length) return show(center('This browser can’t connect', `It lacks ${needs.join(', ')}. Use a current Safari or Chrome.`))
    const invitation = new URLSearchParams(location.hash.slice(1)).get('pair')
    if (invitation) return pair(Link.unbase64(invitation))
    signIn()
  }

  window.addEventListener('pageshow', () => state.signals?.wake())
  for (const gesture of ['click', 'touchend', 'keydown']) document.addEventListener(gesture, wake, true)
  start()
})()
