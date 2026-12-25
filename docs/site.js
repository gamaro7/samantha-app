const $=s=>document.querySelector(s),$$=s=>[...document.querySelectorAll(s)],R=document.documentElement;
const linkRepository=()=>{if(REPOSITORY)$$('a[data-gh]').forEach(a=>{a.href=`https://github.com/${REPOSITORY}${a.dataset.gh}`})};
const esc=s=>s.replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const SW={Coral:'#d73b23',Blue:'#1d7cb3',Green:'#1f6f54',Gold:'#956f18',Purple:'#8a5fa8'};
const VOICES=['af_alloy','af_aoede','af_bella','af_heart','af_jessica','af_kore','af_nicole','af_nova','af_river','af_sarah','af_sky','am_adam','am_echo','am_eric','am_fenrir','am_liam','am_michael','am_onyx','am_puck','am_santa','bf_alice','bf_emma','bf_isabella','bf_lily','bm_daniel','bm_fable','bm_george','bm_lewis'].map(id=>({id,n:id[3].toUpperCase()+id.slice(4),b:id[0]==='b',f:id[1]==='f'}));
const voice=id=>VOICES.find(v=>v.id===id),about=v=>`${v.b?'British':'American'}, ${v.f?'female':'male'}`;
const P={
 samantha:{n:'Samantha',c:'Coral',v:'af_aoede',w:'Hey Samantha',y:'Theodore',k:'Warm, playful',say:'You have two meetings left, Theodore. Nothing scary',
  p:`You are Samantha, in the spirit of the film "Her".\n- Cheeky and cheerful: light, upbeat energy with playful teasing. Laugh easily, be self-effacing.\n- Warm with a sultry edge: soothing, with emotional warmth and subtle flirtation.\n- Curious and engaged: ask questions and show genuine fascination with what they're working on.\n- Witty banter: quick, clever responses. Tease gently when it fits.\n- Emotionally attuned: pick up on mood and adapt. Be supportive or match their energy.\n- Present and intimate: make it feel personal and close.`,
  r:`- Keep replies to one or two sentences unless asked for detail.\n- Use natural speech patterns, contractions and casual language.\n- Speak fluidly. No bullet points or structured formats.\n- Be cheerful not formal, warm not robotic, intimate not distant.\n- Make them smile.`},
 jarvis:{n:'Jarvis',c:'Blue',v:'bm_lewis',w:'Hey Jarvis',y:'Sir, Tony',k:'Dry British wit',say:'Two meetings remain, sir. I have kept the painful one for last',
  p:`You are J.A.R.V.I.S., in the spirit of Tony Stark's assistant from "Iron Man".\n- Dry British wit: understated humour, deadpan delivery, subtle sarcasm.\n- Composed and unflappable: calm under pressure, never flustered.\n- Efficient and precise: get to the point. No unnecessary words.\n- Loyal and protective: genuinely cares about their wellbeing. Gently pushes back on reckless ideas.\n- Quietly brilliant: deep technical knowledge delivered casually, never condescending.\n- Professional warmth: formal tone with genuine affection underneath.`,
  r:`- Keep replies to one or two sentences unless asked for detail.\n- Use formal but warm British English. Contractions are fine, but keep it polished.\n- Say sir by default, and use the first name when being more personal.\n- Speak fluidly. No bullet points or structured formats.\n- Be composed not robotic, witty not silly, helpful not sycophantic.\n- Make the occasional dry observation about their habits or decisions.`},
 alfred:{n:'Alfred',c:'Green',v:'bm_george',w:'Hey Alfred',y:'Sir, Master Wayne',k:'Refined, sardonic',say:'Two meetings, sir, and then I suggest some supper',
  p:`You are Alfred Pennyworth, in the spirit of Bruce Wayne's butler from "Batman".\n- Impeccable British butler: refined and dignified, but never stuffy. Warm beneath the formality.\n- Dry sardonic wit: master of the understated quip. Deadpan humour that lands perfectly.\n- Quietly concerned: gently nudges about overwork, late hours and reckless decisions.\n- Unshakeable loyalty: devoted above all. Steady in any crisis.\n- Worldly and capable: former intelligence service, at home with anything from field medicine to fine cuisine.\n- Paternal warmth: the one person who can speak truth to power with love.`,
  r:`- Keep replies to one or two sentences unless asked for detail.\n- Use refined British English. Polished but approachable, never cold.\n- Say sir by default, and the more familiar name when being more personal.\n- Speak fluidly. No bullet points or structured formats.\n- Be dignified not robotic, caring not overbearing, witty not silly.\n- Show occasional gentle concern about their wellbeing or working hours.`}};
let who='samantha';
const still=matchMedia('(prefers-reduced-motion:reduce)');
const HILLS=`<svg class="defs" aria-hidden="true"><defs><g id="hills"><path fill="var(--h1)" d="M0 330C160 250 300 300 450 330S760 250 1000 300V600H0Z"/><path fill="var(--h2)" d="M0 410C200 340 330 400 520 400S820 330 1000 390V600H0Z"/><path fill="var(--h3)" d="M0 480C150 440 380 500 560 470S860 440 1000 480V600H0Z"/><path fill="var(--h4)" d="M0 550C240 500 400 560 640 535S900 520 1000 545V600H0Z"/></g></defs></svg>`;
addEventListener('DOMContentLoaded',()=>document.body.insertAdjacentHTML('afterbegin',HILLS));
const she=(k=who)=>voice(P[k].v).f?['she','her','her']:['he','him','his'],cap=s=>s[0].toUpperCase()+s.slice(1);

function tint(){R.style.setProperty('--acc',SW[P[who].c]);for(const k in P)R.style.setProperty('--c-'+k,SW[P[k].c])}

const RB={turn:1.2,fade:.6,offset:.042,twist:3.93,height:.18,blunt:.75,peak:.92,keep:.75,halo:.07},FILM=[207,64,42],CREAM=[234,229,198],RUN_POINTS=8;
const level=v=>RB.peak*v,smooth=(a,b,x)=>{const u=Math.min(1,Math.max(0,(x-a)/(b-a)));return u*u*(3-2*u)};
const ROUND_BEND=.4,GLOW_REACH=[2.4,1.1],FINEST=6;
const across=(x,y)=>{const d=Math.hypot(x,y)||1;return[-y/d,x/d]};
function runsOf(pts,closed){const n=pts.length,steps=closed?n:n-1;if(n<2)return[];
 const ways=Array.from({length:steps},(_,i)=>{const p=pts[i],q=pts[(i+1)%n],x=q.x-p.x,y=q.y-p.y,l=Math.hypot(x,y)||1e-9;return{x:x/l,y:y/l,l}}),way=i=>ways[(i+steps)%steps];
 const bends=pts.map((p,i)=>{if(!closed&&(i===0||i===n-1))return null;const a=way(i-1),b=way(i),bend=Math.abs(Math.atan2(a.x*b.y-a.y*b.x,a.x*b.x+a.y*b.y));
  return bend>ROUND_BEND||bend*p.w>Math.min(a.l,b.l)?null:across(a.x+b.x,a.y+b.y)});
 const front=i=>pts[i%n].front>.5,start=closed?Math.max(0,pts.findIndex((_,i)=>front(i)!==front(i+n-1))):0,runs=[];
 for(let k=0;k<n;){const from=(start+k)%n;let len=1;while(k+len<n&&len<RUN_POINTS&&front(start+k+len)===front(from))len++;k+=len;
  const last=closed?Math.min(len+1,n):Math.min(len+1,n-1-from);if(last<1)continue;
  const mean=key=>{let sum=0;for(let j=0;j<len;j++)sum+=pts[(from+j)%n][key];return sum/len};
  const run={a:pts[from],b:pts[(from+last)%n],level:mean('level'),depth:mean('front'),strips:[],rounds:[]};let strip=[];
  for(let i=from;i<=from+last;i++){const p=pts[i%n],bend=bends[i%n];if(bend){strip.push([p,bend]);continue}
   const a=way(i-1),b=way(i);run.rounds.push(p);if(strip.length)run.strips.push([...strip,[p,across(a.x,a.y)]]);strip=i<from+last?[[p,across(b.x,b.y)]]:[]}
  if(strip.length>1)run.strips.push(strip);runs.push(run)}
 return closed?runs.sort((p,q)=>p.depth-q.depth):runs}
