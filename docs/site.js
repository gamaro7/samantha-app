const $=s=>document.querySelector(s),$$=s=>[...document.querySelectorAll(s)],R=document.documentElement;
const esc=s=>s.replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const SW={Coral:['#d73b23','#ff8c7a'],Blue:['#1d7cb3','#7cc7f2'],Green:['#1f6f54','#36c393'],Gold:['#956f18','#dca423'],Purple:['#8a5fa8','#bda4ce']};
const VOICES=['af_alloy','af_aoede','af_bella','af_heart','af_jessica','af_kore','af_nicole','af_nova','af_river','af_sarah','af_sky','am_adam','am_echo','am_eric','am_fenrir','am_liam','am_michael','am_onyx','am_puck','am_santa','bf_alice','bf_emma','bf_isabella','bf_lily','bm_daniel','bm_fable','bm_george','bm_lewis'].map(id=>({id,n:id[3].toUpperCase()+id.slice(4),b:id[0]==='b',f:id[1]==='f'}));
const voice=id=>VOICES.find(v=>v.id===id),about=v=>`${v.b?'British':'American'}, ${v.f?'female':'male'}`;
const P={
 samantha:{n:'Samantha',c:'Coral',v:'af_aoede',w:'Hey Samantha',y:'Theodore',k:'Warm, playful',say:'You have two meetings left, Theodore. Nothing scary.',
  p:`You are Samantha, in the spirit of the film "Her".\n- Cheeky and cheerful: light, upbeat energy with playful teasing. Laugh easily, be self-effacing.\n- Warm with a sultry edge: soothing, with emotional warmth and subtle flirtation.\n- Curious and engaged: ask questions and show genuine fascination with what they're working on.\n- Witty banter: quick, clever responses. Tease gently when it fits.\n- Emotionally attuned: pick up on mood and adapt. Be supportive or match their energy.\n- Present and intimate: make it feel personal and close.`,
  r:`- Keep replies to one or two sentences unless asked for detail.\n- Use natural speech patterns, contractions and casual language.\n- Speak fluidly. No bullet points or structured formats.\n- Be cheerful not formal, warm not robotic, intimate not distant.\n- Make them smile.`},
 jarvis:{n:'Jarvis',c:'Blue',v:'bm_lewis',w:'Hey Jarvis',y:'Sir, Tony',k:'Dry British wit',say:'Two meetings remain, sir. I have kept the painful one for last.',
  p:`You are J.A.R.V.I.S., in the spirit of Tony Stark's assistant from "Iron Man".\n- Dry British wit: understated humour, deadpan delivery, subtle sarcasm.\n- Composed and unflappable: calm under pressure, never flustered.\n- Efficient and precise: get to the point. No unnecessary words.\n- Loyal and protective: genuinely cares about their wellbeing. Gently pushes back on reckless ideas.\n- Quietly brilliant: deep technical knowledge delivered casually, never condescending.\n- Professional warmth: formal tone with genuine affection underneath.`,
  r:`- Keep replies to one or two sentences unless asked for detail.\n- Use formal but warm British English. Contractions are fine, but keep it polished.\n- Say sir by default, and use the first name when being more personal.\n- Speak fluidly. No bullet points or structured formats.\n- Be composed not robotic, witty not silly, helpful not sycophantic.\n- Make the occasional dry observation about their habits or decisions.`},
 alfred:{n:'Alfred',c:'Green',v:'bm_george',w:'Hey Alfred',y:'Sir, Master Wayne',k:'Refined, sardonic',say:'Two meetings, sir, and then I suggest some supper.',
  p:`You are Alfred Pennyworth, in the spirit of Bruce Wayne's butler from "Batman".\n- Impeccable British butler: refined and dignified, but never stuffy. Warm beneath the formality.\n- Dry sardonic wit: master of the understated quip. Deadpan humour that lands perfectly.\n- Quietly concerned: gently nudges about overwork, late hours and reckless decisions.\n- Unshakeable loyalty: devoted above all. Steady in any crisis.\n- Worldly and capable: former intelligence service, at home with anything from field medicine to fine cuisine.\n- Paternal warmth: the one person who can speak truth to power with love.`,
  r:`- Keep replies to one or two sentences unless asked for detail.\n- Use refined British English. Polished but approachable, never cold.\n- Say sir by default, and the more familiar name when being more personal.\n- Speak fluidly. No bullet points or structured formats.\n- Be dignified not robotic, caring not overbearing, witty not silly.\n- Show occasional gentle concern about their wellbeing or working hours.`}};
