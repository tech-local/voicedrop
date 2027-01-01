import { projection } from "./assets/key.js";

const $ = selector => document.querySelector(selector);
const motion = matchMedia("(prefers-reduced-motion: reduce)");
const stage = $(".instrument");
const pad = $(".pad");
const model = $(".model");
const display = $("#display");
const device = $("#device");
const signal = $(".signal");
const ctx = signal.getContext("2d");
const lcd = display.getContext("2d");

const formatTime = seconds => "0:" + String(Math.floor(Math.max(0,seconds))).padStart(2, "0");
const clamp = n => Math.max(0, Math.min(1,n));

// The display sits on the same plane as the glass in the orthographic render.
function fit() {
  const a = projection.topLeft, b = projection.topRight, c = projection.bottomLeft;
  const w = display.clientWidth, h = display.clientHeight;
  display.style.transform = `matrix(${b[0]-a[0]},${(b[1]-a[1])*h/w},${(c[0]-a[0])*w/h},${c[1]-a[1]},${a[0]*w},${a[1]*h})`;
  const ratio = Math.min(2, devicePixelRatio);
  signal.width = Math.round(signal.clientWidth * ratio);
  signal.height = Math.round(signal.clientHeight * ratio);
  ctx.setTransform(ratio,0,0,ratio,0,0);
  draw(performance.now());
}
function bar(c,x,y,width,h) {
  c.beginPath();
  c.roundRect(x,y,width,h,width/2);
  c.fill();
}
// The film loads on request. The link also works without dialog support or JS.
const demo = $("#demo");
const film = demo.querySelector("video");
const watch = $(".watch");
if (typeof demo.showModal === "function") {
  watch.addEventListener("click", event => {
    if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    demo.showModal();
    if (film.hidden) return;
    film.currentTime = 0;
    film.play().catch(() => { /* Native controls remain available. */ });
  });
  demo.querySelector(".close").addEventListener("click", () => demo.close());
  demo.addEventListener("click", event => {
    if (event.target !== demo) return;
    const rect = demo.getBoundingClientRect();
    if (event.clientX < rect.left || event.clientX > rect.right ||
        event.clientY < rect.top || event.clientY > rect.bottom) demo.close();
  });
  demo.addEventListener("close", () => { film.pause(); watch.focus({ preventScroll: true }); });
  film.addEventListener("error", () => {
    film.hidden = true;
    demo.querySelector(".film-error").hidden = false;
  });
}

// Animate one short example of Auto, then a saved choice. Any manual input
// owns the preview from that point, including tabbing into the radio group.
const preview = $(".preview");
const examples = $(".examples");
let tour;
function stopTour() {
  tour?.disconnect();
  clearTimeout(firstStep);
  clearTimeout(lastStep);
  examples.setAttribute("aria-live","polite");
}
let firstStep, lastStep;
if (!motion.matches) {
  tour = new IntersectionObserver(([entry]) => {
    if (entry.intersectionRatio < .65 || document.hidden) return;
    tour.disconnect();
    firstStep = setTimeout(() => { preview.querySelector('[value="text"]').checked=true; }, 1650);
    lastStep = setTimeout(() => { preview.querySelector('[value="both"]').checked=true; }, 3450);
  }, {threshold:.65});
  tour.observe(preview);
  for (const event of ["pointerdown","focusin","change"]) {
    preview.addEventListener(event,stopTour,{once:true});
  }
  motion.addEventListener("change", stopTour, {once:true});
} else stopTour();