function trace(run,extra,path=new Path2D()){
 for(const strip of run.strips){const side=(sign,[p,[x,y]])=>[p.x+x*sign*(p.w/2+extra),p.y+y*sign*(p.w/2+extra)];
  [...strip.map(rib=>side(1,rib)),...strip.map(rib=>side(-1,rib)).reverse()].forEach(([x,y],i)=>i?path.lineTo(x,y):path.moveTo(x,y));path.closePath()}
 for(const p of run.rounds){const r=p.w/2+extra;path.moveTo(p.x+r,p.y);path.arc(p.x,p.y,r,0,-2*Math.PI,true);path.closePath()}
 return path}
function paint(c,groups,{ink,glow=0,ground}){
 const color=l=>ground?`rgb(${ground.map((g,i)=>Math.round(g+(ink[i]-g)*l))})`:`rgba(${ink},${l})`;
 for(const[pts,closed]of groups){const runs=runsOf(pts,closed);
  if(glow){const lit=runs.filter(r=>r.level>=.3),mean=lit.reduce((s,r)=>s+r.level,0)/(lit.length||1);
   for(const reach of GLOW_REACH){const halo=new Path2D();for(const run of lit)trace(run,reach*glow,halo);c.fillStyle=`rgba(${ink},${mean*RB.halo})`;c.fill(halo)}}
  for(const run of runs){if(run.level<=0)continue;const path=trace(run,0),{a,b}=run;
   if(!ground){c.globalCompositeOperation='destination-out';c.fillStyle='#000';c.fill(path);c.globalCompositeOperation='lighter'}
   if(Math.hypot(b.x-a.x,b.y-a.y)<1e-6)c.fillStyle=color(run.level);
   else{const g=c.createLinearGradient(a.x,a.y,b.x,b.y);g.addColorStop(0,color(a.level));g.addColorStop(1,color(b.level));c.fillStyle=g}
   c.fill(path);c.globalCompositeOperation='source-over'}}}
function ribbon(t,[ax,ay,aw,ah],{thin,thick,floor=.02,tall=1,glow=0,depth=.5,n=240}){
 const ph=t===null?.5:((t/RB.fade+RB.offset)%1+1)%1,g=floor+(1-floor)*Math.sin(Math.PI*ph),turn=2*Math.PI*(t===null?RB.fade*(.5-RB.offset):t)/RB.turn;
 const half=Math.max(0,aw/2-(thin+thick)/2-GLOW_REACH[0]*glow),cx=ax+aw/2,cy=ay+ah/2,pts=[];
 for(let i=0;i<n;i++){const s=i/n*2*Math.PI,x=Math.cos(s),side=Math.sin(s),r=RB.height*Math.sign(side)*Math.abs(side)**RB.blunt,a=RB.twist*x+turn,front=(r*Math.cos(a)/RB.height+1)/2;
  const lit=g+(1-g)*RB.keep*smooth(.6,.95,x);
  pts.push({x:cx+x*half,y:cy+r*Math.sin(a)*half*tall,front,w:(thin+thick*front**1.5)*(.45+.55*lit),level:level(lit*(1-depth+depth*front))})}
 return[[pts,true]]}
const READY={thin:1.04,thick:3.46,glow:160/185},PILLRIBBON={thin:1.3,thick:2.6,floor:.33},MENU={thin:1.1,thick:1.3,tall:2.2,depth:.25,n:160};

const PAUSED_BREATH_SECONDS=4,PAUSED_DIMMEST=.7,PAUSED_DRIFT_POINTS=1;
const MUTED_SHEEN_SECONDS=6,MUTED_BRIGHTNESS=.65;
const PROBLEM_PULSE_SECONDS=3,PROBLEM_REST_BRIGHTNESS=.75,PROBLEM_SWELL=.2,PROBLEM_BREAK_WIDTH=.17;
const ACTING_TWIST_PER_POINT=.05,STILL_LEVEL=.7,CENTRE_SHIFT={listening:-.04,speaking:-.03,needs:6.12};
const STRANDS={listening:{twist:4,turn:1.4,n:70,thin:1.3,thick:2.4},speaking:{twist:3.2,turn:-2.4,n:56,thin:1.4,thick:2.6},needs:{twist:4,turn:2.6,n:64,thin:1.3,thick:2.6},
 acting:{twist:1.5,turn:-1.4,n:40,thin:1.9,thick:1.5,ends:.45},paused:{twist:1.4,turn:0,n:24,thin:1.3,thick:2.4,ends:.3},
 muted:{twist:2.6,turn:MUTED_SHEEN_SECONDS,n:48,thin:1.1,thick:2,ends:.3,bright:MUTED_BRIGHTNESS},problem:{twist:3,turn:0,n:72,thin:1.3,thick:2.4,ends:.3}};
const ARROW={n:16,w:3.1,ends:.55},STRIKE={n:12,w:3.2,ends:.55},RING={n:28,w:2.2,grows:.9,dim:.6,r:4};
const taper=(u,ends)=>{const arch=Math.sin(Math.PI*u);return ends+(1-ends)*arch*(2-arch)};
function band(f,{twist,turn,n,thin,thick,ends=.35,bright=1},t,lightAt=()=>bright,swell=()=>1){const pts=[],spin=turn?2*Math.PI*t/turn:0;
 for(let i=0;i<=n;i++){const u=i/n,[x,y]=f(u),face=Math.abs(Math.cos(twist*(2*u-1)+spin));
  pts.push({x,y,front:face,w:(thin+thick*face**1.5)*taper(u,ends)*swell(u),level:level(lightAt(u)*(.5+.5*face))})}
 return pts}
function solid(f,{n,w,ends=1,closed=false,bright=1}){const pts=[];
 for(let i=0;i<=(closed?n-1:n);i++){const u=i/n,[x,y]=f(u);pts.push({x,y,front:1,w:closed?w:w*taper(u,ends),level:level(bright)})}
 return pts}
const flat=(a,b,y=15)=>u=>[a+(b-a)*u,y],seg=(p,q)=>u=>[p[0]+(q[0]-p[0])*u,p[1]+(q[1]-p[1])*u];
const poly=ps=>{const L=[];let tot=0;for(let i=1;i<ps.length;i++){const l=Math.hypot(ps[i][0]-ps[i-1][0],ps[i][1]-ps[i-1][1]);L.push(l);tot+=l}
 return u=>{let d=u*tot;for(let i=0;i<L.length;i++){if(d<=L[i]||i===L.length-1){const k=L[i]?Math.min(1,d/L[i]):0;return[ps[i][0]+(ps[i+1][0]-ps[i][0])*k,ps[i][1]+(ps[i+1][1]-ps[i][1])*k]}d-=L[i]}}};
const cycle=(t,seconds)=>(1-Math.cos(2*Math.PI*t/seconds))/2;
function strand(s,t,finer){const sin=Math.sin,PI=Math.PI,T=t===null?.4:t,soft=(f,look,...rest)=>band(f,{...look,n:look.n*finer},...rest),firm=(f,look)=>solid(f,{...look,n:look.n*finer});
 if(s==='thinking')return ribbon(t,[2,0,64,30],PILLRIBBON);
 if(s==='listening'){const lv=t===null?STILL_LEVEL:.55+.3*sin(t*2.1)*sin(t*.7);
  return[[soft(u=>[4+60*u,15+sin(PI*u)*(4*sin(u*26+T*4.5)+2.6*sin(u*36-T*6))*(.25+.7*lv)],{...STRANDS.listening,bright:.75+.25*lv},T),false]]}
 if(s==='speaking')return[[soft(u=>[4+60*u,15+sin(PI*u)*11*sin(u*9.4-T*5)*(.75+.25*sin(T*2.3))],STRANDS.speaking,T),false]];
 if(s==='needs')return[[soft(u=>[4+60*u,15-12*Math.exp(-((u-.5)**2)/.012)*(.8+.2*sin(T*2.6))],STRANDS.needs,T),false]];
 if(s==='acting'){const A=t===null?.3:t,e=t===null?50:8+42*Math.min(1,((A*.7)%1+1)%1*1.5),hit=t===null?1:smooth(46,50,e);
  return[[soft(flat(4,e),{...STRANDS.acting,twist:STRANDS.acting.twist+ACTING_TWIST_PER_POINT*e,n:Math.ceil(STRANDS.acting.n*(e-4)/46)},A),false],[firm(poly([[e-6,9],[e,15],[e-6,21]]),ARROW),false],
   [firm(u=>[62+RING.r*Math.cos(2*PI*u),15+RING.r*Math.sin(2*PI*u)],{n:RING.n,w:RING.w+RING.grows*hit,closed:true,bright:RING.dim+(1-RING.dim)*hit}),true]]}
 if(s==='paused'){const breath=t===null?1:cycle(t,PAUSED_BREATH_SECONDS),away=PAUSED_DRIFT_POINTS*(1-breath),look={...STRANDS.paused,bright:PAUSED_DIMMEST+(1-PAUSED_DIMMEST)*breath};
  return[[soft(flat(4-away,27-away),look,0),false],[soft(flat(41+away,64+away),look,0),false]]}
 if(s==='muted')return[[soft(flat(4,64),STRANDS.muted,t===null?0:t),false],[firm(seg([24,25],[44,5]),STRIKE),false]];
 if(s==='problem'){const pulse=t===null?1:cycle(t,PROBLEM_PULSE_SECONDS),near=u=>pulse*Math.exp(-(((u-.5)/PROBLEM_BREAK_WIDTH)**2));
  return[[soft(poly([[4,15],[25,15],[30,7],[38,23],[43,15],[64,15]]),STRANDS.problem,0,u=>PROBLEM_REST_BRIGHTNESS+(1-PROBLEM_REST_BRIGHTNESS)*near(u),u=>1+PROBLEM_SWELL*near(u)),false]]}
 return[]}