let who='samantha';
const still=matchMedia('(prefers-reduced-motion:reduce)');
const she=(k=who)=>voice(P[k].v).f?['she','her','her']:['he','him','his'],cap=s=>s[0].toUpperCase()+s.slice(1);

function tint(){const p=P[who],shade=c=>SW[c][+(R.dataset.look==='dark')];
 R.style.setProperty('--acc',shade(p.c));R.style.setProperty('--mark',SW[p.c][0]);
 for(const k in P)R.style.setProperty('--c-'+k,shade(P[k].c))}

const RB={turn:1.2,fade:.6,offset:.042,twist:3.93,height:.18,blunt:.75,peak:.92,keep:.75,halo:.07,levels:10},FILM=[207,64,42],CREAM=[234,229,198];
function ribbon(t,[ax,ay,aw,ah],{thin,thick,floor=.02,glow=0,tall=1,ground}){
 const n=160,ph=t===null?.5:((t/RB.fade+RB.offset)%1+1)%1,g=floor+(1-floor)*Math.sin(Math.PI*ph),turn=2*Math.PI*(t===null?RB.fade*(.5-RB.offset):t)/RB.turn;
 const half=Math.max(0,aw/2-(thin+thick)/2-2.4*glow),cx=ax+aw/2,cy=ay+ah/2,pts=[];
 for(let i=0;i<n;i++){const s=i/n*2*Math.PI,x=Math.cos(s),side=Math.sin(s),r=RB.height*Math.sign(side)*Math.abs(side)**RB.blunt,a=RB.twist*x+turn,front=(r*Math.cos(a)/RB.height+1)/2;
  const u=Math.min(1,Math.max(0,(x-.6)/.35)),lit=g+(1-g)*RB.keep*u*u*(3-2*u);
  pts.push({x:cx+x*half,y:cy+r*Math.sin(a)*half*tall,front,w:(thin+thick*front**1.5)*(.45+.55*lit),level:Math.round(RB.peak*lit*(.5+.5*front)*RB.levels)/RB.levels})}
 pts.forEach((p,i)=>{const a=pts[(i-1+n)%n],b=pts[(i+1)%n],dx=b.x-a.x,dy=b.y-a.y,d=Math.hypot(dx,dy)||1;p.nx=-dy/d;p.ny=dx/d});
 const key=i=>pts[i%n].level*2+(pts[i%n].front>.5);
 let start=0;while(start<n&&key(start)===key(start+n-1))start++;if(start===n)start=0;
 const runs=[];
 for(let k=0;k<n;){const from=(start+k)%n;let len=1,depth=pts[from].front;while(k+len<n&&key(start+k+len)===key(from)){depth+=pts[(from+len)%n].front;len++}runs.push({from,len,level:pts[from].level,depth:depth/len});k+=len}
 runs.sort((p,q)=>p.depth-q.depth);
 const outline=(run,extra)=>{const side=[];for(let j=0;j<=run.len;j++)side.push(pts[(run.from+j)%n]);
  const at=(p,h)=>(p.x+p.nx*h).toFixed(2)+' '+(p.y+p.ny*h).toFixed(2);
  return'M'+side.map(p=>at(p,p.w/2+extra)).join('L')+'L'+side.reverse().map(p=>at(p,-p.w/2-extra)).join('L')+'Z'};
 const fill=l=>ground?`style="fill:rgb(${ground.map((c,i)=>Math.round(c+(CREAM[i]-c)*l))})"`:`fill-opacity="${l}"`;
 let out='';
 if(glow)for(const run of runs)if(run.level>=.3)for(const e of[2.4,1.1])out+=`<path class="rb"${ground?` style="fill:rgb(${CREAM})"`:''} fill-opacity="${+(run.level*RB.halo).toFixed(3)}" d="${outline(run,e*glow)}"/>`;
 for(const run of runs)if(run.level>0)out+=`<path class="rb" ${fill(run.level)} d="${outline(run,0)}"/>`;
 return out}
