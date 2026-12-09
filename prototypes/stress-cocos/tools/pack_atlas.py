#!/usr/bin/env python3
"""把怪物设计图、主角设定图切成单只，连同子弹、经验宝石、数字一起拼成一张图集。

用法：python3 -I pack_atlas.py <怪物设计图.png> <主角设定图.png> <输出目录>
输出 atlas.png（1024×1024）和 atlas_frames.json（每块的 x、y、w、h，左上角为原点）。
切图在无头 Chrome 里做：设计图是纯色浅灰底（#D9DDE5），从四边往里把底色抠成透明。
设计图在 art/raw/（不进仓库）：monsters_map1_sheet_d.png、hero_mage_sheet_c.png。
"""
import base64, json, os, subprocess, sys, tempfile

mons, hero, out = sys.argv[1], sys.argv[2], sys.argv[3]
b64 = lambda p: base64.b64encode(open(p, 'rb').read()).decode()
html = r'''<!doctype html><meta charset="utf-8"><body><pre id="o"></pre><script>
const C = 418, S = 120;                      // 设计图一格 418 像素；每只缩到最长边 120
const MON = ['wisp','bat','beetle','shroom','sprout','golem','charger','witch','reaver'];
const OX=[0,0,0,0,0,-12,0,0,-14], OY=[0,0,0,0,-44,0,0,-42,0], CR=[0,0,0,0,26,0,0,26,0];
const HERO = { hero_idle:[0,105,0], hero_run:[418,105,10], hero_cast:[836,92,0] };
function load(src){return new Promise(r=>{const i=new Image();i.onload=()=>r(i);i.src=src})}
function cut(im,x0,y0,clearR){const c=document.createElement('canvas');c.width=c.height=C;const x=c.getContext('2d');x.drawImage(im,x0,y0,C,C,0,0,C,C);
  if(clearR){x.fillStyle='rgb(217,221,229)';x.fillRect(C-clearR,0,clearR,C)}
  const d=x.getImageData(0,0,C,C),p=d.data,seen=new Uint8Array(C*C),st=[];
  const ok=k=>Math.abs(p[k*4]-217)<14&&Math.abs(p[k*4+1]-221)<14&&Math.abs(p[k*4+2]-229)<14;
  for(let k=0;k<C;k++)st.push(k,(C-1)*C+k,k*C,k*C+C-1);
  while(st.length){const k=st.pop();if(seen[k])continue;seen[k]=1;if(!ok(k))continue;p[k*4+3]=0;
    const xx=k%C,yy=k/C|0;if(xx>0)st.push(k-1);if(xx<C-1)st.push(k+1);if(yy>0)st.push(k-C);if(yy<C-1)st.push(k+C)}
  // 设计图里的椭圆影子也是浅灰偏暗，留着；游戏里影子由程序画，这里把很淡的灰抠掉
  for(let k=0;k<C*C;k++){const r=p[k*4],g=p[k*4+1],b=p[k*4+2];if(p[k*4+3]&&Math.abs(r-g)<10&&Math.abs(g-b)<14&&r>150&&r<215)p[k*4+3]=0}
  x.putImageData(d,0,0);
  let x1=C,y1=C,x2=0,y2=0;for(let y=0;y<C;y++)for(let xx=0;xx<C;xx++)if(p[(y*C+xx)*4+3]>8){if(xx<x1)x1=xx;if(xx>x2)x2=xx;if(y<y1)y1=y;if(y>y2)y2=y}
  const w=x2-x1+1,h=y2-y1+1,k=S/Math.max(w,h),o=document.createElement('canvas');o.width=Math.round(w*k);o.height=Math.round(h*k);
  const ox=o.getContext('2d');ox.imageSmoothingQuality='high';ox.drawImage(c,x1,y1,w,h,0,0,o.width,o.height);return o}
function shape(w,h,f){const c=document.createElement('canvas');c.width=w;c.height=h;f(c.getContext('2d'));return c}
(async()=>{
  const im=await load('data:image/png;base64,@@MONS@@'), ih=await load('data:image/png;base64,@@HERO@@');
  const parts={};
  MON.forEach((n,i)=>parts[n]=cut(im,(i%3)*C+OX[i],(i/3|0)*C+OY[i],CR[i]));
  for(const n in HERO){const [x,y,cr]=HERO[n];parts[n]=cut(ih,x,y,cr)}
  parts.bullet=shape(40,40,g=>{const r=g.createRadialGradient(20,20,2,20,20,19);r.addColorStop(0,'#fff6d0');r.addColorStop(0.35,'#ffb23a');r.addColorStop(0.7,'rgba(255,90,20,0.8)');r.addColorStop(1,'rgba(255,60,0,0)');g.fillStyle=r;g.fillRect(0,0,40,40)});
  parts.ebullet=shape(32,32,g=>{const r=g.createRadialGradient(16,16,2,16,16,15);r.addColorStop(0,'#fff');r.addColorStop(0.4,'#ff6ad5');r.addColorStop(1,'rgba(200,40,160,0)');g.fillStyle=r;g.fillRect(0,0,32,32)});
  parts.gem=shape(24,30,g=>{g.beginPath();g.moveTo(12,1);g.lineTo(23,15);g.lineTo(12,29);g.lineTo(1,15);g.closePath();g.fillStyle='#3fe06a';g.fill();g.lineWidth=2;g.strokeStyle='#14632c';g.stroke();g.fillStyle='rgba(255,255,255,0.7)';g.fillRect(9,7,4,6)});
  parts.shadow=shape(64,24,g=>{const r=g.createRadialGradient(32,12,2,32,12,30);r.addColorStop(0,'rgba(0,0,0,0.38)');r.addColorStop(1,'rgba(0,0,0,0)');g.save();g.scale(1,0.38);g.fillStyle=r;g.beginPath();g.arc(32,32,31,0,6.3);g.fill();g.restore()});
  parts.white=shape(8,8,g=>{g.fillStyle='#fff';g.fillRect(0,0,8,8)});
  for(let d=0;d<10;d++)parts['d'+d]=shape(26,36,g=>{g.font='900 32px sans-serif';g.textAlign='center';g.textBaseline='middle';g.lineJoin='round';g.lineWidth=6;g.strokeStyle='#2a1208';g.strokeText(String(d),13,19);g.fillStyle='#fff';g.fillText(String(d),13,19)});
  // 货架式排布
  const A=1024,atlas=document.createElement('canvas');atlas.width=atlas.height=A;const ax=atlas.getContext('2d');
  const names=Object.keys(parts).sort((a,b)=>parts[b].height-parts[a].height);const rects={};let x=1,y=1,rowH=0;
  for(const n of names){const c=parts[n];if(x+c.width+1>A){x=1;y+=rowH+2;rowH=0}if(y+c.height>A)throw new Error('图集放不下');ax.drawImage(c,x,y);rects[n]={x,y,w:c.width,h:c.height};x+=c.width+2;rowH=Math.max(rowH,c.height)}
  document.getElementById('o').textContent=JSON.stringify({rects,png:atlas.toDataURL('image/png')});document.title='OK';
})().catch(e=>{document.title='ERR '+e});
</script>'''.replace('@@MONS@@', b64(mons), 1).replace('@@HERO@@', b64(hero), 1)
with tempfile.TemporaryDirectory() as td:
    p = os.path.join(td, 'pack.html'); open(p, 'w').write(html)
    r = subprocess.run(['node', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'run_page.mjs'), p], capture_output=True, text=True)
if r.returncode: sys.exit('切图失败：' + r.stderr.strip())
d = json.loads(r.stdout)
os.makedirs(out, exist_ok=True)
open(os.path.join(out, 'atlas.png'), 'wb').write(base64.b64decode(d['png'].split(',', 1)[1]))
json.dump({'size': 1024, 'frames': d['rects']}, open(os.path.join(out, 'atlas_frames.json'), 'w'), ensure_ascii=False, indent=1)
print('frames', len(d['rects']))