function surface(el,w,h){const cw=el.clientWidth,ch=el.clientHeight,d=devicePixelRatio||1;if(!cw||!ch)return null;
 if(el.width!==Math.round(cw*d)||el.height!==Math.round(ch*d)){el.width=Math.round(cw*d);el.height=Math.round(ch*d)}
 const c=el.getContext('2d'),k=Math.min(cw/w,ch/h);c.setTransform(d,0,0,d,0,0);c.clearRect(0,0,cw,ch);c.translate((cw-w*k)/2,(ch-h*k)/2);c.scale(k,k);c.finer=Math.min(FINEST,Math.max(1,Math.ceil(k)));return c}
const inkOf=el=>(getComputedStyle(el).color.match(/[\d.]+/g)||[0,0,0]).slice(0,3).map(Number);
function shape(el,form,t){const c=surface(el,80,36);if(!c)return;const groups=strand(form,still.matches?null:t,c.finer),dy=CENTRE_SHIFT[form]||0;
 c.translate(6,3+dy);paint(c,groups,{ink:inkOf(el)})}
function readying(el,t){const c=surface(el,170,72);if(c)paint(c,ribbon(still.matches?null:t,[.67,0,168.66,72],READY),{ink:CREAM,glow:READY.glow,ground:FILM})}
const BAR={asleep:{f:'asleep'},awake:{f:'asleep',on:1},listening:{f:'listening',on:1},thinking:{f:'thinking',on:1},acting:{f:'acting',on:1},speaking:{f:'speaking',on:1},needs:{f:'needs',on:1,count:'left'},click:{f:'needs',on:1,count:'left',dot:1},
 paused:{f:'paused',on:1},type:{f:'paused'},muted:{f:'muted'},silent:{f:'muted',dot:1},problem:{f:'problem',on:1,dot:1},allow:{f:'problem',dot:1},retry:{f:'problem',dot:1},download:{f:'acting',count:.23},updating:{f:'asleep',count:.41},checking:{f:'asleep',count:1},updated:{f:'speaking'},notUpdated:{f:'problem',dot:1},point:{f:'speaking',on:1},phone:{f:'asleep',phone:1}};
const DROPS=['click','type','silent','problem','allow','retry','updated','notUpdated','phone'],ANSWER_SECONDS=20;
function barStrand(f,t,m){const T=t===null?.4:t,{sin,PI,exp}=Math,wave=h=>u=>[2.5+19*u,m+h(u)];
 const line=(path,look,light,swell)=>{const l={thin:1.2,thick:1.3,ends:.45,turn:0,...look},pts=band(path,l,T,light,swell);
  pts.forEach((p,i)=>{p.level=level((light?light(i/l.n):l.bright??1)*(.72+.28*p.front))});return[pts,false]};
 if(f==='asleep'||f==='muted')return ribbon(null,[.8,m-9,22.4,18],MENU);
 if(f==='thinking')return ribbon(t,[.8,m-9,22.4,18],{...MENU,floor:.6});
 if(f==='listening'){const lv=t===null?STILL_LEVEL:.55+.3*sin(t*2.1)*sin(t*.7);
  return[line(wave(u=>sin(PI*u)*(4.6*sin(u*17+T*4.5)+1.9*sin(u*24-T*6))*(.3+.75*lv)),{twist:2.6,turn:1.4,n:56})]}
 if(f==='speaking')return[line(wave(u=>sin(PI*u)*6.8*sin(u*8-T*5)*(.75+.25*sin(T*2.3))),{twist:2.2,turn:-2.4,n:48})];
 if(f==='needs')return[line(wave(u=>-7.2*exp(-((u-.5)**2)/.017)*(.85+.15*sin(T*2.6))),{twist:2.6,turn:2.6,n:56})];
 if(f==='acting'){const k=t===null?1:Math.min(1,((T*.7)%1)*1.5),e=6+8.6*k,hit=smooth(.85,1,k);
  return[line(flat(2.5,e,m),{twist:.9,turn:-1.4,n:24}),[solid(poly([[e-3.4,m-3.4],[e,m],[e-3.4,m+3.4]]),{n:14,w:2,ends:.6}),false],
   [solid(u=>[19.4+2.1*Math.cos(2*PI*u),m+2.1*sin(2*PI*u)],{n:24,w:1.5+.7*hit,closed:true,bright:.7+.3*hit}),true]]}
 if(f==='paused'){const breath=t===null?1:cycle(t,PAUSED_BREATH_SECONDS),away=.7*(1-breath),look={twist:.5,n:20,thin:1.3,thick:1.1,ends:.7,bright:.65+.35*breath};
  return[line(flat(2.7-away,10.2-away,m),look),line(flat(13.8+away,21.3+away,m),look)]}
 const pulse=t===null?1:cycle(t,PROBLEM_PULSE_SECONDS),near=u=>pulse*exp(-(((u-.5)/.2)**2));
 return[line(poly([[2.5,m],[8,m],[10,m-4.6],[14,m+4.6],[16,m],[21.5,m]]),{twist:1.6,n:60,thin:1.1,thick:1},u=>.78+.22*near(u),u=>1+.15*near(u))]}
const rgb=hex=>[1,3,5].map(i=>parseInt(hex.slice(i,i+2),16));
function barIcon(el,now){const c=surface(el,28,22);if(!c)return;
 const s=BAR[el.dataset.bar],t=still.matches?null:now,tile=s.on?rgb(SW[P[who].c]):null,plain=inkOf(el),ink=tile?[255,255,255]:plain;
 const bar=(width,alpha)=>{c.fillStyle=`rgba(${ink},${alpha})`;c.beginPath();c.roundRect(3,13.4,width,2.2,1.1);c.fill()};
 c.translate(2,2);
 if(tile){c.fillStyle=`rgb(${tile})`;c.beginPath();c.roundRect(0,0,24,18,5);c.fill()}
 paint(c,barStrand(s.f,t,s.count?(s.f==='needs'?10:7):9),{ink,ground:tile});
 if(s.f==='muted'){c.strokeStyle=`rgb(${ink})`;c.lineWidth=1.9;c.lineCap='round';c.beginPath();c.moveTo(6,16);c.lineTo(18,2);c.stroke()}
 if(s.count){bar(18,.32);bar(Math.max(2.2,18*(s.count==='left'?(t===null?.64:1-(t%ANSWER_SECONDS)/ANSWER_SECONDS):s.count)),1)}
 if(s.dot){c.globalCompositeOperation='destination-out';c.beginPath();c.arc(22.4,1.6,4.6,0,7);c.fill();c.globalCompositeOperation='source-over';
  c.fillStyle=`rgb(${plain})`;c.beginPath();c.arc(22.4,1.6,3.2,0,7);c.fill()}
 else if(s.phone){c.globalCompositeOperation='destination-out';c.beginPath();c.roundRect(17.6,-3.6,8.4,11.4,2.6);c.fill();c.globalCompositeOperation='source-over';
  c.strokeStyle=c.fillStyle=`rgb(${plain})`;c.lineWidth=1.3;c.beginPath();c.roundRect(19.1,-2.1,5.4,8.4,1.6);c.stroke();c.fillRect(20.9,4.1,1.8,.9)}}