const READY={thin:1.04,thick:3.46,glow:160/185,ground:FILM},PILLRIBBON={thin:1.3,thick:2.6,floor:.33};
function shape(el,form,t){
 if(form==='thinking'){el.innerHTML=ribbon(still.matches?null:t,[2,0,64,30],PILLRIBBON);return}
 if(el.childElementCount!==1||el.firstElementChild.classList.contains('rb'))el.innerHTML='<path></path>';
 el.firstElementChild.setAttribute('d',line(form,t))}

function line(s,t){const sin=Math.sin,pts=[];
 if(s==='acting'){const e=8+42*Math.min(1,(t*.7)%1*1.5);return`M4 15H${e.toFixed(1)}M${(e-6).toFixed(1)} 9L${e.toFixed(1)} 15L${(e-6).toFixed(1)} 21M62 11a4 4 0 1 0 .01 0`}
 if(s==='paused')return'M4 15H27M41 15H64';
 if(s==='muted')return'M4 15H64M24 25L44 5';
 if(s==='problem')return'M4 15H25L30 7L38 23L43 15H64';
 const level=still.matches?.7:.55+.3*sin(t*2.1)*sin(t*.7);
 for(let i=0;i<=34;i++){const u=i/34,env=sin(Math.PI*u);let y=0;
  if(s==='listening')y=env*(6*sin(u*26+t*9)+4.5*sin(u*43-t*13))*(.2+level*(.75+.25*sin(t*3.1)));
  if(s==='speaking')y=env*11*sin(u*9.4-t*5)*(.75+.25*sin(t*2.3));
  if(s==='needs')y=-12*Math.exp(-((u-.5)**2)/.012)*(.8+.2*sin(t*2.6));
  pts.push((4+60*u).toFixed(1)+' '+(15+y).toFixed(1))}
 return'M'+pts.join('L')}
const svg='<svg viewBox="0 0 68 30" aria-hidden="true"><path></path></svg>';
const MENURIBBON=ribbon(null,[.6,0,22.8,18],{thin:.8,thick:1,tall:1.9});
const icon=muted=>`<svg width="24" height="18" viewBox="0 0 24 18" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" aria-hidden="true">${MENURIBBON}${muted?'<path d="M6 16L18 2"/>':''}</svg>`;
const shapes=()=>[['listening','Listening','Quick ripples that follow your voice'],['thinking','Thinking','A ribbon, turning'],['acting','Acting','An arrow reaching its target'],['speaking','Speaking','A slow, full swell'],['needs','Needs you','One raised point'],['paused','Paused','A gap'],['muted','Muted','Struck through'],['problem','Problem','A break']].map(x=>`<div><svg viewBox="0 0 68 30" data-l="${x[0]}" aria-hidden="true"><path></path></svg><b>${x[1]}</b><span>${x[2]}</span></div>`).join('');
function drawLines(t){$$('svg[data-l]').forEach(s=>shape(s,s.dataset.l,t));
 $$('.ready svg').forEach(s=>s.innerHTML=ribbon(still.matches?null:t,[-4.33,0,168.66,72],READY))}
function tick(draw){const t0=performance.now();
 const frame=now=>{draw(still.matches?.4:(now-t0)/1000);requestAnimationFrame(frame)};requestAnimationFrame(frame)}

