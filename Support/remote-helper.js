const Mac = (() => {
  const out = message => webkit.messageHandlers.out.postMessage(JSON.stringify(message))
  const links = new Map(), rooms = new Map()
  let number = 0
  const signals = new Link.Signals(() => {})
  new Link.Door(signals, (room, channel) => {
    const link = String(++number)
    links.set(link, channel)
    channel.onText = text => out({heard: {link, text}})
    channel.onBytes = (kind, bytes) => out({bytes: {link, kind, data: Link.base64(bytes)}})
    channel.onClose = () => { if (links.delete(link)) out({closed: {link}}) }
    out({open: {link, room: room.name}})
  })
  return {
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
    close(link) {
      const channel = links.get(link)
      if (!channel) return
      links.delete(link)
      channel.close()
      out({closed: {link}})
    },
    wake() { signals.wake() },
    status() { out({status: {services: signals.connected, refused: signals.refused, links: links.size}}) },
  }
})()