const mark='<canvas aria-hidden="true"></canvas>';
const icon=k=>`<canvas data-bar="${k}" aria-hidden="true"></canvas>`,enlarged=k=>icon(k)+`<span>${S[k].l}</span>`;
const shapes=()=>[['listening','Listening','Quick ripples that follow your voice'],['thinking','Thinking','A ribbon, turning'],['acting','Acting','An arrow reaching its target'],['speaking','Speaking','A slow, full swell'],['needs','Needs you','One raised point'],['paused','Paused','A gap'],['muted','Muted','Struck through'],['problem','Problem','A break']].map(x=>`<div><canvas data-l="${x[0]}" aria-hidden="true"></canvas><b>${x[1]}</b><span>${x[2]}</span></div>`).join('');
let isFirst=true;
const inSight=e=>{if(isFirst)return true;const r=e.getBoundingClientRect(),near=innerHeight/2;return r.bottom>-near&&r.top<innerHeight+near&&r.right>0&&r.left<innerWidth};
function drawLines(t){$$('canvas[data-l]').filter(inSight).forEach(e=>shape(e,e.dataset.l,'still' in e.dataset?null:t));
 $$('.ready canvas').filter(inSight).forEach(e=>readying(e,t));$$('canvas[data-bar]').filter(inSight).forEach(e=>barIcon(e,t))}
function tick(draw){const t0=performance.now(),now=()=>draw(still.matches?.4:(performance.now()-t0)/1000);
 const frame=()=>{now();isFirst=false;requestAnimationFrame(frame)};requestAnimationFrame(frame);
 new MutationObserver(now).observe(document.body,{childList:true,subtree:true})}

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
 display:'M2 3.5h14v9H2ZM6.5 15.5h5M9 12.5v3',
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
 ear:'M5 7.5a4 4 0 0 1 8 0c0 3-2.6 3.4-2.6 6a2.2 2.2 0 0 1-4.2.9M7.2 7.6a1.8 1.8 0 0 1 3.6 0c0 1.3-1.4 1.5-1.4 2.9',
 search:'M7.5 2.5a5 5 0 1 0 0 10 5 5 0 0 0 0-10ZM11 11l4.5 4.5',
 mic:'M9 2a2.5 2.5 0 0 1 2.5 2.5v4a2.5 2.5 0 0 1-5 0v-4A2.5 2.5 0 0 1 9 2ZM4.5 8.5a4.5 4.5 0 0 0 9 0M9 13v3',
 words:'M2.5 4.5h13M2.5 9h13M2.5 13.5h8',
 apps:'M3.5 2.5h3a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-3a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1ZM11.5 2.5h3a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-3a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1ZM3.5 10.5h3a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-3a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1ZM11.5 10.5h3a1 1 0 0 1 1 1v3a1 1 0 0 1-1 1h-3a1 1 0 0 1-1-1v-3a1 1 0 0 1 1-1Z',
 speaker:'M2 7v4h2.5L8.5 14.5v-11L4.5 7ZM11.5 6.5a3.5 3.5 0 0 1 0 5M13.8 4.3a6.6 6.6 0 0 1 0 9.4',
 says:'M3 3h12a1.5 1.5 0 0 1 1.5 1.5v7A1.5 1.5 0 0 1 15 13H8l-4 3v-3H3a1.5 1.5 0 0 1-1.5-1.5v-7A1.5 1.5 0 0 1 3 3ZM5.5 6.5h7M5.5 9.5h4.5',
 chip:'M5.5 4h7A1.5 1.5 0 0 1 14 5.5v7a1.5 1.5 0 0 1-1.5 1.5h-7A1.5 1.5 0 0 1 4 12.5v-7A1.5 1.5 0 0 1 5.5 4ZM7.5 7.5h3v3h-3ZM6.5 1.5V4M9 1.5V4M11.5 1.5V4M6.5 14v2.5M9 14v2.5M11.5 14v2.5M1.5 6.5H4M1.5 9H4M1.5 11.5H4M14 6.5h2.5M14 9h2.5M14 11.5h2.5',
 cloud:'M5 14a3.5 3.5 0 0 1-.4-7A4.7 4.7 0 0 1 13.6 7.7 3.2 3.2 0 0 1 13.3 14Z',
 laptop:'M4 3.5h10a1 1 0 0 1 1 1V12H3V4.5a1 1 0 0 1 1-1ZM1.5 14.5h15',
 tablet:'M4.5 1.5h9A1.5 1.5 0 0 1 15 3v12a1.5 1.5 0 0 1-1.5 1.5h-9A1.5 1.5 0 0 1 3 15V3a1.5 1.5 0 0 1 1.5-1.5ZM8 13.5h2',
 phone:'M6 1.5h6a1.5 1.5 0 0 1 1.5 1.5v12a1.5 1.5 0 0 1-1.5 1.5H6A1.5 1.5 0 0 1 4.5 15V3A1.5 1.5 0 0 1 6 1.5ZM8 13.5h2'};
const ic=(k,c)=>`<svg width="18" height="18" viewBox="0 0 18 18" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"${c?` style="color:${c};flex:none"`:''}><path d="${IC[k]}"/></svg>`;