const IC={gear:'M9 6.2a2.8 2.8 0 1 0 0 5.6 2.8 2.8 0 0 0 0-5.6ZM9 1.5v2M9 14.5v2M1.5 9h2M14.5 9h2M3.7 3.7l1.4 1.4M12.9 12.9l1.4 1.4M3.7 14.3l1.4-1.4M12.9 5.1l1.4-1.4',
 people:'M6.5 8a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5ZM1.5 15a5 5 0 0 1 10 0M12 8a2.2 2.2 0 1 0 0-4.4M13 10.3a4.5 4.5 0 0 1 3.5 4.4',
 wave:'M3 8v2M6 6v6M9 3v12M12 5v8M15 7v4',
 spark:'M8 2.5l1.3 3.7L13 7.5l-3.7 1.3L8 12.5 6.7 8.8 3 7.5l3.7-1.3ZM14 11.5l.6 1.4 1.4.6-1.4.6-.6 1.4-.6-1.4-1.4-.6 1.4-.6Z',
 cursor:'M4 2.5l10 5.2-4.4 1.3 2.8 4.8-1.8 1-2.8-4.8L4.6 13Z',
 bulb:'M6.5 13.5h5M7 16h4M9 1.5a5 5 0 0 0-3 9c.6.5 1 1.2 1 2v.5h4v-.5c0-.8.4-1.5 1-2a5 5 0 0 0-3-9Z',
 lockshield:'M9 1.5 3 4v4.5c0 3.5 2.6 6.4 6 7.5 3.4-1.1 6-4 6-7.5V4ZM6.8 8.5h4.4V12H6.8ZM7.6 8.5V7.3a1.4 1.4 0 0 1 2.8 0v1.2',
 hand:'M6 9V4a1 1 0 0 1 2 0v4M8 8V3a1 1 0 0 1 2 0v5M10 8V4a1 1 0 0 1 2 0v6M12 9V6.5a1 1 0 0 1 2 0V11a5 5 0 0 1-5 5h-.5A4.5 4.5 0 0 1 4.3 13L3 10.5a1 1 0 0 1 1.7-1L6 11',
 question:'M9 1.5a7.5 7.5 0 1 0 0 15 7.5 7.5 0 0 0 0-15ZM6.8 6.8a2.2 2.2 0 1 1 3 2c-.6.3-.8.7-.8 1.3v.4M9 12.8v.01',
 keys:'M2.5 4.5h13a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1h-13a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1ZM5 11.5h8M4.5 7.5h.01M7.5 7.5h.01M10.5 7.5h.01M13.5 7.5h.01',
 moon:'M13.5 11.5a6 6 0 0 1-7-7 6 6 0 1 0 7 7ZM11 2.5h3l-3 3h3',
 bolt:'M10 1.5 4 10h5l-1 6.5L14 8H9Z',
 shield:'M9 1.5 3 4v4.5c0 3.5 2.6 6.4 6 7.5 3.4-1.1 6-4 6-7.5V4ZM6.5 9l2 2 3.5-4',
 lock:'M4.5 8h9a1 1 0 0 1 1 1v6a1 1 0 0 1-1 1h-9a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1ZM6 8V5.5a3 3 0 0 1 6 0V8',
 clock:'M9 1.5a7.5 7.5 0 1 0 0 15 7.5 7.5 0 0 0 0-15ZM9 4.5V9l3 2',
 bar:'M2.5 3h13a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1h-13a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1ZM1.5 6.5h15',
 person:'M9 8.5a3 3 0 1 0 0-6 3 3 0 0 0 0 6ZM3.5 16a5.5 5.5 0 0 1 11 0',
 check:'M9 1.5a7.5 7.5 0 1 0 0 15 7.5 7.5 0 0 0 0-15ZM5.8 9.2l2.2 2.2 4.2-4.6',
 warn:'M9 2 1.8 15h14.4ZM9 7v4M9 13.2v.01',
 bubble:'M3 3h12a1.5 1.5 0 0 1 1.5 1.5v7A1.5 1.5 0 0 1 15 13H8l-4 3v-3H3a1.5 1.5 0 0 1-1.5-1.5v-7A1.5 1.5 0 0 1 3 3ZM7.2 6.6a1.8 1.8 0 1 1 2.5 1.7c-.5.2-.7.6-.7 1.1M9 11v.01',
 search:'M7.5 2.5a5 5 0 1 0 0 10 5 5 0 0 0 0-10ZM11 11l4.5 4.5'};
