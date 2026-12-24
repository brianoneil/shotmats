// Offline motion design. All coordinates are in 1920 × 1080 composition space.
const { createCanvas, loadImage, GlobalFonts } = require('@napi-rs/canvas');
const { mkdirSync, existsSync, writeFileSync } = require('node:fs');
const { spawn, execFileSync } = require('node:child_process');
const { once } = require('node:events');
process.chdir(__dirname);
const build = '../build/video', assets = '../public/assets';
mkdirSync(build, { recursive: true });
const font = build + '/nunito.ttf';
if (!existsSync(font)) execFileSync('curl', ['-fsSL',
  'https://fonts.gstatic.com/s/nunito/v32/XRXI3I6Li01BKofiOc5wtlZ2di8HDBImRTM.ttf', '-o', font]);
GlobalFonts.registerFromPath(font, 'Shot Display');
const canvas = createCanvas(1920,1080), g = canvas.getContext('2d');
const paper = '#fffaf2', ink = '#211b18', coral = '#eb4820';
const mix = (a,b,k) => a + (b-a)*k;
const clamp = x => Math.min(1,Math.max(0,x));
const smooth = x => x*x*x*(10+x*(-15+6*x));
let t, editor, raw, family, icon;
const cue = (start,length) => smooth(clamp((t-start)/length));
const arrive = (start,length) => 1 - (1-clamp((t-start)/length))**4;
function layer(alpha,paint) {
  if (alpha<=0) return;
  g.save(); g.globalAlpha *= alpha; paint(); g.restore();
}
function path(x,y,w,h,r) {
  g.beginPath(); g.roundRect(x,y,w,h,r); g.closePath();
}
function panel(x,y,w,h,r,color,blur=0) {
  layer(1,()=>{
    g.shadowColor='#341c2644'; g.shadowBlur=blur; g.shadowOffsetY=blur*.45;
    path(x,y,w,h,r); g.fillStyle=color; g.fill();
  });
}
function type(text,x,y,size,color=ink,align='center') {
  g.textAlign=align; g.font='900 '+size+'px "Shot Display"';
  g.letterSpacing=(-size*.042)+'px'; g.fillStyle=color; g.fillText(text,x,y);
}
function gradient(x,y,w,h) {
  const fill=g.createLinearGradient(x,y,x+w,y+h);
  fill.addColorStop(0,'#6659e5'); fill.addColorStop(1,'#f48ab7'); return fill;
}
function disc(x,y,r,fill) {
  g.fillStyle=fill; g.beginPath(); g.arc(x,y,r,0,Math.PI*2); g.fill();
}
function pointer(x,y,click) {
  const beat=cue(click-.14,.14)-cue(click,.22);
  const ring=cue(click,.47);
  layer(1-ring,()=>{
    g.strokeStyle=paper; g.lineWidth=6; g.beginPath(); g.arc(x,y,ring*85,0,Math.PI*2); g.stroke();
  });
  layer(1,()=>{
    g.translate(x,y); g.scale(1-.22*beat,1-.22*beat);
    g.beginPath(); g.moveTo(0,0);
    for(const [a,b] of [[6,62],[20,47],[32,72],[45,65],[32,41],[53,39]]) g.lineTo(a,b);
    g.closePath(); g.lineJoin='round'; g.lineWidth=5; g.strokeStyle=paper; g.stroke();
    g.fillStyle=ink; g.fill();
  });
}
// The Mac capture is normalized to a 1100-point wide workspace.
function crop(sx,sy,sw,sh,x,y,w,h) {
  const u=editor.width/1100;
  g.drawImage(editor,sx*u,sy*u,sw*u,sh*u,x,y,w,h);
}
function phone(i,x,y,scale,angle=0) {
  const w=185,h=385;
  layer(1,()=>{
    g.translate(x,y); g.rotate(angle); g.scale(scale,scale);
    panel(-w/2,-h/2,w,h,36,'#e69a52',38);
    path(-w/2,-h/2,w,h,36); g.clip();
    crop([76.5,285,493.8][i],157.5,w,h,-w/2,-h/2,w,h);
  });
}
function opening() {
  const frame=cue(1.18,.43), spread=cue(2.85,.94), join=cue(4.86,.94);
  const x=mix(mix(1400,960,spread),590,join);
  const y=mix(mix(540,626,spread),610,join)+70*(1-arrive(0,.65));
  const scale=mix(mix(2.22,1.86,spread),1.48,join);
  const tilt=-.085*(1-frame);
  const fade=1-cue(2.68,.44);
  layer(fade,()=>{
    type('One',155,431,153,ink,'left');
    type('screenshot.',155,579,153,ink,'left');
    layer(arrive(1.29,.46),()=>type('Framed.',155,748+52*(1-arrive(1.29,.46)),153,coral,'left'));
  });
  const mat=cue(5.15,.72);
  layer(mat,()=>panel(68,252,1044,716,21,'#f0e5d6',32));
  layer(cue(2.96,.47)*(1-cue(4.72,.42)),()=>type('Or a whole set.',960,157,112));
  layer(cue(5.1,.46),()=>type('Pick a background.',590,168,91));
  for(const sign of [-1,1]) {
    const show=cue(sign<0?3.02:3.13,.79);
    layer(clamp(show*7),()=>phone(sign+1,x+sign*209*scale*show,y+65*(1-show),scale,sign*.12*Math.sin(show*Math.PI)));
  }
  layer(frame,()=>phone(1,x,y,scale));
  layer(1-frame,()=>{
    g.translate(x,y); g.rotate(tilt);
    const w=169*scale,h=w*raw.height/raw.width;
    panel(-w/2,-h/2,w,h,1,paper,45);
    g.drawImage(raw,-w/2,-h/2,w,h);
  });
}
function studio() {
  const enter=cue(4.96,.9), paint=cue(6.89,.76), pull=cue(8.31,1.03);
  const close=cue(9.58,.87);
  // Two independently tracked crops join back into the actual Mac window.
  const scale=mix(1.37,2.05,close);
  const wx=mix(960-550*scale,1645-1060*scale,close);
  const wy=mix(540-346*scale,155-18*scale,close);
  const px=mix(1171+(1-enter)*850,wx+763*scale,pull);
  const py=mix(134,wy+36*scale,pull);
  const ps=mix(2.08,scale,pull);
  if (t<5.81) opening();
  else {
    const s=mix(1.48,scale,pull), x=mix(590,wx+377.5*scale,pull), y=mix(610,wy+350.5*scale,pull);
    layer(1-cue(8.31,.35),()=>type('Pick a background.',590,168,91));
    layer(cue(8.94,.4),()=>{
      panel(wx,wy,1100*scale,692*scale,20,ink,65);
      path(wx,wy,1100*scale,692*scale,20); g.clip();
      g.drawImage(editor,wx,wy,1100*scale,692*scale);
    });
    layer(1-cue(9.14,.20),()=>{
      const a=x-352.5*s,b=y-241.5*s;
      panel(a,b,705*s,483*s,16,'#f0e5d6',32);
      if(paint>0) layer(1,()=>{
        path(a,b,705*s,483*s,16);g.clip();
        disc(a+705*s,y,paint*760*s,gradient(a,b,705*s,483*s));
      });
      for(let i=0;i<3;i++) phone(i,x+(i-1)*209*s,y,s);
    });
  }
  layer(1-cue(9.14,.20),()=>{
    panel(px,py,337*ps,351*ps,28,'#f8f7f5',42);
    path(px,py,337*ps,351*ps,28);g.clip();
    crop(763,36,337,351,px,py,337*ps,351*ps);
  });
  const point=cue(5.84,.94), move=cue(9.35,1.35);
  const cx=mix(px+ps*(28+105*(1-point)),wx+1062*scale,move);
  const cy=mix(py+ps*(140+215*(1-point)),wy+20*scale,move);
  layer(cue(5.81,.24),()=>pointer(cx,cy,t<8?6.89:11.01));
}
function finale() {
  const lineup=cue(12.72,.78), end=cue(14.65,.68);
  const z=1+.10*(1-arrive(11.12,.72));
  layer(1,()=>{
    g.translate(960,540);g.scale(z,z);
    panel(-960,-540,1920,1080,0,gradient(-960,-540,1920,1080));
    for(let i=0;i<3;i++) phone(i,(i-1)*465,-1300*cue(12.63+i*.075,.67),2.24);
  });
  layer(1,()=>{
    g.translate(0,1080*(1-lineup));
    g.fillStyle=ink;g.fillRect(0,0,1920,1080);
    type('Ready to share.',960,211+54*(1-lineup),124,paper);
    const w=1690+42*cue(13,2.55),h=w*family.height/family.width;
    const y=301;
    path(960-w/2,y,w,h,37);g.clip();g.drawImage(family,960-w/2,y,w,h);
  });
  if(end>0) disc(960,536,1140*end,paper);
  layer(cue(14.95,.4),()=>{
    const s=214*mix(.62,1,arrive(14.92,.65));
    layer(1,()=>{path(960-s/2,341-s/2,s,s,s*.23);g.clip();g.drawImage(icon,960-s/2,341-s/2,s,s);});
    type('ShotMats',960,666+64*(1-arrive(15.04,.52)),208);
    layer(cue(15.85,.4),()=>type('For iPhone, iPad and Mac',960,778,62,'#684f44'));
  });
}
function draw(time) {
  t=time;
  g.fillStyle=paper; g.fillRect(0,0,1920,1080);
  if(t<4.96) opening();
  else if(t<11.12) studio();
  else finale();
}
async function render() {
  [editor,raw,family,icon]=await Promise.all(['sources/editor.png','sources/monstera.png',
    assets+'/family.webp',assets+'/icon.webp'].map(file=>loadImage(file)));
  if(process.argv.includes('proof')) {
    const sheet=createCanvas(1440,6*271),ctx=sheet.getContext('2d');
    [0,1.46,2.5,3.4,4.5,5.4,5.85,6.9,7.35,8,8.78,9.5,10.9,11.8,13.08,14.5,15.7,17].forEach((time,i)=>{
      draw(time);ctx.drawImage(canvas,i%3*480,Math.floor(i/3)*271,480,270);
    });
    writeFileSync(build+'/proof.jpg',sheet.toBuffer('image/jpeg',93));return;
  }
  const master=build+'/ShotMats.mp4';
  const ff=spawn('ffmpeg',['-loglevel','error','-y','-f','rawvideo','-pix_fmt','rgba','-s','1920x1080',
    '-r','30','-i','-','-i','sources/narration.flac','-c:a','aac','-b:a','160k',
    '-metadata:s:a:0','language=eng','-c:v','libx264','-preset','fast','-crf','15','-pix_fmt','yuv420p','-movflags','+faststart',master],
    {stdio:['pipe','inherit','inherit']});
  const done=once(ff,'close');
  for(let i=0;i<540;i++){
    draw(i/30);
    if(!ff.stdin.write(Buffer.from(canvas.data()))) await once(ff.stdin,'drain');
  }
  ff.stdin.end();
  if((await done)[0]) throw Error('Encoding failed');
  execFileSync('ffmpeg',['-loglevel','error','-y','-i',master,'-c:a','copy','-vf','scale=1440:810:flags=lanczos',
    '-c:v','libx264','-crf','19','-preset','slow','-pix_fmt','yuv420p','-movflags','+faststart',assets+'/demo-v2.mp4']);
  draw(12);
  writeFileSync(assets+'/demo-v1.webp',canvas.toBuffer('image/webp',93));
}
render().catch(error=>{console.error(error);process.exitCode=1;});