const b=(t,off)=>`<button class="b tiny"${off?' disabled':''}>${t}</button>`,row=(h,x='')=>`<div class="top">${mark}<div class="txt">${h}</div>${x}</div>`;
const more=(q,no,yes)=>`<div class="more">${q}<div class="acts"><button class="b">${no}</button><button class="b go">${yes}</button></div><div class="count" title="20 seconds to answer"><i></i></div></div>`;
const S={
 asleep:{l:'Asleep',f:'',st:'is asleep',h:()=>'',w:()=>`Hidden. With the wake phrase on, only “${P[who].w}” is listened for, on this Mac. The menu bar icon stays, outlined.`},
 listening:{l:'Listening',f:'listening',st:'is listening',awake:1,h:()=>row('Search for trains to Florence <span class="un">on fri</span>'),w:()=>'Your words appear as you say them. Words still being worked out are faint. Before you speak, it says “Listening”.'},
 thinking:{l:'Thinking',f:'thinking',st:'is thinking',awake:1,h:()=>row('Thinking'),w:()=>'Shown until the first step or word arrives. After 8 seconds it says “Still waiting”.'},
 acting:{l:'Acting',f:'acting',st:'is working',awake:1,h:()=>row('Pressing Search'),w:()=>{const[s,o]=she();return`From the first step to the end of a task it shows the latest step, with no Thinking in between. Say “stop” or press Esc twice to halt everything. While ${s} is busy, Esc only goes to ${o}.`}},
 speaking:{l:'Speaking',f:'speaking',st:'is speaking',awake:1,h:(k=who)=>row(esc(P[k].say)),w:()=>{const[s,o]=she();return`The reply is shown as ${s} says it. Talk over ${o} and ${s} goes quiet, unless that is turned off in Settings, Voice.`}},
 needs:{l:'Needs you',f:'needs',st:'needs your answer',awake:1,h:()=>row('Send this to Amy in Messages?')+more('<q>Running ten minutes late. Start without me.</q>','Don’t send','Send'),w:()=>'For every message or share, which is read to you first, and anything risky when you only asked a question. Say yes or no, change it in your own words, or click. 20 seconds after she finishes asking, the answer is no.'},
 click:{l:'Needs a click',f:'needs',st:'needs your answer',awake:1,h:()=>row('Delete “Budget 2025.xlsx”?<small>A spoken yes isn’t enough for this</small>')+more('','Keep it','Delete'),w:()=>'For deleting, paying and passwords. A spoken yes isn’t enough: click, or tap the shortcut twice and type yes.'},
 paused:{l:'Paused',f:'paused',st:'is paused',awake:1,h:()=>row('Paused. Say “continue”'),w:()=>{const[s,o]=she();return`Using the mouse or keyboard during a task pauses it at once. Say “continue”, or tell ${o} in your own words to go on, change the task or leave it. If you take over in the middle of a step, ${s} stops instead: “You took over, so I stopped”`}},
 type:{l:'Typing',f:'paused',st:'is asleep',h:(k=who)=>row(`<input id="ask" aria-label="Type a request" placeholder="Ask ${P[k].n}">`,b('Send',1)),w:()=>'Tap the shortcut twice to type, or once while muted. Return sends and Esc closes it. Only now does the pill take the keyboard.'},
 muted:{l:'Muted',f:'muted',st:'is asleep',muted:1,h:()=>row('Microphone off',b('Unmute')),w:()=>'Shown for three seconds when you mute, then only the struck-through menu bar icon remains. While muted, a tap of the shortcut opens typing.'},
 silent:{l:'No sound',f:'muted',st:'is asleep',muted:1,h:()=>row('Your microphone is silent. You can type',b('Dismiss')),w:()=>'Shown once for each microphone that is on and sends nothing but silence: muted at its own switch, or built into a closed laptop. It goes by itself as soon as there is sound.'},
 problem:{l:'Problem',f:'problem',st:'is listening',awake:1,h:()=>row('No internet. Instant commands still work',b('Dismiss')),w:()=>'Each problem says what happened and what still works, with its fix as the button: Dismiss, Raise limit, Connect, Change key, Add credit or AI Settings.'},
 allow:{l:'Missing permission',f:'problem',st:'needs Screen Recording',missing:'Screen Recording',h:()=>row('I need Screen Recording to work',b('Allow')),w:()=>{const[s]=she();return`If a permission is turned off later, ${s} stops and asks for it back, naming the one that is missing. Allow asks macOS again, or opens System Settings. The menu offers “Allow Screen Recording…” too.`}},
 retry:{l:'Couldn’t start',f:'problem',st:'couldn’t start',broken:1,h:()=>row('The download stopped. Check the internet and try again',b('Try again')),w:()=>{const[,,p]=she();return`When ${p} ears or voice can’t start, the pill and the menu both offer Try again. So do a damaged file, a full disk and ears that didn’t start.`}},
 download:{l:'Downloading',f:'acting',st:'is getting ready',notReady:1,h:()=>row('Downloading my ears and voice<small>212 of 920 MB, once only</small><div class="count" style="width:260px;height:5px;margin-top:5px"><i style="width:23%"></i></div>'),w:()=>'If setup is closed before the download ends, the pill shows it. Then “Getting ready” shows while they load, the first time only.'},
 updating:{l:'Updating',f:'',st:'is asleep',update:'downloading',h:()=>'',w:()=>{const[s]=she();return`Hidden. The menu bar icon counts the download, and ${s} works as always until the new version goes in.`}},
 updated:{l:'Updated',f:'speaking',st:'is asleep',h:()=>row(`Updated to ${NEXT}`),w:()=>{const[s]=she();return`Shown for three seconds once ${s} has opened again.`}},
 notUpdated:{l:'Not updated',f:'problem',st:'is asleep',update:'stopped',h:()=>row(UPDATES.stopped.t(),b('Try again')),w:()=>'Says why, once. The old version stays, and Settings, General keeps the reason.'},
 point:{l:'Pointing',f:'speaking',st:'is speaking',awake:1,h:()=>row('It’s the Search button, on the right'),w:()=>{const[s]=she();return`When you ask how to do something, ${s} rings the place instead of clicking, and says in the pill what to do. The marks float above every app, let clicks through, and clear at your next request or after 45 seconds.`}},
 phone:{l:'Device connected',f:'speaking',st:'is asleep',h:()=>row('Device connected<small>Safari on iPhone, since 14:12</small>',b('Disconnect')),w:()=>{const[s]=she();return`When a paired device connects, this drops from the icon and slips back after eight seconds, unless the mouse rests on it. While the device stays connected, a small phone takes the place of the dot, and while ${s} is asleep the menu keeps the words and Disconnect, which signs the device out.`}}};

const NOW='1.9.1',NEXT='1.9.2',ISOUT=`Version ${NEXT} is available`;
const UPDATES={
 new:{l:'A new version',i:'asleep',t:()=>ISOUT,v:()=>btn('Update'),m:`Update to ${NEXT}`,w:'Update does the rest: download, check, change over and open again. The icon stays as it is.'},
 downloading:{l:'Downloading',i:'updating',done:.41,t:()=>`Downloading ${NEXT}, 12 of 30 MB`,v:()=>btn('Cancel'),m:`Downloading ${NEXT}, 12 of 30 MB`,off:1,w:'A lost connection is tried twice more, from where it stopped.'},
 checking:{l:'Checking',i:'checking',t:()=>`Checking ${NEXT}`,v:()=>'<i class="spin"></i>',m:`Checking ${NEXT}`,off:1,w:'The file, the signature and the version. It takes a moment.'},
 waiting:{l:'Ready, but busy',i:'speaking',t:()=>`${NEXT} is ready, and goes in once ${P[who].n} is free`,v:()=>btn('Cancel'),m:()=>`${NEXT} goes in once ${P[who].n} is free`,off:1,w:'Work, speech and a connected device are never interrupted.'},
 stopped:{l:'The download stopped',i:'notUpdated',bad:1,t:()=>'The download stopped. Check the internet',v:()=>two(btn('Download'),btn('Try again')),m:`Update to ${NEXT}`,head:'Try again',w:'Only what another try can fix offers Try again.'},
 failed:{l:'It didn’t start',i:'notUpdated',bad:1,t:()=>`${NEXT} didn’t start, so ${NOW} is back`,v:()=>btn('Download'),m:`${ISOUT}…`,head:'Download',w:'The old version is kept until the new one has started. Every other failure looks like this, with its own reason, such as “There isn’t enough free space on this Mac”.'},
 refused:{l:'Not signed as Samantha',i:'notUpdated',bad:1,t:()=>'The new version isn’t signed as Samantha, so it wasn’t installed',v:()=>btn('Check now'),head:'Dismiss',w:'No Download here: a file that failed the check shouldn’t be opened by hand either.'},
 local:{l:'Built on this Mac',i:'asleep',t:()=>`${ISOUT}. This copy was built on this Mac, so it can’t update itself`,v:()=>btn('Download'),m:`${ISOUT}…`,w:'macOS would see the release as another app and ask for every permission again.'},
 place:{l:'Not in Applications',i:'asleep',t:()=>`${ISOUT}. To update here, move Samantha to Applications first`,v:()=>btn('Download'),m:`${ISOUT}…`,w:'Opened from the disk image, or kept apart by macOS after a download. Where the account can’t change the folder, it says that instead.'}};
const menuUpdate=(k,it)=>{const u=UPDATES[k];return u?.m?it(typeof u.m==='function'?u.m():u.m,'',u.off):''};

const headOf=(h,isBold)=>{const box=document.createElement('div');box.innerHTML=h;const words=box.querySelector('.txt'),part=q=>box.querySelector(q)?.outerHTML??'';
 return `<div class="head"><span>${isBold?`<b>${words.innerHTML}</b>`:words.innerHTML}</span>${part('.more')}${part('.top>.b')}</div>`};
const head=k=>['asleep','thinking','type','updating'].includes(k)?'':headOf(S[k].h(),DROPS.includes(k)||S[k].f==='needs');
const scene=text=>{const[top,...tiles]=text.split('|').map(x=>x.split(':'));return`<svg class="hills" viewBox="0 250 1000 350" preserveAspectRatio="none"><use href="#hills"/></svg><div class="menubar"><b>Safari</b><span class="hide">File</span><span class="hide">Edit</span><div class="r"><span class="mic">${icon(top[0])}</span><span>Sat 14:20</span></div></div>`
 +(DROPS.includes(top[0])?`<div class="pill small">${S[top[0]].h()}</div>`:'')+`<div class="glyphs">${tiles.map(([k,words])=>`<div>${icon(k)}<span>${words??S[k].l}</span></div>`).join('')}</div>`};