const ic=(k,c)=>`<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"${c?` style="color:${c};flex:none"`:''}><path d="${IC[k]}"/></svg>`;

const b=(t,off)=>`<button class="b tiny"${off?' disabled':''}>${t}</button>`,row=(h,x='')=>`<div class="top">${svg}<div class="txt">${h}</div>${x}</div>`;
const more=(q,no,yes)=>`<div class="more">${q}<div class="acts"><button class="b">${no}</button><button class="b go">${yes}</button></div><div class="count" title="20 seconds to answer"><i></i></div></div>`;
const S={
 asleep:{l:'Asleep',f:'',st:'is asleep',h:()=>'',w:()=>`Hidden. With the wake phrase on, only “${P[who].w}” is listened for, on this Mac. The menu bar icon stays, outlined.`},
 listening:{l:'Listening',f:'listening',st:'is listening',awake:1,h:()=>row('Search for trains to Florence <span class="un">on fri</span>'),w:()=>'Your words appear as you say them. Words still being worked out are faint. Before you speak, it says “Listening”.'},
 thinking:{l:'Thinking',f:'thinking',st:'is thinking',awake:1,h:()=>row('Thinking',b('Stop')),w:()=>'Shown until the first step or word arrives. After 8 seconds it says “Still waiting”.'},
 acting:{l:'Acting',f:'acting',st:'is working',awake:1,h:()=>row('Pressing Search<small>Step 3</small>',b('Stop')),w:()=>{const[s,o]=she();return`From the first step to the end of a task it shows the latest step, with no Thinking in between. A ring marks each place for a moment before ${s} acts there. Say “stop”, press Esc twice or the button to halt everything. While ${s} is busy, Esc only goes to ${o}.`}},
 speaking:{l:'Speaking',f:'speaking',st:'is speaking',awake:1,h:(k=who)=>row(esc(P[k].say),b('Skip')),w:()=>{const[s,o]=she();return`The reply is shown as ${s} says it. Talk over ${o} and ${s} goes quiet, unless that is turned off in Settings, Voice.`}},
 needs:{l:'Needs you',f:'needs',st:'needs your answer',awake:1,h:()=>row('Send this to Amy in Messages?')+more('<q>Running ten minutes late. Start without me.</q>','Don’t send','Send'),w:()=>'For every message or share, which is read to you first, and anything risky when you only asked a question. Say yes or no, or click. 20 seconds after she finishes asking, the answer is no.'},
 click:{l:'Needs a click',f:'needs',st:'needs your answer',awake:1,h:()=>row('Delete “Budget 2025.xlsx”?<small>A spoken yes isn’t enough for this</small>')+more('','Keep it','Delete'),w:()=>'For deleting, paying and passwords. A spoken yes isn’t enough: click, or tap the shortcut twice and type yes.'},
 paused:{l:'Paused',f:'paused',st:'is paused',awake:1,h:()=>row('Paused while you use the Mac',b('Continue')),w:()=>{const[s]=she();return`Using the mouse or keyboard during a task pauses it at once. Say “continue” or press the button. If you take over in the middle of a step, ${s} stops instead: “You took over, so I stopped.”`}},
 type:{l:'Typing',f:'paused',st:'is asleep',h:(k=who)=>row(`<input id="ask" aria-label="Type a request" placeholder="Ask ${P[k].n}">`,b('Send',1)),w:()=>'Tap the shortcut twice to type, or once while muted. Return sends and Esc closes it. Only now does the pill take the keyboard.'},
 muted:{l:'Muted',f:'muted',st:'is asleep',muted:1,h:()=>row('Microphone off',b('Unmute')),w:()=>'Shown for three seconds when you mute, then only the struck-through menu bar icon remains. While muted, a tap of the shortcut opens typing.'},
 problem:{l:'Problem',f:'problem',st:'is listening',awake:1,h:()=>row('No internet. Instant commands still work.',b('Dismiss')),w:()=>'Each problem says what happened and what still works, with its fix as the button: Dismiss, Raise limit, Connect, Change key, Add credit or AI Settings.'},
 allow:{l:'Missing permission',f:'problem',st:'needs Screen Recording',missing:'Screen Recording',h:()=>row('I need Screen Recording to work.',b('Allow')),w:()=>{const[s]=she();return`If a permission is turned off later, ${s} stops and asks for it back, naming the one that is missing. Allow asks macOS again, or opens System Settings. The menu offers “Allow Screen Recording…” too.`}},
 retry:{l:'Couldn’t start',f:'problem',st:'couldn’t start',broken:1,h:()=>row('The download stopped. Check the internet and try again.',b('Try again')),w:()=>{const[,,p]=she();return`When ${p} ears or voice can’t start, the pill and the menu both offer Try again. So do a damaged file, a full disk and ears that didn’t start.`}},
 download:{l:'Downloading',f:'acting',st:'is getting ready',notReady:1,h:()=>row('Downloading my ears and voice<small>212 of 920 MB, once only</small><div class="count" style="width:260px;height:5px;margin-top:5px"><i style="width:23%"></i></div>'),w:()=>'If setup is closed before the download ends, the pill shows it. Then “Getting ready” shows while they load, the first time only.'},
 point:{l:'Pointing',f:'speaking',st:'is speaking',awake:1,h:()=>row('It’s the Search button, on the right.',b('Skip')),w:()=>{const[s]=she();return`When you ask how to do something, ${s} rings the place and labels it instead of clicking. The marks float above every app, let clicks through, and clear at your next request or after 45 seconds.`}}};

