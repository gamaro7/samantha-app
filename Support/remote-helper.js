const Mac = (() => {
  const out = message => webkit.messageHandlers.out.postMessage(JSON.stringify(message))
  const door = order => webkit.messageHandlers.door.postMessage(order).catch(() => null)
  const links = new Map(), rooms = new Map()
  const SOUND_SECONDS = 0.1
  const GRAB = `registerProcessor('grab', class extends AudioWorkletProcessor {
    constructor() { super(); this.kept = [] }
    process(inputs) {
      const samples = inputs[0]?.[0]
      if (samples) this.kept.push(samples.slice())
      if (this.kept.length * 128 >= sampleRate * ${SOUND_SECONDS}) { this.port.postMessage(this.kept); this.kept = [] }
      return true
    }
  })`
  let number = 0, hearing = null, context = null, turns = 0
  const signals = new Link.Signals()
  new Link.Door(signals, (room, channel) => {
    const link = String(++number)
    links.set(link, channel)
    channel.onText = text => out({heard: {link, text}})
    channel.onBytes = () => out({bytes: {link}})
    channel.onClose = () => close(link)
    out({open: {link, room: room.name}})
  }, {
    open: () => door({}),
    allow: (user, ports) => door({user, ports}),
    shut: user => door({shut: user}),
  })
  function close(link) {
    const channel = links.get(link)
    if (!channel) return
    if (hearing?.link === link) hear(link, false)
    links.delete(link)
    channel.close()
    out({closed: {link}})
  }

  async function hear(link, on) {
    const turn = ++turns
    hearing?.stop()
    hearing = null
    const voice = links.get(link)?.voice
    if (!on || !voice) return
    if (!context) {
      context = new AudioContext()
      await context.audioWorklet.addModule(URL.createObjectURL(new Blob([GRAB], {type: 'text/javascript'})))
    }
    await context.resume()
    if (turn !== turns) return
    const stream = new MediaStream([voice])
    const source = context.createMediaStreamSource(stream), node = new AudioWorkletNode(context, 'grab'), quiet = context.createGain()
    quiet.gain.value = 0
    source.connect(node).connect(quiet).connect(context.destination)
    node.port.onmessage = event => {
      const blocks = event.data, size = blocks.reduce((total, block) => total + block.length, 0), pcm = new Int16Array(size)
      let at = 0
      for (const block of blocks) for (const sample of block) pcm[at++] = Math.max(-32768, Math.min(32767, Math.round(sample * 32768)))
      out({sound: {link, rate: context.sampleRate, data: Link.base64(new Uint8Array(pcm.buffer))}})
    }
    hearing = {link, stop() { node.port.onmessage = null; source.disconnect(); node.disconnect() }}
  }

  return {
    hear,
    async listen(list) {
      const wanted = new Map(list.map(entry => [entry.room, entry.key]))
      for (const [name, room] of rooms) if (wanted.get(name) !== room.secret) { signals.remove(room); rooms.delete(name) }
      for (const [name, key] of wanted) if (!rooms.has(name)) {
        const room = await Link.Room.of(Link.unbase64(key), name)
        room.secret = key
        rooms.set(name, room)
        signals.add(room)
      }
      out({listening: [...rooms.keys()]})
    },
    send(link, text) { links.get(link)?.send(text) },
    sendBytes(link, kind, data) { links.get(link)?.sendBytes(kind, Link.unbase64(data)) },
    close,
    status() { out({status: {services: signals.connected, refused: signals.refused}}) },
  }
})()