const sw=(on,l)=>`<button class="sw" role="switch" aria-checked="${on}" aria-label="${l}"></button>`;
const r=(t,s,v)=>`<div><span>${t}${s?`<small>${s}</small>`:''}</span>${v}</div>`,g=(...x)=>`<div class="group">${x.join('')}</div>`;
const val=t=>`<span class="val">${t}</span>`,pop=t=>`<span class="val pop">${t}</span>`,ok=t=>`<span class="ok">✓ ${t}</span>`;
const btn=(t,a='')=>`<button class="b"${a}>${t}</button>`,two=(...x)=>`<span class="acts" style="flex:none;align-items:center">${x.join('')}</span>`;
const onThisMac=(model,checking)=>`<div class="local"><div class="lr"><span>On this Mac<small>Ollama, LM Studio or llama.cpp</small></span>${btn('Cancel')}</div><div class="lr"><span>Server</span><span class="inp">http://localhost:11434/v1</span></div><div class="lr"><span>Model<small>Found on that server. It must read pictures and use tools</small></span>${pop(model)}</div><div class="lr"><a class="lnk" href="https://ollama.com/download">Get Ollama</a><span class="acts">${checking?'<i class="spin"></i>':''}<button class="b go"${checking?' disabled':''}>Connect</button></span></div></div>`;
const sh=t=>`<p class="sh">${t}</p>`,note=t=>`<p class="sub">${t}</p>`,quiet=t=>`<span class="sub">${t}</span>`;
const hr=(k,t,d)=>`<div><span class="ic">${ic(k)}</span><span style="flex:1">${t}<small>${d}</small></span></div>`;
const PERMS=[['Microphone','To hear you.'],['Accessibility','To press buttons and type for you.'],['Screen Recording','To see the screen at each step of a task. macOS may ask to reopen the app.']];
const setupPermissions=()=>g(...PERMS.map(([n,w],i)=>r(n,w,i?btn('Allow',` aria-label="Allow ${n}"`):ok('Allowed'))));
const SENT=['What is heard while awake, as text, with the date and time, and when you last talked','The character in use, and what it calls you','Its settings, whether Face to Face is up, and the device you use','The name of the app and window in front','A picture of the screen, in a task or when you ask about it','The control with the cursor, the ones looked up by name, and the items of a list or menu','The text of a page or box, when a task needs it read','The answer of an AI tool, after a message was sent to it','What a terminal command prints, if you turned those on','The goal of a task in progress, and what is left','Each conversation as it ends, and notes from past ones, when memory is on','The part of your history looked up, when you ask about earlier','What was learned that fits your request'];
const NEVER=['Your voice','Password fields','Password managers, and apps you exclude'];
const list=(t,x)=>`<div><b>${t}</b><ul>${x.map(l=>`<li>${l}</li>`).join('')}</ul></div>`;
const sent=c=>`<div class="group"><div><div class="sent" style="flex:1">${list(`Sent to ${c}`,SENT)}${list('Never sent',NEVER)}</div></div></div>`;
const whoCards=()=>Object.entries(P).map(([k,p])=>`<button data-v="${k}" aria-pressed="${k===who}"><canvas data-l="speaking" data-still aria-hidden="true" style="background:var(--c-${k})"></canvas><b>${p.n}</b><small>${p.k}</small></button>`).join('');
const MANAGERS='Passwords, Keychain Access, 1Password, Bitwarden, Dashlane, LastPass, KeePassXC, Keeper, Enpass, NordPass, Proton Pass, Strongbox and RoboForm';
const LESSONS=[['text Amy','use WhatsApp','Taught 19 Dec 2026'],['my list','the Shopping note in Notes','Taught 16 Dec 2026'],['Turn on dark mode','Opened System Settings, Pressed Appearance in System Settings, Pressed Dark in System Settings','Learned 18 Dec 2026']];
function help(inSettings){const p=P[who],[s,o,his]=she(),S1=cap(s);
 return sh(`Talking to ${p.n}`)+g(hr('wave',`Say “${p.w}”`,`Then ask in English, in your own words. ${p.n} listens until you pause.`),hr('keys','Or press ⌃⌥ Space','Tap to talk, hold while you speak, or tap twice to type. While muted, a tap types.'),hr('moon',`Say “Goodbye ${p.n}”`,`${S1} goes back to sleep, and also sleeps after 5 minutes of quiet.`),hr('display','Face to Face',`Leave this Mac alone, or say “show yourself”, and ${s} fills the screen. Move the mouse or press a key to get it back. Settings, General has the choices.`),hr('lockshield','Cover or lock this Mac','Say “cover the screen”, or “I’m leaving” and yes, and every screen is hidden until someone touches this Mac, which locks it. Or say “lock the Mac”. The microphone is off until you’re back.'),hr('bolt','Instant commands','Said on their own, “scroll down”, “open Safari” or “new tab” happen at once on this Mac. Anything more goes to your AI.'))
 +sh(`While ${s} works`)+g(hr('hand','Say “Stop”, or press Esc twice',`${S1} stops whatever ${s} is doing. While ${s} is busy, Esc only goes to ${o}.`),hr('shield',`${S1} asks first`,'Deleting, paying and other risky steps wait for your yes.'),hr('bulb',`Teach ${o}`,`Say “Remember that my list is the Shopping note in Notes”. Settings, Learned shows what ${s} knows.`))
 +g(hr('lock','Your voice stays on this Mac',`Your words go to your AI as text, with the app in front and ${his} notes. When a request needs it, the screen goes too. Settings, Privacy shows more.`),hr('clock',`${S1} remembers`,`Ask “What did I tell Amy yesterday?” and ${s} looks it up. History, in the menu bar, shows it all. Clear it, or forget any note.`),hr('bar',`Find ${o} in the menu bar`,`The icon moves with what ${s} does. Click it to read the words, mute ${o}, type a request or open Settings. For a pill on the screen instead, turn off Menu bar only in Settings, General.`))
 +(inSettings?g(r('More help','Every voice command, setup, AI choices and privacy, on GitHub','<span class="lnk">Open the guide</span>')):'')}
const PLACES=['Top left','Top center','Top right','Bottom left','Bottom center','Bottom right'],SIZES=['Small','Large'];
const places=(size='large')=>`<svg class="hills" viewBox="0 0 1000 600" preserveAspectRatio="xMidYMax slice"><use href="#hills"/></svg><div class="menubar"><b>Finder</b><span class="hide">File</span><span class="hide">Edit</span><span class="hide">View</span><div class="r"><span class="mic">${icon('awake')}</span><span>Sat 14:20</span></div></div>`
 +PLACES.map(()=>`<div class="pill ${size}"><div class="top"><canvas data-l="speaking" data-still aria-hidden="true"></canvas><div class="txt">I’ll be here</div></div></div>`).join('');
const day=[['09:30','Design review'],['14:00','Call with the studio'],['19:30','Dinner with Amy']];
const faceDesk=(view='her',form='thinking',words='')=>{const line=`<canvas data-l="${form}" aria-hidden="true"></canvas><p>${words}</p>`,win=c=>`<div class="app ${c}"><header><div class="lights"><i></i><i></i><i></i></div><b>Tomorrow</b></header><div class="page">${day.map(([at,what])=>`<div><span>${at}</span>${what}</div>`).join('')}</div></div>`;
 return `<div class="desk" data-v="${view}"><svg class="hills" viewBox="0 0 1000 600" preserveAspectRatio="xMidYMax slice"><use href="#hills"/></svg><div class="menubar"><b>Calendar</b><span class="hide">File</span><span class="hide">Edit</span><span class="hide">View</span><div class="r"><span class="mic">${icon('asleep')}</span><time>14:20</time></div></div>${win('')}`
  +`<div class="red"></div>${win('shown')}<div class="film"><i></i><svg class="hills" viewBox="0 250 1000 350" preserveAspectRatio="none"><use href="#hills"/></svg></div><div class="her">${line}</div><div class="strip">${line}</div><div class="black"></div></div>`};
const layout={place:'Top center',size:'Large',isBar:true},PLAYED=['listening','thinking','acting','speaking'];let played=0;
const WIFI='<svg width="18" height="14" viewBox="0 0 18 14" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><path d="M1.5 5a11 11 0 0 1 15 0M4.3 8a7 7 0 0 1 9.4 0"/><circle cx="9" cy="11.4" r=".9" fill="currentColor"/></svg>';
const BATTERY='<svg width="26" height="13" viewBox="0 0 26 13" fill="none" stroke="currentColor" aria-hidden="true"><rect x=".5" y=".5" width="22" height="12" rx="3.6" opacity=".5"/><rect x="2" y="2" width="15" height="9" rx="2.2" fill="currentColor" stroke="none"/><path d="M24.5 4.5v4" stroke-width="1.6" stroke-linecap="round" opacity=".5"/></svg>';
const choice=(name,key,all)=>`<select data-layout="${key}" aria-label="${name}"${layout.isBar?' disabled':''}>${all.map(x=>`<option${x===layout[key]?' selected':''}>${x}</option>`).join('')}</select>`;
const faceRows=()=>{const[s,o]=she(),n=P[who].n;return g(r(`<span class="facing"><canvas data-l="thinking" aria-hidden="true"></canvas><span>Face to Face<small>When you leave this Mac, ${n} fills the screen. ${cap(s)} still listens, talks and works. Touch the mouse or a key to get your screen back</small></span></span>`,'',sw(true,'Face to Face')),
 r('Comes up after','Without anyone touching this Mac',pop('5 minutes')),r('Show the work',`The window ${n} is working in, live. Off shows ${o} instead`,sw(true,'Show the work')))};
