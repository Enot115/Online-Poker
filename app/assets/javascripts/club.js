(() => {
  if (window.mathPokerLoaded) return
  window.mathPokerLoaded = true
  const get = id => document.getElementById(id)
  let audio, stop, refresh
  const enabled = () => localStorage.getItem('mpMute') !== '1'
  function unlock() {
    if (!enabled() || !window.AudioContext) return
    audio ||= new AudioContext()
    if (audio.state === 'suspended') audio.resume().catch(() => {})
  }
  function play(kind, delay = 0) {
    if (!enabled() || audio?.state !== 'running') return
    const hz = {join:660,leave:260,deal:550,fold:185,check:380,call:500,raise:730,all_in:880,win:1050}[kind] || 420
    const osc = audio.createOscillator(), gain = audio.createGain(), start = audio.currentTime + delay
    osc.type = 'triangle'
    osc.frequency.value = hz
    gain.gain.setValueAtTime(.09,start)
    gain.gain.exponentialRampToValueAtTime(.0001,start+.23)
    osc.connect(gain).connect(audio.destination)
    osc.start(start)
    osc.stop(start+.25)
  }
  document.addEventListener('pointerdown',unlock)
  document.addEventListener('keydown',unlock)
  document.addEventListener('turbo:before-cache',()=>stop?.())
  document.addEventListener('turbo:load',() => {
    stop?.()
    const pulse = get('table-pulse') || get('lobby-pulse')
    if (!pulse) return
    const room = document.querySelector('[data-room]')
    const key = 'mpEvent:' + room?.dataset.room
    const chat = get('room-chat'), toggle = get('sound-toggle')
    function announce() {
      if (!room) return
      const events = [...document.querySelectorAll('[data-event]')]
      const last = sessionStorage.getItem(key)
      if (last !== null) events.filter(e=>+e.dataset.event > +last).slice(0,5).reverse().forEach((e,i)=>play(e.dataset.kind,i*.13))
      if (events.length) sessionStorage.setItem(key, events[0].dataset.event)
    }
    if (room) {
      const label = () => toggle.textContent = enabled() ? '♫ Звук вкл.' : 'Звук выкл.'
      label()
      toggle.onclick = () => {localStorage.setItem('mpMute',enabled()?'1':'0');label();unlock();play('check')}
      get('chat-log').scrollTop = get('chat-log').scrollHeight
      announce()
      chat.onsubmit = async ev => {
        ev.preventDefault()
        const input = chat.elements.body, button = chat.querySelector('[type=submit]')
        if (!input.value.trim() || button.disabled) return
        button.disabled = true
        try {
          const res = await fetch(chat.action,{method:'POST',body:new FormData(chat),headers:{'X-CSRF-Token':document.querySelector('meta[name=csrf-token]').content}})
          if (!res.ok || res.redirected) throw Error()
          input.value = ''
          sync()
        } catch {input.setCustomValidity('Не отправлено. Проверьте соединение и место за столом.');input.reportValidity();input.oninput=()=>input.setCustomValidity('')}
        finally {button.disabled=false}
      }
    }
    let busy=false, again=false, stopped=false
    const url = location.href
    async function sync() {
      if (stopped || document.hidden || !pulse.isConnected) return
      if (busy) {again=true;return}
      busy=true
      try {
        const res = await fetch(url,{cache:'no-store',signal:AbortSignal.timeout(10000)})
        if (!res.ok || stopped || !pulse.isConnected) return
        const doc = new DOMParser().parseFromString(await res.text(),'text/html')
        if (stopped || !pulse.isConnected) return
        if (!room) {
          const list=doc.querySelector('.lobby-main')
          if (list) document.querySelector('.lobby-main').replaceWith(list)
          return
        }
        const next=doc.getElementById('room-state'), old=get('room-state')
        if (!next || +next.dataset.version <= +old.dataset.version) return
        const log=get('chat-log'), bottom=log.scrollHeight-log.scrollTop-log.clientHeight<35
        log.replaceChildren(...doc.getElementById('chat-log').childNodes)
        if (bottom) log.scrollTop=log.scrollHeight
        chat.hidden = !next.dataset.seat
        const actions=doc.getElementById('actions-log')
        if (actions.innerHTML!==get('actions-log').innerHTML || next.dataset.seat!==old.dataset.seat) {
          get('actions-log').replaceWith(actions)
          old.replaceWith(next)
          document.querySelector('.header-balance').replaceWith(doc.querySelector('.header-balance'))
          announce()
        } else old.dataset.version=next.dataset.version
      } catch { /* Reconcile after connectivity returns. */ }
      finally {busy=false;if(again){again=false;sync()}}
    }
    const observer=new MutationObserver(sync)
    observer.observe(pulse,{childList:true,subtree:true,characterData:true})
    const timer=setInterval(sync,room?6500:18000)
    document.addEventListener('visibilitychange',sync)
    window.addEventListener('online',sync)
    stop=()=>{stopped=true;clearInterval(timer);observer.disconnect();document.removeEventListener('visibilitychange',sync);window.removeEventListener('online',sync)}
    sync()
  })
})()
