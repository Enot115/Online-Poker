(() => {
  if (window.mathPokerLoaded) return
  window.mathPokerLoaded = true
  const get = id => document.getElementById(id)
  function previewKit(dialog) {
    dialog.querySelector('.sample-felt').dataset.felt = get('felt_style').value
    dialog.querySelector('.sample-deck').dataset.deck = get('deck_style').value
  }
  document.addEventListener('change', event => {
    const fitting = event.target.closest('#fitting')
    if (fitting) previewKit(fitting)
  })
  document.addEventListener('click', async event => {
    const button = event.target.closest('[data-open-dialog]')
    if (button) {
      const dialog = get(button.dataset.openDialog)
      if (button.dataset.slot) {
        get(button.dataset.slot).value = button.dataset.value
        previewKit(dialog)
      }
      dialog.showModal()
    }
    if (event.target.id === 'copy-club') {
      const input = get('club-address')
      try {
        await navigator.clipboard.writeText(input.value)
        event.target.textContent = 'Ссылка скопирована'
      } catch {
        input.focus()
        input.select()
        event.target.textContent = 'Скопируйте выделенную ссылку'
      }
    }
  })
  let audio, stop
  const enabled = () => localStorage.getItem('mpMute') !== '1'
  const reduced = matchMedia('(prefers-reduced-motion: reduce)')
  const motion = () => !reduced.matches && localStorage.getItem('mpStill') !== '1'
  const chair = (view, id) => view.querySelector('[data-chair="' + id + '"]')
  const labels = {check:'CHECK', call:'CALL', raise:'RAISE', fold:'FOLD', all_in:'ALL-IN'}
  function offset(from, to) {
    const a = from.getBoundingClientRect(), b = to.getBoundingClientRect()
    return (a.left + a.width/2 - b.left - b.width/2) + 'px ' +
      (a.top + a.height/2 - b.top - b.height/2) + 'px'
  }
  function temporary(parent, style, text, frames, duration, delay = 0) {
    const node = document.createElement('span')
    node.className = 'table-effect ' + style
    node.setAttribute('aria-hidden', 'true')
    node.textContent = text
    parent.append(node)
    const anim = node.animate(frames, {duration, delay, fill:'backwards', easing:'ease-out'})
    anim.oncancel = anim.onfinish = () => node.remove()
  }
  function bubble(seat, text, style, delay = 0) {
    temporary(seat, 'seat-pop ' + style, text, [
      {opacity:0,translate:'0 10px',scale:.7},
      {opacity:1,translate:'0 0',scale:1.08,offset:.15},
      {opacity:1,translate:'0 -3px',scale:1,offset:.78},
      {opacity:0,translate:'0 -14px'}
    ], 1250, delay)
  }
  function transfer(table, from, to, count, delay) {
    const start = offset(from, table), end = offset(to, table)
    for (let i=0; i<count; i++) {
      temporary(table,'flying-chip','',[
        {translate:start,opacity:0,scale:.6},
        {opacity:1,offset:.12},
        {transform:'translate(' + ((i%3-1)*11) + 'px,-16px) rotate(110deg)',offset:.52},
        {opacity:1,offset:.85},
        {translate:end,opacity:0,scale:.8,transform:'rotate(240deg)'}
      ],450,delay+i*38)
    }
  }
  function countChips(node, from, to, delay = 0) {
    if (!node || !motion() || from === to || !Number.isFinite(from + to)) return
    const start = performance.now() + delay
    function frame(now) {
      if (!node.isConnected) return
      const t = motion() ? Math.min(1,Math.max(0,(now-start)/440)) : 1
      node.textContent = Math.round(to + (from-to)*(1-t)**3)
      if (t < 1) requestAnimationFrame(frame)
    }
    frame(performance.now())
  }
  function tableEffects(old, view) {
    if (!view || !old || document.hidden || !motion()) return
    const table = view.querySelector('.poker-table'), pot = table.querySelector('.pot-display strong')
    const fresh = old.dataset.handId !== view.dataset.handId
    const oldMoves = JSON.parse(old.dataset.moves || '[]')
    const last = fresh ? 0 : oldMoves.at(-1)?.[0] || 0
    const moves = JSON.parse(view.dataset.moves || '[]').filter(([n])=>n > last)
    const dealer = table.querySelector('.dealer-disc')
    const prior = old.querySelector('.dealer-disc')?.closest('[data-chair]')
    const origin = prior && chair(view,prior.dataset.chair)
    if (fresh && dealer && origin && !origin.contains(dealer)) {
      dealer.animate([{translate:offset(origin,dealer),rotate:'-150deg'},{translate:'0 0',rotate:'0deg'}],
        {duration:520,easing:'ease-out'})
    }
    const showdown = !fresh && [...table.querySelectorAll('.hole-cards')].some(h =>
      h.querySelector(':not(.card-back)') && chair(old,h.dataset.seatId)?.querySelector('.card-back'))
    const payoutDelay = showdown ? 1750 : 650
    table.querySelectorAll('[data-chair]').forEach(seat => {
      const was = chair(old,seat.dataset.chair)
      if (!was) seat.animate([{opacity:0,translate:'0 12px'},{opacity:1,translate:'0 0'}],{duration:320})
      const won = +seat.dataset.award
      const paid = won && (fresh || !Number(was?.dataset.award))
      if (was) {
        const delay = paid ? payoutDelay+290 : 0
        countChips(seat.querySelector('.stack-value'),+was.dataset.stack,+seat.dataset.stack,delay)
        if (seat.matches('.seat-you')) {
          countChips(get('room-state').querySelector('.my-stack'),+was.dataset.stack,+seat.dataset.stack,delay)
        }
      }
      if (paid) {
        transfer(table,pot,seat,7,payoutDelay)
        bubble(seat,'♛  +' + won,'prize',payoutDelay+350)
        seat.animate([{boxShadow:'0 0 0 2px #efc756'},{boxShadow:'0 0 26px 5px #ffcf52'},{boxShadow:'0 0 0 2px #efc756'}],
          {duration:750,iterations:3,delay:payoutDelay+300})
      }
    })
    if (fresh) table.querySelectorAll('[data-chair][data-bet]:not([data-bet="0"])').forEach(seat =>
      transfer(table,seat,pot,2,210))
    moves.forEach(([,id,kind],i) => {
      const seat = chair(view,id)
      if (!seat || !labels[kind]) return
      const delay = Math.min(i*100,300)
      bubble(seat,labels[kind],kind,delay)
      if (['raise','call','all_in'].includes(kind)) transfer(table,seat,pot,kind==='all_in'?9:3,delay)
      if (kind==='all_in') seat.animate([{boxShadow:'0 0 0 #f43'},{boxShadow:'0 0 25px 6px #ff413b'},{boxShadow:'0 0 0 #f43'}],
        {duration:600,iterations:2,delay})
      if (kind==='fold') {
        const target = dealer || pot
        const cards = seat.querySelector('.hole-cards')
        if (cards) {
          cards.animate([{opacity:1,transform:'rotateY(0)'},{opacity:1,transform:'rotateY(90deg)',offset:.3},
            {opacity:0,transform:'rotateY(90deg)'}],{duration:450,delay,fill:'backwards'})
          for (let j=0;j<2;j++) temporary(table,'muck-card','◆',[
            {translate:offset(cards,table),opacity:0,transform:'rotateY(90deg)'},
            {opacity:1,transform:'rotateY(0deg)',offset:.25},
            {translate:offset(target,table),opacity:0,transform:'rotate(40deg) scale(.5)'}
          ],430,delay+125+j*55)
        }
      }
    })
    const badge = table.querySelector('.table-combo')
    const combo = +view.dataset.combo
    if (badge && (fresh || old.dataset.combo!==view.dataset.combo)) {
      const delay = fresh ? 820 : 350
      table.querySelectorAll('.combo-card').forEach((card,i) => card.animate([
        {filter:'brightness(1)'},{filter:'brightness(1.25) drop-shadow(0 0 9px #ffcc45)'},{filter:'brightness(1)'}
      ],{delay:delay+i*90,duration:540}))
      if (combo>=7) {
        const center = offset(badge,table)
        for(let i=0;i<18;i++) {
          const angle = i*Math.PI/9
          temporary(table,'spark','✦',[
            {translate:center,opacity:0,transform:'scale(.3)'},{opacity:1,offset:.25},
            {translate:center,opacity:0,transform:'translate('+Math.cos(angle)*115+'px,'+Math.sin(angle)*57+'px) scale(1.3)'}
          ],900,delay+i*13)
        }
      }
    }
  }
  // Compare rendered hands, not event numbers: chat and bets also redraw the room.
  function animateCards(previous, view) {
    if (!view?.dataset.handId || document.hidden || !motion()) return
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
          flip(card, revealed.length * 95 + i * 160 + j * 75))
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
  // Short filtered noise bursts model paper and felt. Paired, inharmonic
  // resonances make the impact of a chip different from a knock on wood.
  let noise, output
  function play(kind, delay = 0) {
    if (!enabled() || audio?.state !== 'running' || document.hidden) return
    if (!output) {
      output = audio.createGain()
      output.connect(audio.destination)
      noise = audio.createBuffer(1, Math.ceil(audio.sampleRate * .4), audio.sampleRate)
      const samples = noise.getChannelData(0)
      for (let i=0;i<samples.length;i++) samples[i] = Math.random()*2-1
    }
    const start = audio.currentTime + delay
    function hit(time, freq, duration, level, paper=false) {
      const gain = audio.createGain(), end = time + duration
      gain.gain.setValueAtTime(.0001,time)
      gain.gain.linearRampToValueAtTime(level,time+Math.min(.005,duration*.15))
      gain.gain.exponentialRampToValueAtTime(.0001,end)
      gain.connect(output)
      const source = paper ? audio.createBufferSource() : audio.createOscillator()
      if (paper) {
        const filter = audio.createBiquadFilter()
        filter.type = 'bandpass'
        filter.frequency.setValueAtTime(freq,time)
        filter.frequency.exponentialRampToValueAtTime(freq*.45,end)
        filter.Q.value = .8
        source.buffer = noise
        source.connect(filter).connect(gain)
      } else {
        source.frequency.setValueAtTime(freq,time)
        source.frequency.exponentialRampToValueAtTime(freq*.85,end)
        source.connect(gain)
      }
      source.start(time)
      source.stop(end)
    }
    if (['deal','fold','board'].includes(kind)) {
      const count = kind==='deal' ? 8 : kind==='board' ? 2 : 1
      for (let i=0;i<count;i++) {
        const t=start+i*.052
        hit(t,2300+Math.random()*1800,kind==='fold'?.32:.13,.19,true)
        hit(t+.032,260,.055,.054)
      }
    } else if (['call','raise','rebuy','all_in','win'].includes(kind)) {
      const count = {call:3,raise:5,rebuy:4,all_in:10,win:12}[kind]
      for (let i=0;i<count;i++) {
        const t=start+i*.037+Math.random()*.018, f=1350+Math.random()*700
        hit(t,4800,.039,.14,true)
        hit(t,f,.065,.037)
        hit(t,f*1.72,.048,.021)
      }
    } else {
      hit(start,760,.076,.14,true)
      hit(start,175,.12,.11)
      if (kind==='check') hit(start+.083,205,.1,.09)
    }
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
    let cleanupMotion
    if (room) {
      const copy = get('copy-room')
      if (copy) copy.onclick = async () => {
        const input = get('share-url')
        try {
          await navigator.clipboard.writeText(input.value)
          copy.textContent = 'Скопировано'
          setTimeout(()=>copy.textContent='Копировать',2000)
        } catch {
          input.focus()
          input.select()
          notify('Ссылка выделена. Скопируйте её вручную.')
        }
      }
      const toggleMotion = get('motion-toggle')
      const updateMotion = () => {
        room.classList.toggle('no-motion', !motion())
        toggleMotion.textContent = motion() ? 'Анимации вкл.' : 'Анимации выкл.'
        toggleMotion.setAttribute('aria-pressed',String(motion()))
        toggleMotion.disabled = reduced.matches
        toggleMotion.title = reduced.matches ? 'Анимации отключены в настройках устройства' : ''
        if (!motion()) room.getAnimations({subtree:true}).forEach(a=>a.cancel())
      }
      toggleMotion.onclick = () => {
        localStorage.setItem('mpStill', motion() ? '1' : '0')
        updateMotion()
      }
      updateMotion()
      reduced.addEventListener('change', updateMotion)
      cleanupMotion = () => reduced.removeEventListener('change', updateMotion)
      room.onclick = async event => {
        const button = event.target.closest('[data-react]')
        if (!button || !room.contains(button)) return
        const body = new FormData(chat)
        body.set('body',button.dataset.react)
        try {
          const res = await fetch(chat.action,{method:'POST',body,headers:{'X-CSRF-Token':document.querySelector('meta[name=csrf-token]').content}})
          if (res.status===429) return notify('Подождите пару секунд перед следующей эмоцией.')
          if (!res.ok || res.redirected) throw Error()
          sync()
        } catch { notify('Не удалось отправить эмоцию.',true) }
      }
      animateCards(null, get('game-view'))
      const label = () => toggle.textContent = enabled() ? '♫ Звук вкл.' : 'Звук выкл.'
      label()
      toggle.onclick = () => {localStorage.setItem('mpMute',enabled()?'1':'0');label();unlock();if (output) output.gain.value=enabled()?1:0;play('check')}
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
        const lastVersion = +old.dataset.version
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
          const getHeaderBalance = () => document.querySelector('.header-balance strong')
          const oldBalance = Number(getHeaderBalance()?.textContent)
          const entry = old.querySelector('.entry-form input[type=number]')
          const updated = next.querySelector('.entry-form input[type=number]')
          if (entry && updated && entry.min===updated.min && entry.max===updated.max) updated.value=entry.value
          const board = '.community-cards .playing-card:not(.card-back)'
          if (next.querySelectorAll(board).length > old.querySelectorAll(board).length) play('board')
          const typingBuyIn = entry && document.activeElement===entry
          old.replaceWith(next)
          if (typingBuyIn) updated?.focus({preventScroll:true})
          tickTurn()
          animateCards(old.querySelector('#game-view'), get('game-view'))
          if (focused) replacement.querySelector('#amount')?.focus({preventScroll:true})
          document.querySelector('.header-balance').replaceWith(doc.querySelector('.header-balance'))
          countChips(getHeaderBalance(),oldBalance,Number(getHeaderBalance()?.textContent))
          announce()
          tableEffects(old.querySelector('#game-view'),get('game-view'))
        } else old.dataset.version=next.dataset.version
        if (motion() && !document.hidden && !seatChanged) {
          log.querySelectorAll('[data-reaction-id]').forEach(item => {
            if (+item.dataset.reactionId <= lastVersion) return
            const seat = chair(room,item.dataset.from)
            if (seat) bubble(seat,item.dataset.emoji,'reaction')
          })
        }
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
      room.querySelector('.table-seat.acting')?.classList.toggle('time-warning',left <= 5000)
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
      cleanupMotion?.()
      window.removeEventListener('submit',submitInPlace,true)
      clearTimeout(toastTimer)
      clearInterval(turnClock)
      clearInterval(dealClock)
      get('table-notice')?.remove()
      clearInterval(beat);document.removeEventListener('click',exitToLobby,true);document.removeEventListener('visibilitychange',heartbeat);clearInterval(timer);observer.disconnect();document.removeEventListener('visibilitychange',sync);window.removeEventListener('online',sync)}
    sync()
  })
})()