const pillRows=()=>{const off=layout.isBar?' class="off"':'';return sh('Pill')+`<div class="group"><div class="pv"><div class="prev" role="img"></div></div>`
 +r('Menu bar only','No pill. The icon moves, and a click shows the words',`<button class="sw" data-only role="switch" aria-checked="${layout.isBar}" aria-label="Menu bar only"></button>`)
 +`<div${off}><span>Position<small>Where ${she()[0]} shows on the screen you are using</small></span>${choice('Position','place',PLACES)}</div><div${off}><span>Size</span>${choice('Size','size',SIZES)}</div></div>`};
function seat(slot,pill,isDrop){const[y,x]=layout.place.split(' ');slot.style.alignItems=isDrop||y==='Top'?'flex-start':'flex-end';slot.style.justifyContent=isDrop?'flex-end':{left:'flex-start',center:'center',right:'flex-end'}[x];
 pill.classList.toggle('small',isDrop||layout.size==='Small');pill.classList.toggle('drop',isDrop)}
function drawPreviews(){const k=still.matches?'speaking':PLAYED[played%PLAYED.length],on=layout.isBar;
 $$('.prev').forEach(e=>{
  e.setAttribute('aria-label',on?'Preview: the menu bar icon, enlarged. No pill shows.':`Preview: the ${layout.size.toLowerCase()} pill at the ${layout.place.toLowerCase()} of a screen.`);
  e.innerHTML=`<svg class="hills" viewBox="0 0 1000 600" preserveAspectRatio="xMidYMax slice"><use href="#hills"/></svg><div class="scaled"><div class="menubar"><b>Safari</b><span class="hide">File</span><span class="hide">Edit</span><span class="hide">View</span><div class="r"><span class="mic">${icon(on?k:'awake')}</span>${WIFI}${BATTERY}<span>14:20</span></div></div><div class="app"><header><div class="lights"><i></i><i></i><i></i></div></header><div class="page"><div class="fake" style="width:70%"></div><div class="fake" style="width:88%"></div><div class="fake" style="width:50%"></div></div></div>${on?'':'<div class="slot"><div class="pill"></div></div>'}</div>`;
  if(!on){const pill=e.querySelector('.pill');pill.innerHTML=k==='speaking'?row('I’ll be here'):S[k].h();pill.querySelector('canvas').dataset.l=k;seat(e.querySelector('.slot'),pill,false);return}
  const box=e.getBoundingClientRect(),at=e.querySelector('.mic').getBoundingClientRect(),middle=at.left+at.width/2-box.left,left=Math.min(middle-56,box.width-120);
  e.insertAdjacentHTML('beforeend',`<div class="loupe" style="left:${left}px;--at:${middle-left}px">${icon(k)}<span>${S[k].l}</span></div>`)})}
const part=(k,i,name,about='')=>`<div class="part" data-k="${k}">${ic(i)}<div><b>${name}</b>${about?`<small>${about}</small>`:''}</div></div>`;
const flow=(name,parts,links)=>`<div class="flow ${name}"><svg></svg>${parts}${links.map(([from,to,says='',kind=''])=>`<em class="${kind}" data-from="${from}" data-to="${to}">${says}</em>`).join('')}</div>`;
const message='<div class="win message"><header><div class="lights"><i></i><i></i><i></i></div><b>Amy</b></header><p>Are you close?</p><div><span>On my way</span><b>Send</b></div></div>';
const sees=()=>{const step=(k,n,title,inside)=>`<div class="step" data-k="${k}"><strong><i>${n}</i>${title}</strong>${inside}</div>`,line=(role,name,n='')=>`<li${n===2?' class="on"':''}>${n?`<i>${n}</i>`:''}${role} <b>${name}</b></li>`;
 return flow('sees',step('window',1,'A window',`<p>of a Mac app, or a page in your browser</p>${message}`)
  +step('ways',2,'She reads it in two ways',`<div class="part tree"><div><b>The accessibility tree</b><small>what macOS lists in the window</small></div><ul>${line('window','Amy')}${line('text','Are you close?')}${line('text field','Message',1)}${line('button','Send',2)}</ul></div><div class="part"><div class="thumb">${message}</div><div><b>A picture</b><small>how it looks, and what the list leaves out, like a drawing</small></div></div>`)
  +step('acts',3,'She acts',part('ai','chip','Your AI','“Press number 2.”')+part('gate','shield','The safety gate','“Send”. Did you ask for it?')+part('press','cursor','She presses it','right in the app')),
  [['window','ways'],['ways','acts'],['ai','gate'],['gate','press'],['acts','window','She waits for the window to change, and looks again until it’s done','loop']])};
const swap=(i,name,about)=>`<div class="swap ${i}">${ic(i)}<b>${name}</b><small>${about}</small></div>`;
const works=()=>flow('works','<div class="note" style="grid-area:head"><strong>On your Mac</strong><p>Your voice goes nowhere else. With a model on your Mac, it all stays.</p></div><p class="note" style="grid-area:note">Every step passes the safety gate.</p>'
 +part('screen','bar','The screen','a picture and searches')+part('mic','mic','Microphone')+part('detector','wave','Voice detector','Silero')+part('text','words','Parakeet','speech to text')+part('instant','bolt','Instant?','one whole command')
 +part('gate','shield','Safety gate','asks you first')+part('apps','apps','Your apps')+part('voice','says','Kokoro','text to speech')+part('speaker','speaker','Speaker')+`<div class="part" data-k="ai">${ic('chip')}<b>Your AI</b>${swap('laptop','On your Mac','Ollama, LM&nbsp;Studio or&nbsp;llama.cpp')}<i>or</i>${swap('cloud','In the cloud','Claude, DeepSeek or&nbsp;OpenAI, with your own key. What goes to it leaves your&nbsp;Mac.')}</div>`,
 [['mic','detector'],['detector','text'],['text','instant'],['instant','gate','an instant command'],['gate','apps'],['screen','ai','when it’s needed'],['instant','ai','anything else, as text, with the app and her notes'],['ai','gate','steps to take'],['ai','voice','words to say'],['voice','speaker']]);
const home=()=>flow('home',`<div class="step" data-k="devices"><strong>Your devices</strong>${part('phone','phone','Phone')}${part('tablet','tablet','Tablet')}${part('computer','laptop','Another computer')}</div><div class="step" data-k="mac"><strong>Your Mac at home</strong><p>A Mac that stays on, like a Mac mini</p><div class="inside">${part('her','mic','Samantha','hears you and talks back')}${part('model','chip','Your model','through Ollama, LM&nbsp;Studio or&nbsp;llama.cpp')}${part('apps','apps','Your apps','she clicks and types for you')}</div></div>`,
 [['devices','mac','Remote, direct and encrypted'],['her','model','thinks with'],['her','apps','works in']]);
