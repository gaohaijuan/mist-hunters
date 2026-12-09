#!/usr/bin/env python3
"""兽潮局内画面的图集：怪物设计图、主角设定图切成单只，加上程序画的小图（子弹、宝石、数字、图标、界面底板……），拼成一张图集。

用法：python3 -I client/tools/art/pack_atlas.py <怪物设计图.png> <主角设定图.png> [输出目录]
  输出目录默认 client/assets/resources/atlas/，写 horde.png（2048 宽，高取 2 的幂）和 horde_frames.json（每块 x、y、w、h，左上角为原点；
  九宫格的块另有 inset）。要 google-chrome 和 node（切图和画图在无头 Chrome 里做）。
设计图在 art/raw/（不进仓库）：monsters_map1_sheet_d.png、hero_mage_sheet_c.png。切法照 prototypes/stress-cocos/tools/pack_atlas.py。

每只怪、主角每张图都有三块：本体、白剪影（_w，受击变白用）、白色外扩一圈（_o，兵和主角的描边，游戏里按星级着色画在本体后面）。
三块尺寸一样、四边留同样的空，叠在一起正好对齐。
精英（雾巨人、腐根树妖、熔岩巨蛙）和首领还没有正式图：用 9 只里最像的那只放大、换色、加金色描边做占位（首领加皇冠）。
"""
import base64, json, os, subprocess, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
mons, hero = sys.argv[1], sys.argv[2]
out = sys.argv[3] if len(sys.argv) > 3 else os.path.join(here, '..', '..', 'assets', 'resources', 'atlas')
b64 = lambda p: base64.b64encode(open(p, 'rb').read()).decode()
html = r'''<!doctype html><meta charset="utf-8"><body><pre id="o"></pre><script>
const C = 418, PAD = 6, TAU = Math.PI * 2;
// 设计图 3×3：顺序和 mobs.json 的 defs 一致（雾灵 雾蝠 苔虫 孢雾菇 雾民 石躯傀儡 冲角兽 雾巫 雾影刺客）
const MON = ['wisp','bat','moss','spore','folk','golem','horn','witch','shade'];
const OX=[0,0,0,0,0,-12,0,0,-14], OY=[0,0,0,0,-44,0,0,-42,0], CR=[0,0,0,0,26,0,0,26,0];
const HERO = { hero_idle:[0,105,0], hero_run:[418,105,10], hero_cast:[836,92,0] };
// 占位：[名字, 用哪只, 最长边, 色相旋转, 饱和度, 亮度, 皇冠]
const ELITE = [['giant','golem',200,175,1.2,0.95,0], ['treant','folk',200,75,1.4,0.85,0], ['lavafrog','moss',220,170,1.6,1.0,0], ['boss','shade',256,-15,1.3,0.75,1]];
function load(src){return new Promise(r=>{const i=new Image();i.onload=()=>r(i);i.src=src})}
function canvas(w,h){const c=document.createElement('canvas');c.width=w;c.height=h;return c}
function cut(im,x0,y0,clearR,S){const c=canvas(C,C),x=c.getContext('2d');x.drawImage(im,x0,y0,C,C,0,0,C,C);
  if(clearR){x.fillStyle='rgb(217,221,229)';x.fillRect(C-clearR,0,clearR,C)}
  const d=x.getImageData(0,0,C,C),p=d.data,seen=new Uint8Array(C*C),st=[];
  const ok=k=>Math.abs(p[k*4]-217)<14&&Math.abs(p[k*4+1]-221)<14&&Math.abs(p[k*4+2]-229)<14;
  for(let k=0;k<C;k++)st.push(k,(C-1)*C+k,k*C,k*C+C-1);
  while(st.length){const k=st.pop();if(seen[k])continue;seen[k]=1;if(!ok(k))continue;p[k*4+3]=0;
    const xx=k%C,yy=k/C|0;if(xx>0)st.push(k-1);if(xx<C-1)st.push(k+1);if(yy>0)st.push(k-C);if(yy<C-1)st.push(k+C)}
  for(let k=0;k<C*C;k++){const r=p[k*4],g=p[k*4+1],b=p[k*4+2];if(p[k*4+3]&&Math.abs(r-g)<10&&Math.abs(g-b)<14&&r>150&&r<215)p[k*4+3]=0}
  x.putImageData(d,0,0);
  let x1=C,y1=C,x2=0,y2=0;for(let y=0;y<C;y++)for(let xx=0;xx<C;xx++)if(p[(y*C+xx)*4+3]>8){if(xx<x1)x1=xx;if(xx>x2)x2=xx;if(y<y1)y1=y;if(y>y2)y2=y}
  const w=x2-x1+1,h=y2-y1+1;return {c,x1,y1,w,h}}
function fit(src,S){const k=S/Math.max(src.w,src.h),o=canvas(Math.round(src.w*k)+PAD*2,Math.round(src.h*k)+PAD*2),x=o.getContext('2d');x.imageSmoothingQuality='high';x.drawImage(src.c,src.x1,src.y1,src.w,src.h,PAD,PAD,o.width-PAD*2,o.height-PAD*2);return o}
function white(src){const o=canvas(src.width,src.height),x=o.getContext('2d');x.drawImage(src,0,0);x.globalCompositeOperation='source-in';x.fillStyle='#fff';x.fillRect(0,0,o.width,o.height);return o}
function dilate(src,r,col){const w=white(src),o=canvas(src.width,src.height),x=o.getContext('2d');for(let i=0;i<16;i++){const a=i/16*TAU;x.drawImage(w,Math.cos(a)*r,Math.sin(a)*r)}for(let i=0;i<8;i++){const a=i/8*TAU;x.drawImage(w,Math.cos(a)*r*0.5,Math.sin(a)*r*0.5)}
  if(col){x.globalCompositeOperation='source-in';x.fillStyle=col;x.fillRect(0,0,o.width,o.height)}return o}
function shape(w,h,f){const c=canvas(w,h);f(c.getContext('2d'),w,h);return c}
function rrect(x,l,t,w,h,r){x.beginPath();x.moveTo(l+r,t);x.arcTo(l+w,t,l+w,t+h,r);x.arcTo(l+w,t+h,l,t+h,r);x.arcTo(l,t+h,l,t,r);x.arcTo(l,t,l+w,t,r);x.closePath()}
function radial(s,stops){return shape(s,s,(x)=>{const g=x.createRadialGradient(s/2,s/2,0,s/2,s/2,s/2);for(const [k,c] of stops)g.addColorStop(k,c);x.fillStyle=g;x.fillRect(0,0,s,s)})}
// 图标（照样机 schoolIcon / roleIcon / gearIcon 的画法，代码画的占位图）
function icon(f,s=96){return shape(s,s,(x)=>{x.translate(s/2,s/2);x.lineJoin='round';x.lineCap='round';f(x,s*0.4)})}
const SCHOOL={
  fire:(x,r)=>{const f=(k,col)=>{x.beginPath();x.moveTo(0,r*k);x.bezierCurveTo(-r*0.75*k,r*0.45*k,-r*0.6*k,-r*0.25*k,-r*0.05*k,-r*k);x.bezierCurveTo(r*0.05*k,-r*0.45*k,r*0.35*k,-r*0.4*k,r*0.42*k,-r*0.62*k);x.bezierCurveTo(r*0.85*k,-r*0.1*k,r*0.75*k,r*0.55*k,0,r*k);x.closePath();x.fillStyle=col;x.fill()};f(1,'#ff5a1f');f(0.62,'#ffb02e');f(0.3,'#fff3b0')},
  frost:(x,r)=>{x.strokeStyle='#bff3ff';x.lineWidth=r*0.16;for(let i=0;i<6;i++){const a=i/6*TAU-Math.PI/2,c=Math.cos(a),sn=Math.sin(a);x.beginPath();x.moveTo(0,0);x.lineTo(c*r,sn*r);for(const q of [0.55,0.8]){const bx=c*r*q,by=sn*r*q,l=r*(q===0.55?0.3:0.2);for(const d of [-0.7,0.7]){x.moveTo(bx,by);x.lineTo(bx+Math.cos(a+d)*l,by+Math.sin(a+d)*l)}}x.stroke()}x.fillStyle='#fff';x.beginPath();x.arc(0,0,r*0.14,0,TAU);x.fill()},
  light:(x,r)=>{x.strokeStyle='#ffe9a0';x.lineWidth=r*0.22;x.beginPath();x.arc(0,0,r*0.7,0.5,TAU-0.2);x.stroke();x.fillStyle='#fffbe6';x.beginPath();x.arc(Math.cos(0.5)*r*0.7,Math.sin(0.5)*r*0.7,r*0.2,0,TAU);x.fill()},
  shield:(x,r)=>{x.beginPath();x.moveTo(0,-r);x.lineTo(r*0.8,-r*0.62);x.lineTo(r*0.66,r*0.35);x.lineTo(0,r);x.lineTo(-r*0.66,r*0.35);x.lineTo(-r*0.8,-r*0.62);x.closePath();x.fillStyle='#7dffb0';x.fill();x.lineWidth=r*0.14;x.strokeStyle='#e8fff2';x.stroke()},
  heal:(x,r)=>{const w=r*0.34;x.beginPath();x.rect(-w,-r*0.9,w*2,r*1.8);x.rect(-r*0.9,-w,r*1.8,w*2);x.fillStyle='#7dffb0';x.fill()},
  haste:(x,r)=>{x.strokeStyle='#7dffb0';x.lineWidth=r*0.26;for(const o of [-0.42,0.38]){x.beginPath();x.moveTo(o*r-r*0.32,-r*0.7);x.lineTo(o*r+r*0.3,0);x.lineTo(o*r-r*0.32,r*0.7);x.stroke()}},
  storm:(x,r)=>{x.beginPath();x.moveTo(r*0.25,-r);x.lineTo(-r*0.45,r*0.1);x.lineTo(-r*0.02,r*0.1);x.lineTo(-r*0.3,r);x.lineTo(r*0.5,-r*0.18);x.lineTo(r*0.06,-r*0.18);x.lineTo(r*0.38,-r);x.closePath();x.fillStyle='#ffe14d';x.fill();x.lineWidth=r*0.08;x.strokeStyle='#fff9d6';x.stroke()},
};
const ROLEC={tank:'#4aa3ff',heal:'#5fe07a',melee:'#ff5a4d',range:'#ffb84d'};
const ROLE={
  tank:(x,r)=>{x.fillStyle=ROLEC.tank;x.strokeStyle='#141428';x.lineWidth=r*0.18;x.beginPath();x.moveTo(0,-r);x.lineTo(r*0.85,-r*0.6);x.lineTo(r*0.7,r*0.35);x.lineTo(0,r);x.lineTo(-r*0.7,r*0.35);x.lineTo(-r*0.85,-r*0.6);x.closePath();x.stroke();x.fill()},
  heal:(x,r)=>{x.fillStyle=ROLEC.heal;x.strokeStyle='#141428';x.lineWidth=r*0.18;const w=r*0.36;x.beginPath();x.rect(-w,-r,w*2,r*2);x.rect(-r,-w,r*2,w*2);x.stroke();x.fill()},
  melee:(x,r)=>{const c=ROLEC.melee;x.beginPath();x.moveTo(-r*0.75,r*0.75);x.lineTo(r*0.75,-r*0.75);x.lineWidth=r*0.55;x.strokeStyle='#141428';x.stroke();x.lineWidth=r*0.32;x.strokeStyle=c;x.stroke();x.beginPath();x.moveTo(-r*0.75,-r*0.1);x.lineTo(-r*0.1,r*0.75);x.lineWidth=r*0.5;x.strokeStyle='#141428';x.stroke();x.lineWidth=r*0.3;x.strokeStyle=c;x.stroke()},
  range:(x,r)=>{const c=ROLEC.range;x.lineWidth=r*0.48;x.strokeStyle='#141428';x.beginPath();x.arc(-r*0.25,0,r*0.85,-1.2,1.2);x.stroke();x.beginPath();x.moveTo(-r*0.6,0);x.lineTo(r*0.9,0);x.stroke();x.beginPath();x.arc(-r*0.25,0,r*0.85,-1.2,1.2);x.lineWidth=r*0.3;x.strokeStyle=c;x.stroke();x.beginPath();x.moveTo(-r*0.6,0);x.lineTo(r*0.9,0);x.lineWidth=r*0.2;x.stroke()},
};
(async()=>{
  const im=await load('data:image/png;base64,@@MONS@@'), ih=await load('data:image/png;base64,@@HERO@@');
  const parts={}, insets={}, raws={}, feet={};   // feet：[底下留空, 本体高]（像素），游戏里按这个把脚放在地上、按本体高缩放
  const trio=(n,c)=>{parts[n]=c;parts[n+'_w']=white(c);parts[n+'_o']=dilate(c,4);for(const k of ['','_w','_o'])feet[n+k]=[PAD,c.height-PAD*2]};
  MON.forEach((n,i)=>{raws[n]=cut(im,(i%3)*C+OX[i],(i/3|0)*C+OY[i],CR[i]);trio('m_'+n,fit(raws[n],124))});
  for(const n in HERO){const [x,y,cr]=HERO[n];trio(n,fit(cut(ih,x,y,cr),128))}
  for(const [n,src,S,hue,sat,bri,crown] of ELITE){       // 占位：放大 + 换色 + 金描边（首领加皇冠）
    const base=fit(raws[src],S),re=canvas(base.width,base.height),rx=re.getContext('2d');rx.filter='hue-rotate('+hue+'deg) saturate('+sat+') brightness('+bri+')';rx.drawImage(base,0,0);
    const o=canvas(base.width+16,base.height+(crown?56:16)),ox=o.getContext('2d'),dy=crown?48:8;
    ox.drawImage(dilate(re,5,'#ffd34d'),8,dy);ox.drawImage(re,8,dy);
    if(crown){const cx=o.width/2,w=o.width*0.36,top=6,bot=dy+18;ox.beginPath();ox.moveTo(cx-w/2,bot);for(let i=0;i<5;i++){ox.lineTo(cx-w/2+w*i/4,top+(i%2?18:0));if(i<4)ox.lineTo(cx-w/2+w*(i+0.5)/4,top+30)}ox.lineTo(cx+w/2,bot);ox.closePath();ox.fillStyle='#ffd34d';ox.fill();ox.lineWidth=4;ox.strokeStyle='#7a4a00';ox.stroke();ox.fillStyle='#ff4646';ox.beginPath();ox.arc(cx,bot-10,6,0,TAU);ox.fill()}
    parts['m_'+n]=o;parts['m_'+n+'_w']=white(o);feet['m_'+n]=feet['m_'+n+'_w']=[PAD+8,base.height-PAD*2];
  }
  // ---- 世界里的小图
  parts.shadow=shape(96,36,(x)=>{const r=x.createRadialGradient(48,18,2,48,18,46);r.addColorStop(0,'rgba(10,30,30,0.5)');r.addColorStop(1,'rgba(10,30,30,0)');x.save();x.scale(1,36/96);x.fillStyle=r;x.beginPath();x.arc(48,48,47,0,TAU);x.fill();x.restore()});
  parts.white=shape(8,8,(x)=>{x.fillStyle='#fff';x.fillRect(0,0,8,8)});
  parts.disc=shape(96,96,(x)=>{x.fillStyle='#fff';x.beginPath();x.arc(48,48,46,0,TAU);x.fill()});
  parts.ring=shape(128,128,(x)=>{x.strokeStyle='#fff';x.lineWidth=7;x.beginPath();x.arc(64,64,59,0,TAU);x.stroke()});
  parts.ringfill=shape(128,128,(x)=>{x.strokeStyle='#fff';x.lineWidth=12;x.beginPath();x.arc(64,64,56,0,TAU);x.stroke()});
  parts.dashring=shape(256,256,(x)=>{x.strokeStyle='#fff';x.lineWidth=8;x.setLineDash([22,15]);x.beginPath();x.arc(128,128,122,0,TAU);x.stroke()});
  parts.glow=radial(96,[[0,'rgba(255,255,255,1)'],[0.25,'rgba(255,255,255,0.85)'],[0.55,'rgba(255,255,255,0.4)'],[1,'rgba(255,255,255,0)']]);
  parts.core=radial(48,[[0,'rgba(255,255,255,1)'],[0.45,'rgba(255,255,255,0.9)'],[1,'rgba(255,255,255,0)']]);
  parts.mist=shape(256,256,(x)=>{const g=x.createRadialGradient(128,128,(9-1)/32*128,128,128,(9+7)/32*128);g.addColorStop(0,'rgba(40,70,150,0)');g.addColorStop(0.5,'rgba(40,70,150,0.16)');g.addColorStop(1,'rgba(36,58,140,0.3)');x.fillStyle=g;x.fillRect(0,0,256,256)});
  parts.vignette=shape(256,256,(x)=>{const g=x.createRadialGradient(128,128,128*0.68,128,128,128*1.32);g.addColorStop(0,'rgba(255,255,255,0)');g.addColorStop(1,'rgba(255,255,255,1)');x.fillStyle=g;x.fillRect(0,0,256,256)});
  parts.rays=shape(256,256,(x)=>{x.fillStyle='#fff';for(let i=0;i<18;i++){const a=i/18*TAU;x.beginPath();x.moveTo(128,128);x.arc(128,128,128,a,a+0.1);x.closePath();x.fill()}});
  parts.gem=shape(30,38,(x)=>{x.translate(15,19);x.scale(34,34);x.beginPath();x.moveTo(0,-0.42);x.lineTo(0.34,0);x.lineTo(0,0.42);x.lineTo(-0.34,0);x.closePath();x.fillStyle='#5ff0a0';x.fill();x.lineWidth=0.09;x.strokeStyle='#0f6a3c';x.stroke();x.beginPath();x.moveTo(0,-0.3);x.lineTo(0.12,-0.05);x.lineTo(-0.16,-0.05);x.closePath();x.fillStyle='#e6fff0';x.fill()});
  parts.coin=shape(40,40,(x)=>{x.fillStyle='#b8860b';x.beginPath();x.arc(20,21,17,0,TAU);x.fill();x.fillStyle='#ffd34d';x.beginPath();x.arc(20,19,16,0,TAU);x.fill();x.strokeStyle='#fff3b0';x.lineWidth=3;x.beginPath();x.arc(20,19,10,0,TAU);x.stroke()});
  parts.chest=shape(64,56,(x)=>{x.fillStyle='#7a4a1a';x.fillRect(6,20,52,32);x.fillStyle='#ffd34d';x.fillRect(4,10,56,12);x.fillRect(28,20,8,16);x.strokeStyle='#3a2208';x.lineWidth=3;x.strokeRect(6,20,52,32);x.strokeRect(4,10,56,12)});
  parts.star=shape(48,48,(x)=>{x.translate(24,25);x.beginPath();for(let i=0;i<10;i++){const a=-Math.PI/2+i*Math.PI/5,r=i%2?9:21;x.lineTo(Math.cos(a)*r,Math.sin(a)*r)}x.closePath();x.lineJoin='round';x.lineWidth=5;x.strokeStyle='rgba(20,16,40,0.85)';x.stroke();x.fillStyle='#fff';x.fill()});
  parts.square=shape(16,16,(x)=>{x.fillStyle='#fff';x.fillRect(0,0,16,16)});
  parts.stain=shape(96,60,(x)=>{let s=913;const rr=(a,b)=>{s=(s*16807)%2147483647;return a+(b-a)*s/2147483647};for(let i=0;i<7;i++){const cx=i?rr(22,74):48,cy=i?rr(16,44):30,r=i?rr(7,15):24,g=x.createRadialGradient(cx,cy,0,cx,cy,r);g.addColorStop(0,'rgba(255,255,255,0.6)');g.addColorStop(0.7,'rgba(255,255,255,0.4)');g.addColorStop(1,'rgba(255,255,255,0)');x.fillStyle=g;x.beginPath();x.ellipse(cx,cy,r,r*0.62,0,0,TAU);x.fill()}});
  parts.arrow=shape(48,48,(x)=>{x.beginPath();x.moveTo(44,24);x.lineTo(6,6);x.lineTo(6,42);x.closePath();x.lineJoin='round';x.lineWidth=4;x.strokeStyle='rgba(20,16,40,0.85)';x.stroke();x.fillStyle='#fff';x.fill()});
  parts.magnet=icon((x,r)=>{x.lineWidth=r*0.5;x.strokeStyle='#ff4646';x.beginPath();x.arc(0,-r*0.1,r*0.62,Math.PI,0);x.stroke();x.beginPath();x.moveTo(-r*0.62,-r*0.1);x.lineTo(-r*0.62,r*0.5);x.moveTo(r*0.62,-r*0.1);x.lineTo(r*0.62,r*0.5);x.stroke();x.strokeStyle='#e8ecf2';x.beginPath();x.moveTo(-r*0.62,r*0.5);x.lineTo(-r*0.62,r*0.95);x.moveTo(r*0.62,r*0.5);x.lineTo(r*0.62,r*0.95);x.stroke()});
  // 弹：火球、闪电箭、冰箭（朝飞行方向转）、怪的弹（品红，只给敌人）、远程兵的弹
  parts.fireball=radial(64,[[0,'#ffffff'],[0.22,'#fff3c0'],[0.45,'#ffb84d'],[0.75,'rgba(255,122,26,0.7)'],[1,'rgba(255,90,20,0)']]);
  parts.sparkbolt=radial(48,[[0,'#ffffff'],[0.3,'#f2e8ff'],[0.6,'rgba(185,140,255,0.8)'],[1,'rgba(185,140,255,0)']]);
  parts.iceshard=shape(64,28,(x)=>{const g=x.createLinearGradient(0,0,64,0);g.addColorStop(0,'rgba(60,200,255,0)');g.addColorStop(0.5,'#9fe3ff');g.addColorStop(1,'#ffffff');x.fillStyle=g;x.beginPath();x.moveTo(62,14);x.lineTo(40,3);x.lineTo(2,14);x.lineTo(40,25);x.closePath();x.fill()});
  parts.ebullet=radial(48,[[0,'#ffffff'],[0.3,'#ffb3ec'],[0.6,'rgba(255,79,195,0.85)'],[1,'rgba(255,79,195,0)']]);
  parts.abullet=radial(40,[[0,'#ffffff'],[0.35,'#fff6d0'],[0.7,'rgba(255,233,160,0.7)'],[1,'rgba(255,233,160,0)']]);
  // 数字：白字深描边（暴击、受伤、回血按颜色着色）
  const dig=(ch)=>shape(30,40,(x)=>{x.font='900 34px sans-serif';x.textAlign='center';x.textBaseline='middle';x.lineJoin='round';x.lineWidth=7;x.strokeStyle='#1b1430';x.strokeText(ch,15,21);x.fillStyle='#fff';x.fillText(ch,15,21)});
  for(let d=0;d<10;d++)parts['d'+d]=dig(String(d)); parts.dminus=dig('-'); parts.dplus=dig('+');
  // 地面：亮的草地，随机斑块（14 u 一块 = 280 像素，游戏里放大 1.5 倍，四边无缝；照样机 buildSprites）
  const tile0=shape(280,280,(x)=>{let s=77;const rr=(a,b)=>{s=s+0x6D2B79F5|0;let t=Math.imul(s^s>>>15,1|s);t=t+Math.imul(t^t>>>7,61|t)^t;return a+(b-a)*(((t^t>>>14)>>>0)/4294967296)};x.scale(20,20);x.fillStyle="#7fd67f";x.fillRect(0,0,14,14);
    for(let i=0;i<46;i++){x.fillStyle=i%2?'rgba(168,236,140,0.55)':'rgba(84,180,110,0.45)';const a=rr(0,14),b=rr(0,14),w=rr(0.6,1.9);for(const dx of [-14,0,14])for(const dy of [-14,0,14]){x.beginPath();x.ellipse(a+dx,b+dy,w,w*0.5,0,0,TAU);x.fill()}}
    for(let i=0;i<16;i++){const a=rr(0.3,13.7),b=rr(0.3,13.7);x.fillStyle=i%3?'#fffbe0':'#ffd86b';x.beginPath();x.arc(a,b,0.11,0,TAU);x.fill()}
    for(let i=0;i<5;i++){const a=rr(1,13),b=rr(1,13);x.fillStyle='#b7c9b4';x.beginPath();x.ellipse(a,b,0.42,0.28,0,0,TAU);x.fill();x.fillStyle='rgba(255,255,255,0.4)';x.beginPath();x.ellipse(a-0.1,b-0.08,0.2,0.1,0,0,TAU);x.fill()}});
  // 四边各外扩 4 像素（照无缝图接着画），帧只取中间 280，放大后接缝处不再采到透明边
  parts.tile=shape(288,288,(x)=>{for(const dx of [-1,0,1])for(const dy of [-1,0,1])x.drawImage(tile0,4+dx*280,4+dy*280)});
  // ---- 图标
  for(const k in SCHOOL)parts['ic_'+k]=icon(SCHOOL[k]);
  for(const k in ROLE)parts['role_'+k]=icon(ROLE[k],64);
  parts.gear_ring_band=icon((x,r)=>{x.lineWidth=r*0.26;x.strokeStyle='#ffd04a';x.beginPath();x.arc(0,r*0.2,r*0.7,0,TAU);x.stroke()});
  parts.gear_ring_gem=icon((x,r)=>{x.fillStyle='#fff';x.beginPath();x.moveTo(0,-r);x.lineTo(r*0.42,-r*0.55);x.lineTo(0,-r*0.1);x.lineTo(-r*0.42,-r*0.55);x.closePath();x.fill()});
  parts.gear_amulet_band=icon((x,r)=>{x.lineWidth=r*0.26;x.strokeStyle='#ffd04a';x.beginPath();x.moveTo(-r*0.75,-r);x.quadraticCurveTo(0,-r*0.2,r*0.75,-r);x.stroke()});
  parts.gear_amulet_gem=icon((x,r)=>{x.fillStyle='#fff';x.beginPath();x.moveTo(0,-r*0.35);x.quadraticCurveTo(r*0.7,r*0.35,0,r);x.quadraticCurveTo(-r*0.7,r*0.35,0,-r*0.35);x.fill()});
  // ---- 界面底板（九宫格）：圆角填充、圆角描边；横向渐变
  const nine=(n,s,r,line)=>{parts[n]=shape(s,s,(x)=>{if(line){rrect(x,line/2,line/2,s-line,s-line,r-line/2);x.lineWidth=line;x.strokeStyle='#fff';x.stroke()}else{rrect(x,0,0,s,s,r);x.fillStyle='#fff';x.fill()}});insets[n]=r+1};
  nine('rr6',16,6);nine('rr12',28,12);nine('rr18',40,18);nine('rr32',68,32);nine('rl12',28,12,4);nine('rl16',36,16,6);
  parts.gradh=shape(64,8,(x)=>{const g=x.createLinearGradient(0,0,64,0);g.addColorStop(0,'rgba(255,255,255,1)');g.addColorStop(1,'rgba(255,255,255,0)');x.fillStyle=g;x.fillRect(0,0,64,8)});
  // 货架式排布，2048 宽，高按需要取 2 的幂
  const A=2048,names=Object.keys(parts).sort((a,b)=>parts[b].height-parts[a].height||a.localeCompare(b));const rects={};let x=1,y=1,rowH=0;
  for(const n of names){const c=parts[n];if(x+c.width+1>A){x=1;y+=rowH+2;rowH=0}rects[n]={x,y,w:c.width,h:c.height};if(insets[n])rects[n].inset=insets[n];if(feet[n]){rects[n].pb=feet[n][0];rects[n].ch=feet[n][1]}x+=c.width+2;rowH=Math.max(rowH,c.height)}
  let H=256;while(H<y+rowH+1)H*=2;if(H>2048)throw new Error('图集放不下');
  const atlas=canvas(A,H),ax=atlas.getContext('2d');for(const n of names)ax.drawImage(parts[n],rects[n].x,rects[n].y);
  // 整块拉伸的图只取内部像素（白块、方块、渐变条、地面），避免线性采样把边缘糊成半透明
  const SH={white:[2,2],square:[3,3],gradh:[1,2],tile:[4,4]};for(const n in SH){const r=rects[n],[sx,sy]=SH[n];r.x+=sx;r.y+=sy;r.w-=sx*2;r.h-=sy*2}
  document.getElementById('o').textContent=JSON.stringify({rects,H,png:atlas.toDataURL('image/png')});document.title='OK';
})().catch(e=>{document.title='ERR '+e});
</script>'''.replace('@@MONS@@', b64(mons), 1).replace('@@HERO@@', b64(hero), 1)
with tempfile.TemporaryDirectory() as td:
    p = os.path.join(td, 'pack.html'); open(p, 'w').write(html)
    r = subprocess.run(['node', os.path.join(here, 'run_page.mjs'), p], capture_output=True, text=True)
if r.returncode: sys.exit('切图失败：' + r.stderr.strip())
d = json.loads(r.stdout)
os.makedirs(out, exist_ok=True)
open(os.path.join(out, 'horde.png'), 'wb').write(base64.b64decode(d['png'].split(',', 1)[1]))
json.dump({'w': 2048, 'h': d['H'], 'frames': d['rects']}, open(os.path.join(out, 'horde_frames.json'), 'w'), ensure_ascii=False, separators=(',', ':'))
print('frames', len(d['rects']), 'size 2048x' + str(d['H']))
