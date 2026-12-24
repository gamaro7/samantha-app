const Link = (() => {
  const TRACKERS = ['wss://tracker.openwebtorrent.com', 'wss://tracker.webtorrent.dev']
  const ICE = {iceServers: [{urls: ['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478']}]}
  const LINKS = 4, CALLERS = 4, DIAL = 12, PATIENCE = 2000, AGAIN = 2000, PARTING = 2000, GATHERING = 2500, FRESH = 60000, BEAT = 50000, CHUNK = 16000, UNFINISHED = 16e6, FRAME = 1009
  const HOST = /^(a=candidate:\S+ \d+ udp \d+ )\S+ (\d+)( typ host.*)$/gmi
  const encoder = new TextEncoder(), decoder = new TextDecoder()
  const latin = bytes => { let text = ''; for (let i = 0; i < bytes.length; i += 4096) text += String.fromCharCode(...bytes.subarray(i, i + 4096)); return text }
  const random = count => crypto.getRandomValues(new Uint8Array(count))
  const base64 = bytes => btoa(latin(bytes))
  const unbase64 = text => Uint8Array.from(atob(text.replaceAll('-', '+').replaceAll('_', '/')), c => c.charCodeAt(0))
  const pause = ms => new Promise(go => setTimeout(go, ms))
  const squeeze = async (bytes, smaller) => new Uint8Array(await new Response(new Blob([bytes]).stream().pipeThrough(smaller ? new CompressionStream('deflate-raw') : new DecompressionStream('deflate-raw'))).arrayBuffer())

  async function derive(secret, label, length) {
    const base = await crypto.subtle.importKey('raw', secret, 'HKDF', false, ['deriveBits'])
    return new Uint8Array(await crypto.subtle.deriveBits({name: 'HKDF', hash: 'SHA-256', salt: new Uint8Array(), info: encoder.encode(label)}, base, length * 8))
  }

  class Room {
    static async of(secret, name) {
      const room = new Room()
      room.name = name
      room.hash = latin(await derive(secret, 'samantha room', 20))
      room.key = await crypto.subtle.importKey('raw', await derive(secret, 'samantha signal', 32), 'AES-GCM', false, ['encrypt', 'decrypt'])
      return room
    }

    async seal(body) {
      const iv = random(12), plain = await squeeze(encoder.encode(JSON.stringify(body)), true)
      const box = new Uint8Array(await crypto.subtle.encrypt({name: 'AES-GCM', iv, additionalData: encoder.encode(this.hash)}, this.key, plain))
      const all = new Uint8Array(12 + box.length)
      all.set(iv)
      all.set(box, 12)
      return base64(all)
    }

    async open(text) {
      const all = unbase64(text)
      const plain = await crypto.subtle.decrypt({name: 'AES-GCM', iv: all.slice(0, 12), additionalData: encoder.encode(this.hash)}, this.key, all.slice(12))
      return JSON.parse(decoder.decode(await squeeze(new Uint8Array(plain), false)))
    }
  }

  class Signals {
    constructor() {
      this.heard = () => {}
      this.peer = '-SM0001-' + latin(random(12).map(b => 97 + b % 26))
      this.rooms = new Map()
      this.sockets = new Map()
      this.waiting = new Map()
      this.refused = 0
      for (const url of TRACKERS) this.join(url)
    }

    get connected() { return [...this.sockets.values()].filter(socket => socket.readyState === 1).length }

    add(room) {
      this.rooms.set(room.hash, room)
      for (const socket of this.sockets.values()) this.announce(socket, room, {event: 'started'})
    }

    remove(room) {
      this.rooms.delete(room.hash)
      for (const socket of this.sockets.values()) this.announce(socket, room, {event: 'stopped'})
    }

    join(url) {
      const socket = new WebSocket(url)
      let beat
      this.sockets.set(url, socket)
      socket.onopen = () => {
        for (const room of this.rooms.values()) this.announce(socket, room, {event: 'started'})
        beat = setInterval(() => { for (const room of this.rooms.values()) this.announce(socket, room) }, BEAT)
      }
      socket.onmessage = event => this.receive(socket, event.data)
      socket.onclose = () => {
        clearInterval(beat)
        if (this.sockets.get(url) === socket) setTimeout(() => this.sockets.get(url) === socket && this.join(url), 3000)
      }
    }

    wake() {
      const sockets = [...this.sockets]
      this.sockets.clear()
      for (const [url, socket] of sockets) {
        try { socket.close() } catch {}
        this.join(url)
      }
    }

    announce(socket, room, more = {}) {
      if (socket.readyState === 1) socket.send(JSON.stringify({action: 'announce', info_hash: room.hash, peer_id: this.peer, uploaded: 0, downloaded: 0, left: 1, numwant: 0, offers: [], ...more}))
    }

    async receive(socket, data) {
      let message
      try { message = JSON.parse(data) } catch { return }
      const room = this.rooms.get(message.info_hash), sealed = message.offer?.sdp ?? message.answer?.sdp
      if (!room || !sealed || message.peer_id === this.peer || typeof sealed !== 'string' || sealed.length > 64000) return
      let body
      try { body = await room.open(sealed) } catch { this.refused++; return }
      if (message.answer) return this.waiting.get(message.offer_id)?.(body)
      const reply = async answer => this.announce(socket, room, {to_peer_id: message.peer_id, offer_id: message.offer_id, answer: {type: 'answer', sdp: await room.seal(answer)}})
      this.heard(room, body, reply)
    }

    async call(room, body, seconds) {
      const id = latin(random(20).map(b => 97 + b % 26)), sdp = await room.seal(body)
      const answered = new Promise(go => this.waiting.set(id, go))
      const offer = () => { for (const socket of this.sockets.values()) this.announce(socket, room, {numwant: 1, offers: [{offer_id: id, offer: {type: 'offer', sdp}}]}) }
      offer()
      const again = setInterval(offer, AGAIN)
      const answer = await Promise.race([answered, pause(seconds * 1000)])
      clearInterval(again)
      this.waiting.delete(id)
      return answer
    }
  }

  const gathered = connection => Promise.race([new Promise(go => {
    const check = () => connection.iceGatheringState === 'complete' && go()
    connection.addEventListener('icegatheringstatechange', check)
    check()
  }), pause(GATHERING)])

  class Channel {
    constructor(channel, connection) {
      this.channel = channel
      this.connection = connection
      this.parts = new Map()
      this.unfinished = 0
      channel.binaryType = 'arraybuffer'
      channel.onmessage = event => typeof event.data === 'string' ? this.onText?.(event.data) : this.piece(new Uint8Array(event.data))
      channel.onclose = () => this.onClose?.()
      connection.addEventListener('connectionstatechange', () => ['disconnected', 'failed', 'closed'].includes(connection.connectionState) && this.onClose?.())
    }

    get open() { return this.channel.readyState === 'open' }

    get voice() { return this.connection.voice ?? null }

    speak(track) { return this.connection.getTransceivers().find(each => each.sender && each.receiver.track?.kind === 'audio')?.sender.replaceTrack(track) }

    send(text) { if (this.open) this.channel.send(text) }

    sendBytes(kind, bytes) {
      if (!this.open) return
      const id = random(4), count = Math.max(1, Math.ceil(bytes.length / CHUNK))
      for (let index = 0; index < count; index++) {
        const part = bytes.subarray(index * CHUNK, (index + 1) * CHUNK), frame = new Uint8Array(9 + part.length)
        frame[0] = kind
        frame.set(id, 1)
        new DataView(frame.buffer).setUint16(5, index)
        new DataView(frame.buffer).setUint16(7, count)
        frame.set(part, 9)
        this.channel.send(frame)
      }
    }

    piece(frame) {
      if (frame.length < 9) return
      const view = new DataView(frame.buffer, frame.byteOffset), key = latin(frame.subarray(0, 5)), index = view.getUint16(5), count = view.getUint16(7)
      this.unfinished += frame.length + FRAME
      if (this.unfinished > UNFINISHED) return this.close()
      const parts = this.parts.get(key) ?? []
      parts[index] = frame.subarray(9)
      this.parts.set(key, parts)
      if (parts.filter(Boolean).length < count) return
      this.parts.delete(key)
      this.unfinished -= parts.reduce((total, part) => total + part.length + 9 + FRAME, 0)
      const size = parts.reduce((total, part) => total + part.length, 0), whole = new Uint8Array(size)
      let at = 0
      for (const part of parts) { whole.set(part, at); at += part.length }
      this.onBytes?.(frame[0], whole)
    }

    close() {
      const end = () => this.connection.close()
      this.onText = this.onBytes = null
      if (!this.open) return end()
      this.channel.addEventListener('close', end)
      this.channel.close()
      setTimeout(end, PARTING)
    }
  }

  const either = tries => new Promise(go => {
    let left = tries.length, winner = null
    for (const each of tries) each.then(channel => {
      left--
      if (winner) return channel?.close()
      if (channel || !left) go(winner = channel)
    })
  })

  let isNearFirst = false

  async function dial(signals, room) {
    let isOver = false
    const [answered, answers] = (() => { let go; return [new Promise(done => { go = done }), isAnswered => go(isAnswered)] })()
    const straight = call(signals, room, ICE, LINKS, {}, answers)
    const near = (isNearFirst ? Promise.resolve(true) : answered.then(isAnswered => isAnswered && pause(PATIENCE).then(() => true)))
      .then(isAnswered => isAnswered && !isOver ? callNear(signals, room) : null)
      .catch(() => null)
    const channel = await either([straight, near])
    isOver = true
    if (channel) near.then(other => { isNearFirst = other === channel })
    return channel
  }

  async function callNear(signals, room) {
    const place = await signals.call(room, {kind: 'near', at: Date.now(), id: base64(random(12))}, DIAL)
    if (place?.kind !== 'near' || !Array.isArray(place.hosts)) return null
    const iceServers = place.hosts.map(host => ({urls: `turn:${host}:${place.port}?transport=tcp`, username: place.user, credential: place.pass}))
    return call(signals, room, {iceServers, iceTransportPolicy: 'relay'}, 1, {near: place.user}, () => {})
  }

  async function call(signals, room, how, links, more, answers) {
    const connections = Array.from({length: links}, () => new RTCPeerConnection(how))
    connections.forEach(connection => connection.addTransceiver('audio', {direction: 'sendonly'}))
    const channels = connections.map(connection => connection.createDataChannel('samantha', {ordered: true}))
    await Promise.all(connections.map(async connection => { await connection.setLocalDescription(); await gathered(connection) }))
    const answer = await signals.call(room, {kind: 'offer', at: Date.now(), sdps: connections.map(connection => connection.localDescription.sdp), ...more}, DIAL)
    answers(!!answer)
    if (!answer || answer.kind !== 'answer' || !Array.isArray(answer.sdps)) { connections.forEach(connection => connection.close()); return null }
    await Promise.all(answer.sdps.slice(0, links).map((sdp, index) => typeof sdp === 'string' && connections[index].setRemoteDescription({type: 'answer', sdp}).catch(() => {})))
    const opened = await Promise.race([
      Promise.any(channels.map(channel => new Promise((go, fail) => { channel.onopen = () => go(channel); channel.onclose = fail }))).catch(() => null),
      pause(DIAL * 1000).then(() => null),
    ])
    connections.forEach((connection, index) => channels[index] !== opened && connection.close())
    return opened ? new Channel(opened, connections[channels.indexOf(opened)]) : null
  }

  class Door {
    constructor(signals, opened, near) {
      this.signals = signals
      this.opened = opened
      this.near = near
      this.pending = new Set()
      this.seen = new Map()
      signals.heard = (room, body, reply) => this.knock(room, body, reply)
    }

    async knock(room, body, reply) {
      const now = Date.now()
      for (const [id, call] of this.seen) if (call.until < now) this.seen.delete(id)
      const isNear = body?.kind === 'near'
      if (!isNear && !(body?.kind === 'offer' && Array.isArray(body.sdps)) || typeof body.at !== 'number' || Math.abs(now - body.at) > FRESH) return
      const id = (isNear ? String(body.id) : body.sdps.join('').slice(-64)) + body.at, known = this.seen.get(id)
      if (known?.answer) return reply(known.answer)
      if (known || this.pending.size >= CALLERS) return
      const call = {until: body.at + 2 * FRESH, answer: null}
      this.seen.set(id, call)
      if (isNear) {
        const place = await this.near.open()
        if (place) await reply(call.answer = {kind: 'near', ...place})
        return
      }
      const caller = {}, how = body.near ? {} : ICE
      this.pending.add(caller)
      setTimeout(() => this.pending.delete(caller), 10000)
      const connections = []
      const sdps = await Promise.all(body.sdps.slice(0, LINKS).map(async sdp => {
        const connection = new RTCPeerConnection(how)
        connection.ontrack = event => { if (event.track.kind === 'audio') connection.voice = event.track }
        connections.push(connection)
        connection.ondatachannel = event => {
          if (body.near) this.near.shut(body.near)
          if (event.channel.label !== 'samantha' || caller.taken) return connection.close()
          event.channel.binaryType = 'arraybuffer'
          event.channel.onmessage = first => {
            if (caller.taken) return connection.close()
            caller.taken = true
            connections.filter(other => other !== connection).forEach(other => other.close())
            this.pending.delete(caller)
            this.opened(room, new Channel(event.channel, connection))
            event.channel.onmessage(first)
          }
        }
        try {
          await connection.setRemoteDescription({type: 'offer', sdp: String(sdp)})
          await connection.setLocalDescription()
          await gathered(connection)
          return connection.localDescription.sdp
        } catch { return '' }
      }))
      setTimeout(() => {
        if (caller.taken) return
        if (body.near) this.near.shut(body.near)
        connections.forEach(connection => connection.close())
      }, 10000)
      const host = body.near && await this.near.allow(body.near, sdps.flatMap(sdp => [...sdp.matchAll(HOST)].map(found => Number(found[2]))))
      call.answer = {kind: 'answer', sdps: host ? sdps.map(sdp => sdp.replace(HOST, `$1${host} $2$3`)) : sdps}
      await reply(call.answer)
    }
  }

  return {Room, Signals, Door, dial, base64, unbase64, random, pause}
})()