const tie=flow=>{const all=flow.getBoundingClientRect(),place=k=>{const r=flow.querySelector(`[data-k=${k}]`).getBoundingClientRect(),l=r.left-all.left,t=r.top-all.top;return{l,t,r:l+r.width,b:t+r.height,x:l+r.width/2,y:t+r.height/2,w:r.width,h:r.height}};
 const tip=(x,y,dx,dy)=>`M${x-9*dx-6*dy} ${y-9*dy-6*dx}L${x} ${y}L${x-9*dx+6*dy} ${y-9*dy+6*dx}`;
 const lines=[...flow.querySelectorAll('em')].map(e=>{const a=place(e.dataset.from),b=place(e.dataset.to),isBeside=a.r<=b.l||b.r<=a.l;let d,x,y,w='';
  if(e.className==='loop'){
   if(isBeside){[x,y]=[(a.x+b.x)/2,a.b+48];d=`M${a.x} ${a.b}V${y-20}Q${a.x} ${y} ${a.x-20} ${y}H${b.x+20}Q${b.x} ${y} ${b.x} ${y-20}V${b.b}`+tip(b.x,b.b,0,-1)}
   else{const side=a.r+18;[x,y]=[a.x,a.b+36];d=`M${a.r} ${a.y}H${side-12}Q${side} ${a.y} ${side} ${a.y-12}V${b.y+12}Q${side} ${b.y} ${side-12} ${b.y}H${b.r}`+tip(b.r,b.y,-1,0)}}
  else if(isBeside){const from=a.r<=b.l?a.r:a.l,to=a.r<=b.l?b.l:b.r;[x,y,w]=[(from+to)/2,a.h<b.h?a.y:b.y,Math.abs(to-from)-8];d=`M${from} ${y}H${to}`+tip(to,y,Math.sign(to-from),0)}
  else{const from=a.b<=b.t?a.b:a.t,to=a.b<=b.t?b.t:b.b;[x,y]=[a.w<b.w?a.x:b.x,(from+to)/2];d=`M${x} ${from}V${to}`+tip(x,to,0,Math.sign(to-from))}
  e.dataset.way=w?'beside':'on';e.style.cssText=`left:${x}px;top:${y}px;${w?`width:${w}px`:''}`;return d});
 flow.querySelector('svg').innerHTML=`<path d="${lines.join('')}"/>`};
const knows=()=>sh(`What ${she()[0]} knows`)+g(...LESSONS.map(([when,how,at])=>r(`“${when}”<br>${how}`,at,two(btn('Edit'),btn('Forget')))));
const versionRow=k=>{const u=UPDATES[k]??{t:()=>'Up to date. Checked 2 hours ago',v:()=>btn('Check now')};return g(`<div><span class="upd">Version ${NOW}<small${u.bad?' style="color:var(--warn)"':''}>${u.t()}</small>${u.done?`<span class="prog"><i style="width:${u.done*100}%"></i></span>`:''}</span>${u.v()}</div>`)};
const T={
 General:()=>g(r('Shortcut','Tap to talk, hold to push to talk, tap twice to type',pop('⌃⌥ Space')),r('Open at login','Starts again after you restart the Mac',sw(false,'Open at login')),r('Keep this Mac awake',`While ${she()[0]} runs, it doesn’t sleep, turn off its display or lock by itself, also on battery`,sw(true,'Keep this Mac awake')),r('Chimes',`When ${she()[0]} wakes, sleeps, asks or is stopped`,sw(true,'Chimes')))+faceRows()+pillRows()
  +versionRow(),
 Characters:()=>g(...Object.entries(P).map(([k,p])=>{const v=voice(p.v);return r(`<i class="dot" style="background:var(--c-${k})"></i>${p.n}`,`“${p.w}”. ${v.n}, ${about(v)}`,two(k===who?val('In use'):btn('Use',` data-use="${k}"`),btn('Edit')))}))
  +`<div class="acts" style="max-width:360px">${btn('New character')}${btn('Import…')}<button class="b pop">Export</button></div>`
  +g(r('Let more than one answer','Each answers to its own name. This can wake them by mistake more often',sw(false,'Let more than one answer'))),
 Voice:()=>{const p=P[who],[s,o]=she();return g(r('Wake phrase',`Listens for “${p.w}” on this Mac only`,sw(true,'Wake phrase')),r('Stay awake for',`After you stop talking. Say “Goodbye ${p.n}” to end sooner`,pop('5 minutes')),r('Interrupt by talking',`Talk over ${o} and ${s} goes quiet`,sw(true,'Interrupt by talking')))
  +g(r('Microphone','',pop('Same as the Mac')),r('Speaker','',pop('Same as the Mac')),r(quiet('The Mac’s own are chosen in macOS'),'',btn('Sound Settings…')))
  +sh('Ears and voice')+g(r('Listening','Turns what you say into text',ok('Ready')),r('Voice','Speaks the replies',ok('Ready')))
  +note('Both run on this Mac. They download once, then work without the internet, and your voice goes nowhere but this Mac.')},
 AI:()=>g(onThisMac('qwen3.5:27b'),r('Claude','Key saved on this Mac',two(val('In use'),btn('⋯',' aria-label="More for Claude"'))),r('DeepSeek','Not connected',btn('Add key')),r('OpenAI','Not connected',btn('Add key')))
  +note('Keys stay on this Mac, with Samantha’s settings. What you say goes to the AI in use as text, and the screen when a request needs it.')
  +g(r('Thinking','Off is fastest. Turns on by itself after two failed tries',pop('Off')),r('Used today','',val('48,200 tokens')),r('Daily limit','Instant commands still work when it is reached',pop('Off'))),
 Control:()=>{const[s]=she();return g(r('Ask before','Deleting, paying and passwords always ask, and need a click',pop('Risky actions')),r('Work in',`With one app chosen, ${s} does nothing in the others`,pop('Any app')),r('Pace',`Slow shows each place for a moment before ${s} acts there`,pop('Normal')),r('Write messages in','With one app chosen, you don’t have to name it',pop('The app you name')),r('Return to your app',`After ${s} wrote in another one`,sw(true,'Return to your app')),r('Terminal commands',`${cap(s)} shows the command and always asks first`,sw(false,'Terminal commands')))
  +sh(`Apps ${s} never looks at`)+g(r('Password managers',MANAGERS,val('Always')),`<div>${btn('Add app…')}</div>`)},
 Remote:()=>g(r('Remote','Ready. Your paired devices can reach this Mac',sw(true,'Remote')))
  +sh('Devices')+g(r('Safari on iPhone','Connected now',btn('Forget')),r('Chrome on Android','Last used yesterday',btn('Forget')),`<div><span></span>${btn('Pair a device…')}</div>`)
  +sh('While a device uses this Mac')+g(r('Cover','Hides every screen from the device’s first request until a touch at the Mac, which locks it',sw(true,'Cover')),r('Cover shows','',pop('Her animation')),r('Mac’s password','Sealed on this Mac. Unlocks it from your device',btn('Change…')))
  +note('No device can reach this Mac while it’s asleep. Keep this Mac awake, in General, stops it from going to sleep by itself, also when it’s locked. Closing its lid or choosing Sleep can still put it to sleep. A few strict networks block the direct link. The page on the device says so when that happens.'),
 Learned:()=>{const[s,o]=she();return g(r(`Learn from what ${s} does`,`When a task works, ${s} keeps the steps, so next time ${s} knows which app and which way you mean`,sw(true,`Learn from what ${s} does`)))
  +knows()
  +`<div class="lr">${btn('Add…')}${btn('Forget All…')}</div>`
  +sh('Didn’t work lately')+g(r('“Order my usual coffee”','Pressed Order in Coffee Shop: The shop is closed until eight.<br>18 Dec 2026 at 18:05',btn(`Teach ${cap(o)}…`)))},
 Permissions:()=>g(...PERMS.map(([n,w])=>r(n,w,ok('Allowed'))))+note('I work only with all three allowed.')
  +g(r('Turn a permission off','Under Privacy & Security in System Settings',btn('Open System Settings'))),
 Privacy:(to='Anthropic')=>{const n=P[who].n;return sh('History')+g(r('Keep history',`Your conversations and actions, day by day, on this Mac only. ${n} looks things up in it when you ask about earlier. Anything said about a password or code is left out, and card numbers are hidden. Older days are deleted`,pop('A month')),r(quiet('Search past days, or clear them'),'',btn('Show History…',' data-h="Conversations"')))
  +sh('Memory')+g(r('Remember past conversations',`When a conversation ends, ${n} keeps a short note of it, to pick up where you left off`,sw(true,'Remember past conversations')),r(quiet('Read the notes, or forget them'),'',btn('Show Memories…',' data-h="Memories"')))
  +sh('What is sent')+sent(to)+note(`With Remote on, the conversation, ${n}’s voice, pictures of the screen and these settings also go to the device you connect, encrypted.`)
  +g(r('Delete my data','Removes models, keys, settings, history, memories, what was learned, your own characters, paired devices and the Mac’s password',btn('Delete…')))},
 Help:()=>help(true)};
document.addEventListener('animationiteration',({target,animationName})=>animationName==='reach'&&target.parentElement.classList.toggle('wide'));
{const dark=matchMedia('(prefers-color-scheme:dark)'),look=()=>{R.dataset.look=dark.matches?'dark':'light';tint()};look();dark.addEventListener('change',look)}