// The interactive demo is synthetic. No audio input, pasteboard or recording APIs.
let press=0, start=0, held=false, releaseTime=0, visible=true;
let timer=0, lastFrame=0, handle=0, pointer=null, pending=null;
let lowMotionTimer=0;
let targetX=0,targetY=0,tiltX=0,tiltY=0;
let animateUntil=performance.now()+4600;
const frames=[new Image()]; frames[0].src=device.src;
const hint=$("#instruction span");
const outcome=$("#outcome");
function loadFrames(){
  if(motion.matches || frames.length>1) return;
  for(let i=1;i<=5;i++){
    const im=new Image();
    im.decoding="async";
    im.src=new URL(`./assets/fn${i}.webp`,import.meta.url).href;
    frames.push(im);
  }
}
function setVisual(t){
  const frame=motion.matches?0:Math.round(press*5);
  const img=frames[frame];
  if(img?.complete && img.naturalWidth && device.src!==img.src) device.src=img.src;
  if(motion.matches){model.style.removeProperty("transform");return;}
  const hover=Math.sin(t/1760)*4;
  const rebound=Math.max(0,(t-releaseTime)/1000);
  const spring=releaseTime===0?0:Math.sin(23*rebound)*Math.exp(-7*rebound)*11;
  model.style.transform=`translateY(${hover+press*6-spring}px) rotateX(${tiltY*5}deg) rotateY(${tiltX*7}deg)`;
}
function reset() {
  clearTimeout(timer);
  $(".landed").getAnimations().forEach(animation=>animation.cancel());
  stage.classList.remove("delivered");

  hint.textContent="Hold to try";
  outcome.textContent="";
}
function begin(){
  if(held) return;
  loadFrames();reset();
  held=true;start=performance.now();releaseTime=0;
  stage.classList.add("recording");
  hint.textContent="Release to paste";
  outcome.textContent="Demo recording. Release to attach the voice note.";
  timer=setTimeout(finish,15000);
  resume();
}
function finish(){
  if(!held) return;
  clearTimeout(timer);
  held=false;releaseTime=performance.now();
  stage.classList.remove("recording");

  stage.classList.add("delivered");
  const landing=$(".landed");
  if(!motion.matches) {
    // Start at the luminous screen, even when the layout has reflowed.
    const screenBox=display.getBoundingClientRect();
    const finalBox=landing.getBoundingClientRect();
    const dx=screenBox.left+screenBox.width/2-finalBox.left-finalBox.width/2;
    const dy=screenBox.top+screenBox.height/2-finalBox.top-finalBox.height/2;
    landing.animate([
      {transform:`translate(calc(-50% + ${dx}px),calc(50% + ${dy}px)) scale(.06) rotate(-18deg)`,opacity:0},
      {transform:`translate(calc(-50% + ${dx*.38}px),calc(50% + ${dy*.56}px)) scale(.52) rotate(-7deg)`,opacity:1,offset:.34},
      {transform:"translate(-50%,60%) scale(1.045)",opacity:1,offset:.76},
      {transform:"translate(-50%,50%) scale(1)",opacity:1}
    ],{duration:590, easing:"cubic-bezier(.18,.78,.32,1)"});
  }
  outcome.textContent="Demo complete. Voice note attached to your draft. Nothing sent.";
  timer=setTimeout(reset,3600);
  resume();
}
function cancel(){
  if(pending) clearTimeout(pending);
  pending=null;pointer=null;
  held=false;reset();stage.classList.remove("recording");
  targetX=targetY=0;
  resume();
}
function afterTap(){
  const ms = motion.matches ? 0 : Math.max(0,1050-(performance.now()-start));
  if(ms>0) pending=setTimeout(()=>{pending=null;finish()},ms);
  else finish();
}
pad.addEventListener("pointerdown",e=>{
  if(!e.isPrimary||e.button!==0) return;
  if(pending){clearTimeout(pending);pending=null;held=false;}
  pointer=e.pointerId;pad.setPointerCapture(pointer);begin();
});
pad.addEventListener("pointerup",e=>{if(e.pointerId===pointer){pointer=null;afterTap();}});
pad.addEventListener("pointercancel",cancel);
pad.addEventListener("lostpointercapture",e=>{if(e.pointerId===pointer) cancel()});
pad.addEventListener("pointerenter",loadFrames,{once:true});
pad.addEventListener("pointermove",e=>{
  if(e.pointerType!=="mouse"||motion.matches)return;
  const bounds=pad.getBoundingClientRect();
  targetX=clamp((e.clientX-bounds.left)/bounds.width)*2-1;
  targetY=1-clamp((e.clientY-bounds.top)/bounds.height)*2;
  resume();
});
pad.addEventListener("pointerleave",()=>{targetX=targetY=0;resume();});
pad.addEventListener("keydown",e=>{
  if(e.code==="Space"||e.key==="Enter"){e.preventDefault();if(!e.repeat)begin()}
  if(e.key==="Escape")cancel();
});
pad.addEventListener("keyup",e=>{if(e.code==="Space"||e.key==="Enter"){e.preventDefault();afterTap()}});
pad.addEventListener("click",e=>{if(e.detail===0 && !held && !pending){begin();afterTap()}});
pad.addEventListener("blur",()=>{if(held)cancel()});
window.addEventListener("blur",cancel);
function drawOLED(t) {
  lcd.clearRect(0,0,660,98);
  const elapsed=held?(t-start)/1000:0;
  const count=48;
  const phase=motion.matches?0:t/1000*(held?8:2);
  lcd.shadowBlur=16;lcd.shadowColor="#ff47394a";
  for(let i=0;i<count;i++){
    const wave=i/count;
    const amp=.12+.6*Math.sin(wave*10+phase*.5)**2+.22*Math.cos(wave*22+1.8*phase)**2;
    const height=9+(held?85:61)*amp*(.48+.52*Math.sin(i*87.3+phase)**2)*Math.sin(Math.PI*wave)**.5;
    lcd.fillStyle=held?"#ff725e":"#fc5d50";
    bar(lcd,13+i*10,49-height/2,6,height);
  }
  lcd.shadowBlur=0;
  lcd.fillStyle=held?"#fff":"#edebe7";
  lcd.font='510 54px Geist, system-ui';
  lcd.textBaseline='middle';lcd.textAlign='center';
  lcd.fillText(formatTime(elapsed),577,50);
}
// A family of live phase-shifted curves behind the device. Do not animate off screen.
function drawRibbon(t){
  const w=signal.clientWidth,h=signal.clientHeight;
  ctx.clearRect(0,0,w,h);
  const p=motion.matches?0:t/2400;
  const colours=ctx.createLinearGradient(0,0,w,0);
  colours.addColorStop(0,"#d8153100");colours.addColorStop(.18,"#ad283940");
  colours.addColorStop(.42,"#ff714fdc");colours.addColorStop(.7,"#fb523aea");
  colours.addColorStop(1,"#ad1c3a55");ctx.strokeStyle=colours;
  const density=38;
  for(let n=0;n<density;n++){
    const shift=n/density;
    ctx.lineWidth=.9;
    ctx.globalAlpha=(.18+.6*(1-shift)**2)*(.78+press*.21);
    ctx.beginPath();
    for(let i=0;i<=190;i++){
      const x=i/190;
      const y=.51+(.21+press*.06)*Math.sin(x*7.1+.58+shift*.5)+(.11+press*.085)*Math.sin(x*13.6+1.4+p+shift*2.6)+.026*Math.cos(x*25.2+p*1.9+shift*3.9);
      ctx.lineTo(x*w,y*h);
    }
    ctx.stroke();
  }
  ctx.globalAlpha=1;
}
function draw(t) {
  tiltX+=(targetX-tiltX)*.15;tiltY+=(targetY-tiltY)*.15;
  press=held?clamp((t-start)/145):clamp(press-(t-lastFrame)/110);
  setVisual(t);drawOLED(t);drawRibbon(t);
  lastFrame=t;
}
function tick(t) {
  handle=0;
  if(!visible||document.hidden)return;
  const rate=motion.matches?1000:(held||press>0||t-releaseTime<900)?16:33;
  if(t-lastFrame>=rate) draw(t);
  if(!motion.matches && (held || t<animateUntil)) handle=requestAnimationFrame(tick);
}
// Settle at rest. While the visitor is away, the page does no animation work.
function resume(){
  if(!visible||document.hidden)return;
  animateUntil=Math.max(animateUntil,performance.now()+2400);
  clearTimeout(lowMotionTimer);
  if(motion.matches){
    draw(performance.now());
    if(held)lowMotionTimer=setTimeout(resume,1000);
    return;
  }
  if(!handle) handle=requestAnimationFrame(tick);
}
new ResizeObserver(fit).observe(document.body);
new IntersectionObserver(entries=>{
  visible=entries[0].isIntersecting;
  if(visible)resume();else if(held)cancel();
}).observe(stage);
document.addEventListener("visibilitychange",()=>{
  if(document.hidden){cancel();film.pause();if(firstStep)stopTour()}
  else resume();
});
motion.addEventListener("change",()=>{draw(performance.now());resume()});
const privacy=document.querySelector("#privacy");
function revealPrivacy(){if(location.hash==="#privacy")privacy.open=true}
window.addEventListener("hashchange",revealPrivacy);
revealPrivacy();fit();resume();
