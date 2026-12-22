(() => {
  if (window.mathPokerLoaded) return
  window.mathPokerLoaded = true
  const get = id => document.getElementById(id)
  let audio, stop
  const enabled = () => localStorage.getItem('mpMute') !== '1'
  // Compare rendered hands, not event numbers: chat and bets also redraw the room.
  function animateCards(previous, view) {
    if (!view?.dataset.handId || document.hidden || matchMedia('(prefers-reduced-motion: reduce)').matches) return
    const fresh = previous?.dataset.handId !== view.dataset.handId
    if (!previous && view.dataset.street !== 'preflop') return

    const hands = [...view.querySelectorAll('.hole-cards')]
    const board = view.querySelector('.community-cards')
    const before = fresh ? 0 : previous.querySelectorAll('.community-cards .playing-card:not(.card-back)').length
    const revealed = [...board.querySelectorAll('.playing-card:not(.card-back)')].slice(before)
    const flip = (card, delay) => {
      card.style.setProperty('--flip-delay', delay + 'ms')
      card.classList.add('card-reveal')
    }
    const boardDelay = fresh ? hands.length * 90 + 300 : 0
    revealed.forEach((card, i) => flip(card, boardDelay + i * 95))

    if (!fresh) {
      // Only cards exposed by the server at showdown may turn face up.
      hands.forEach((hand, i) => {
        const old = previous.querySelector('.hole-cards[data-seat-id="' + hand.dataset.seatId + '"]')
        if (!old?.querySelector('.card-back')) return
        hand.querySelectorAll('.playing-card:not(.card-back)').forEach((card, j) =>
          flip(card, revealed.length * 95 + i * 55 + j * 70))
      })
      return
    }

    // Deal one card per seat on each pass, from the actual center on any screen.
    const center = board.getBoundingClientRect()
    const targets = hands.flatMap((hand, i) => [...hand.children].map((card, j) => ({
      card, box: card.getBoundingClientRect(), delay: (j * hands.length + i) * 45
    })))
    targets.forEach(({card, box, delay}) => {
      card.style.setProperty('--from-x', center.x + (center.width - box.width) / 2 - box.x + 'px')
      card.style.setProperty('--from-y', center.y + (center.height - box.height) / 2 - box.y + 'px')
      card.style.setProperty('--deal-delay', delay + 'ms')
      card.classList.add('card-deal')
      if (!card.classList.contains('card-back')) flip(card, delay + 245)
    })
  }
  function unlock() {
    if (!enabled() || !window.AudioContext) return
    audio ||= new AudioContext()
    if (audio.state === 'suspended') audio.resume().catch(() => {})
  }
  function play(kind, delay = 0) {
    if (!enabled() || audio?.state !== 'running') return
    const hz = {rebuy:795,join:660,leave:260,deal:550,fold:185,check:380,call:500,raise:730,all_in:880,win:1050}[kind] || 420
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
    if (room) room.style.overflowAnchor = 'none'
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
      animateCards(null, get('game-view'))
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
    let leaving = false
    const postSeat = async (target, method, id) => {
      const csrf = document.querySelector('meta[name=csrf-token]').content
      return fetch(target, {method, credentials:'same-origin', headers:{'X-CSRF-Token':csrf},
        body:new URLSearchParams({seat_id:id, lobby:'1'}),signal:AbortSignal.timeout(10000)})
    }
    const heartbeat = async () => {
      const seat = get('room-state')?.dataset.seat
      if (!room || !seat || leaving || !room.isConnected) return
      try {
        const response = await postSeat(room.dataset.heartbeat,'POST',seat)
        if (response.status === 409) sync()
      } catch { /* The next heartbeat retries within the grace period. */ }
    }
    const exitToLobby = async event => {
      const link = event.target.closest('a')
      const seat = get('room-state')?.dataset.seat
      if (!room || !seat || !link || link.origin !== location.origin || link.pathname !== '/' ||
          event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return
      event.preventDefault()
      event.stopImmediatePropagation()
      if (leaving || !confirm('Покинуть стол и перейти в лобби? Остаток стека вернётся на баланс. В раздаче это пас, кроме ALL-IN.')) return
      leaving = true
      try {
        const response = await postSeat(room.dataset.leave,'DELETE',seat)
        if (!response.ok) throw Error()
        location.assign(link.href)
      } catch {
        leaving = false
        alert('Не удалось подтвердить выход. Проверьте соединение и повторите попытку.')
        sync()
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
        renderInPlace(doc)
      } catch { /* Reconcile after connectivity returns. */ }
      finally {busy=false;if(again){again=false;sync()}}
    }
    function renderInPlace(doc) {
      // Snapshot at paint time, not when the request starts: the player may
      // have scrolled during a slow response. Keep space for disappearing controls.
      const x = window.scrollX, y = window.scrollY
      const chatOffset = get('chat-log')?.scrollTop || 0
      try {
        if (!room) {
          const list=doc.querySelector('.lobby-main')
          if (list) {
            document.querySelector('.lobby-main').replaceWith(list)
            document.querySelector('.header-balance').replaceWith(doc.querySelector('.header-balance'))
          }
          return
        }
        const next=doc.getElementById('room-state'), old=get('room-state')
        if (!next || +next.dataset.version < +old.dataset.version) return
        const seatChanged = next.dataset.occupied !== old.dataset.occupied || next.dataset.seat !== old.dataset.seat
        if (!seatChanged && next.dataset.version === old.dataset.version) return
        const log=get('chat-log'), bottom=log.scrollHeight-log.scrollTop-log.clientHeight<35
        log.replaceChildren(...doc.getElementById('chat-log').childNodes)
        log.scrollTop = bottom ? log.scrollHeight : chatOffset
        chat.hidden = !next.dataset.seat
        const actions=doc.getElementById('actions-log')
        if (actions.innerHTML!==get('actions-log').innerHTML || seatChanged) {
          const history = get('actions-log'), historyOffset = history.scrollTop
          history.replaceWith(actions)
          if (historyOffset > 0) actions.scrollTop = historyOffset
          const panel = get('rebuy-box'), replacement = next.querySelector('#rebuy-box')
          const keepDraft = !seatChanged && panel?.open && replacement && panel.dataset.version === replacement.dataset.version
          const focused = keepDraft && document.activeElement === panel.querySelector('#amount')
          if (keepDraft) {
            replacement.open = true
            const amount = replacement.querySelector('#amount')
            if (amount) amount.value = panel.querySelector('#amount')?.value ?? amount.value
          }
          old.replaceWith(next)
          tickTurn()
          animateCards(old.querySelector('#game-view'), get('game-view'))
          if (focused) replacement.querySelector('#amount')?.focus({preventScroll:true})
          document.querySelector('.header-balance').replaceWith(doc.querySelector('.header-balance'))
          announce()
        } else old.dataset.version=next.dataset.version
      } finally {
        if (room && y > 0) {
          const page = document.querySelector('main')
          if (page) page.style.minHeight = Math.max(0, y + innerHeight - (page.getBoundingClientRect().top + scrollY)) + 'px'
        }
        if (scrollY !== y || scrollX !== x) window.scrollTo({top:y,left:x,behavior:'instant'})
      }
    }

    let submitting = false, toastTimer
    function notify(text, error = false) {
      let toast = get('table-notice')
      if (!toast) {
        toast = document.createElement('div')
        toast.id = 'table-notice'
        toast.setAttribute('role','status')
        toast.style.cssText = 'position:fixed;bottom:18px;left:50%;transform:translateX(-50%);z-index:1000;max-width:92vw;width:max-content;padding:12px 18px;border-radius:12px;color:white;font-size:15px;box-shadow:0 6px 24px #0003;pointer-events:none'
        document.body.append(toast)
      }
      toast.style.background = error ? '#882f20' : '#124333'
      toast.textContent = text
      clearTimeout(toastTimer)
      toastTimer = setTimeout(()=>toast.remove(),4000)
    }

    async function submitInPlace(event) {
      const form = event.target
      if (stopped || !pulse.isConnected || !(form instanceof HTMLFormElement) ||
          form.method !== 'post' || new URL(form.action).origin !== location.origin ||
          !form.closest('#room-state,.invite-line,.lobby-main')) return
      event.preventDefault()
      event.stopImmediatePropagation()
      if (submitting) return
      const question = form.dataset.turboConfirm
      if (question && !confirm(question)) return
      const body = new FormData(form)
      submitting = true
      const button = event.submitter
      if (button) button.disabled = true
      try {
        const response = await fetch(form.action, {
          method: 'POST', body, credentials:'same-origin', cache:'no-store',
          headers: {'Accept':'text/html','X-CSRF-Token':document.querySelector('meta[name=csrf-token]').content},
          signal: AbortSignal.timeout(20000)
        })
        if (!response.ok) throw Error()
        const doc = new DOMParser().parseFromString(await response.text(),'text/html')
        if (stopped || !pulse.isConnected) return
        const destination = new URL(response.url)
        if (destination.origin !== location.origin) throw Error()
        if (destination.pathname !== location.pathname) {
          location.assign(destination.href)
          return
        }
        if (!doc.querySelector(room ? '#room-state' : '.lobby-main')) throw Error()
        renderInPlace(doc)
        const message = doc.querySelector('.flash')
        if (message) notify(message.textContent.trim(),message.classList.contains('flash-alert'))
      } catch {
        if (pulse.isConnected && !stopped) {
          notify('Не удалось подтвердить действие. Проверьте состояние стола.', true)
          sync()
        }
      } finally {
        submitting = false
        if (button) button.disabled = false
      }
    }
    window.addEventListener('submit',submitInPlace,true)
    // Every seated browser may request the next deal. The table lock and
    // previous hand id make the operation idempotent across tabs and players.
    let clockNode, due = 0, pendingDeal = false
    async function tickDeal() {
      const node = get('next-deal')
      if (!room || stopped || !pulse.isConnected || !node || leaving) return
      if (node !== clockNode) {
        clockNode = node
        due = Date.now() + Number(node.dataset.delay)
      }
      const seconds = Math.ceil((due - Date.now())/1000)
      const label = seconds > 0 ? 'Следующая раздача через ' + seconds + ' с' : 'Раздаём карты…'
      if (node.textContent !== label) node.textContent = label
      if (seconds > 0 || pendingDeal || submitting) return
      pendingDeal = true
      try {
        const response = await fetch(node.dataset.url, {
          method:'POST', credentials:'same-origin', signal:AbortSignal.timeout(10000),
          headers:{'X-CSRF-Token':document.querySelector('meta[name=csrf-token]').content},
          body:new URLSearchParams({previous_id:node.dataset.hand,seat_id:get('room-state').dataset.seat})
        })
        if (!response.ok || response.redirected) throw Error()
        await sync()
      } catch {
        if (node.isConnected) node.textContent='Повторяем подключение…'
      } finally {
        if (clockNode === node) due = Date.now() + 2500
        pendingDeal = false
      }
    }
    let turnNode, turnDue = 0, retryAt = 0
    function tickTurn() {
      const node = get('turn-clock')
      if (!node || stopped || document.hidden) return
      const now = Date.now()
      if (turnNode !== node) {
        turnNode = node
        turnDue = now + Number(node.dataset.ms)
        retryAt = turnDue
      }
      const left = Math.max(0, turnDue - now)
      const label = Math.ceil(left / 1000) + ' с'
      if (node.textContent !== label) node.textContent = label
      node.style.setProperty('--time-left', (100 * left / Number(node.dataset.limit)) + '%')
      node.classList.toggle('urgent', left <= 5000)
      // The server alone decides when to check or fold.
      if (now >= retryAt && !busy && !submitting) {
        retryAt = now + 2000
        sync()
      }
    }
    const turnClock = room ? setInterval(tickTurn, 150) : null
    if (room) tickTurn()
    const dealClock = room ? setInterval(tickDeal,250) : null
    if (room) tickDeal()
    const observer=new MutationObserver(sync)
    observer.observe(pulse,{childList:true,subtree:true,characterData:true})
    const timer=setInterval(sync,room?6500:18000)
    document.addEventListener('visibilitychange',sync)
    window.addEventListener('online',sync)
    const beat = room ? setInterval(heartbeat,20000) : null
    if (room) {
      document.addEventListener('click',exitToLobby,true)
      document.addEventListener('visibilitychange',heartbeat)
      heartbeat()
    }
    stop=()=>{
      stopped=true
      window.removeEventListener('submit',submitInPlace,true)
      clearTimeout(toastTimer)
      clearInterval(turnClock)
      clearInterval(dealClock)
      get('table-notice')?.remove()
      clearInterval(beat);document.removeEventListener('click',exitToLobby,true);document.removeEventListener('visibilitychange',heartbeat);clearInterval(timer);observer.disconnect();document.removeEventListener('visibilitychange',sync);window.removeEventListener('online',sync)}
    sync()
  })
})()