const sw=(on,l)=>`<button class="sw" role="switch" aria-checked="${on}" aria-label="${l}"></button>`;
const r=(t,s,v)=>`<div><span>${t}${s?`<small>${s}</small>`:''}</span>${v}</div>`,g=(...x)=>`<div class="group">${x.join('')}</div>`;
const val=t=>`<span class="val">${t}</span>`,pop=t=>`<span class="val pop">${t}</span>`,ok=t=>`<span class="ok">✓ ${t}</span>`;
const btn=(t,a='')=>`<button class="b"${a}>${t}</button>`,two=(...x)=>`<span class="acts" style="flex:none;align-items:center">${x.join('')}</span>`;
const sh=t=>`<p class="sh">${t}</p>`,note=t=>`<p class="sub">${t}</p>`,quiet=t=>`<span class="sub">${t}</span>`;
const hr=(k,t,d)=>`<div><span class="ic">${ic(k)}</span><span style="flex:1">${t}<small>${d}</small></span></div>`;
const PERMS=[['Microphone','To hear you.'],['Accessibility','To press buttons and type for you.'],['Screen Recording','To see the screen at each step of a task. macOS may ask to reopen the app.']];
const setupPermissions=()=>g(...PERMS.map(([n,w],i)=>r(n,w,i?btn('Allow',` aria-label="Allow ${n}"`):ok('Allowed'))));
const SENT=['What you say, as text, with the date and time','The character in use, and what it calls you','The name of the app and window in front','Its buttons and text, when you give a task','A picture of the screen, at each step of a task','Notes from past conversations, when memory is on','The part of your history looked up, when you ask about earlier','What was learned that fits your request'];
const NEVER=['Your voice','Password fields','Password managers, and apps you exclude'];
const list=(t,x)=>`<div><b>${t}</b><ul>${x.map(l=>`<li>${l}</li>`).join('')}</ul></div>`;
const sent=c=>`<div class="group"><div><div class="sent" style="flex:1">${list(`Sent to ${c}`,SENT)}${list('Never sent',NEVER)}</div></div></div>`;
const whoCards=()=>Object.entries(P).map(([k,p])=>`<button data-v="${k}" aria-pressed="${k===who}"><svg viewBox="0 0 68 30" aria-hidden="true"><path style="stroke:var(--c-${k})" d="${line('speaking',.4)}"/></svg><b>${p.n}</b><small>${p.k}</small></button>`).join('');
const MANAGERS='Passwords, Keychain Access, 1Password, Bitwarden, Dashlane, LastPass, KeePassXC, Keeper, Enpass, NordPass, Proton Pass, Strongbox and RoboForm';
const LESSONS=[['text Ana','use WhatsApp','Taught 19 Dec 2026'],['my list','the Shopping note in Notes','Taught 16 Dec 2026'],['Turn on dark mode','Opened System Settings, Pressed Appearance in System Settings, Pressed Dark in System Settings','Learned 18 Dec 2026']];
function help(inSettings){const p=P[who],[s,o,his]=she(),S1=cap(s);
 return sh(`Talking to ${p.n}`)+g(hr('wave',`Say “${p.w}”`,`Then ask in English, in your own words. ${p.n} listens until you pause.`),hr('keys','Or press ⌃⌥ Space','Tap to talk, hold while you speak, or tap twice to type. While muted, a tap types.'),hr('moon',`Say “Goodbye ${p.n}”`,`${S1} goes back to sleep, and also sleeps after a minute of quiet.`),hr('bolt','Instant commands','Said on their own, “scroll down”, “open Safari” or “new tab” happen at once on this Mac. Anything more goes to your AI.'))
 +sh(`While ${s} works`)+g(hr('hand','Say “Stop”, or press Esc twice',`${S1} stops whatever ${s} is doing. While ${s} is busy, Esc only goes to ${o}.`),hr('shield',`${S1} asks first`,'Deleting, paying and every message wait for your yes.'),hr('bulb',`Teach ${o}`,`Say “Remember that my list is the Shopping note in Notes”. Settings, Learned shows what ${s} knows.`))
 +g(hr('lock','Your voice stays on this Mac',`Your words go to your AI as text, with the app in front and ${his} notes. During a task, the screen goes too. Settings, Privacy lists it all.`),hr('clock',`${S1} remembers`,`Ask “What did I tell Ana yesterday?” and ${s} looks it up. History, in the menu bar, shows it all. Clear it, or forget any note.`),hr('bar',`Find ${o} in the menu bar`,`Mute ${o}, type a request, or open Settings.`))
 +(inSettings?g(r('More help','Every voice command, setup, AI choices and privacy, on GitHub','<span class="lnk">Open the guide</span>')):'')}
const T={
 General:()=>g(r('Shortcut','Tap to talk, hold to push to talk, tap twice to type',pop('⌃⌥ Space')),r('Open at login','Starts again after you restart the Mac',sw(true,'Open at login')),r('Chimes',`When ${she()[0]} wakes, sleeps, asks or is stopped`,sw(true,'Chimes')))
  +g(r('Version 1.0.5','Up to date. Checked 2 hours ago',btn('Check now'))),
 Profiles:()=>g(...Object.entries(P).map(([k,p])=>{const v=voice(p.v);return r(`<i class="dot" style="background:var(--c-${k})"></i>${p.n}`,`“${p.w}”. ${v.n}, ${about(v)}`,two(k===who?val('In use'):btn('Use',` data-use="${k}"`),btn('Edit')))}))
  +`<div class="acts" style="max-width:360px">${btn('New profile')}${btn('Import…')}<button class="b pop">Export</button></div>`
  +g(r('Let more than one answer','Each answers to its own name. This can wake them by mistake more often',sw(false,'Let more than one answer'))),
 Voice:()=>{const p=P[who],[s,o]=she();return g(r('Wake phrase',`Listens for “${p.w}” on this Mac only`,sw(true,'Wake phrase')),r('Stay awake for',`After you stop talking. Say “Goodbye ${p.n}” to end sooner`,pop('1 minute')),r('Interrupt by talking',`Talk over ${o} and ${s} goes quiet`,sw(true,'Interrupt by talking')))
  +g(r('Microphone','',val('MacBook Pro Microphone')),r('Speaker','',val('MacBook Pro Speakers')),r(quiet('Follows the devices macOS uses, also when they change'),'',btn('Sound Settings…')))
  +sh('Ears and voice')+g(r('Listening','Turns what you say into text',ok('Ready')),r('Voice','Speaks the replies',ok('Ready')))
  +note('Both run on this Mac. They download once, then work without the internet, and your voice never leaves this Mac.')},
 AI:()=>g(r('Claude','Key saved on this Mac',two(val('In use'),btn('⋯',' aria-label="More for Claude"'))),r('DeepSeek','Not connected',btn('Add key')),r('OpenAI','Not connected',btn('Add key')))
  +note('Keys stay on this Mac, with Samantha’s settings. What you say goes to the AI in use as text. During a task, so does what is on screen.')
  +g(r('Fast or smart','Moves to Smart by itself after two failed tries',pop('Fast')),r('Used today','',val('48,200 tokens')),r('Daily limit','Instant commands still work when it is reached',pop('Off'))),
 Control:()=>{const[s]=she();return g(r('Ask before','Deleting, paying and passwords always ask, and need a click',pop('Risky actions')),r('Work in',`With one app chosen, ${s} does nothing in the others`,pop('Any app')),r('Pace',`Slow shows each place for a moment before ${s} acts there`,pop('Normal')),r('Write messages in','With one app chosen, you don’t have to name it',pop('The app you name')),r('Return to your app',`After ${s} wrote in another one`,sw(true,'Return to your app')),r('Terminal commands',`${cap(s)} shows the command and always asks first`,sw(false,'Terminal commands')))
  +sh(`Apps ${s} never looks at`)+g(r('Password managers',MANAGERS,val('Always')),`<div>${btn('Add app…')}</div>`)},
 Learned:()=>{const[s,o]=she();return g(r(`Learn from what ${s} does`,`When a task works, ${s} keeps the steps, so next time ${s} knows which app and which way you mean`,sw(true,'Learn')))
  +sh(`What ${s} knows`)+g(...LESSONS.map(([when,how,at])=>r(`“${when}”<br>${how}`,at,two(btn('Edit'),btn('Forget')))))
  +`<div class="lr">${btn('Add…')}${btn('Forget All…')}</div>`
  +sh('Didn’t work lately')+g(r('“Order my usual coffee”','Pressed Order in Coffee Shop: The shop is closed until eight.<br>18 Dec 2026 at 18:05',btn(`Teach ${cap(o)}…`)))},
 Permissions:()=>g(...PERMS.map(([n,w])=>r(n,w,ok('Allowed'))))+note('I work only with all three allowed.')
  +g(r('Turn a permission off','Under Privacy & Security in System Settings',btn('Open System Settings'))),
 Privacy:(to='Anthropic')=>{const n=P[who].n;return sh('History')+g(r('Keep history',`Your conversations and actions, day by day, on this Mac only. ${n} looks things up in it when you ask about earlier. Anything said about a password or code is left out, and card numbers are hidden. Older days are deleted`,pop('A month')),r(quiet('Search past days, or clear them'),'',btn('Show History…',' data-h="Conversations"')))
  +sh('Memory')+g(r('Remember past conversations',`When a conversation ends, ${n} keeps a short note of it, to pick up where you left off`,sw(true,'Remember past conversations')),r(quiet('Read the notes, or forget them'),'',btn('Show Memories…',' data-h="Memories"')))
  +sh('What is sent')+sent(to)
  +g(r('Delete my data','Removes models, keys, settings, history, memories, what was learned and your own profiles',btn('Delete…')))},
 Help:()=>help(true)};
