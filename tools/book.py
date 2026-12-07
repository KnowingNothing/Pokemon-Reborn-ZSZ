"""Optional standalone, offline design book. Requires Python-Markdown, ./dev world-test and ./dev kanto-test."""
from pathlib import Path
import base64
import markdown
import sys

ROOT = Path(__file__).resolve().parents[1]
out = Path(sys.argv[1]) if len(sys.argv)>1 else ROOT/'build/归航·故事设定集.html'


def chapter(name):
    doc = (ROOT/'docs'/name).read_text()
    doc = doc.replace('](legends.md)', '](#legends)').replace(
        '](../expedition/', '](https://github.com/KnowingNothing/Pokemon-Reborn-ZSZ/blob/main/expedition/')
    doc = doc.replace('](travelers.md)', '](#travelers)')
    return markdown.markdown(doc, extensions=['tables'])


def image(path):
    return 'data:image/png;base64,' + base64.b64encode((ROOT/path).read_bytes()).decode('ascii')


html = '''<!doctype html><html lang="zh-Hans"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>归航 · 故事设定集</title>
<style>
:root{color:#172d34;background:#f6f2e8;--amber:#b87423;--sea:#116567;--nav:#112931;--line:#d7cdbb}
*{box-sizing:border-box}body{margin:0;font:17px/1.95 "PingFang SC",sans-serif}
aside{position:fixed;inset:0 auto 0 0;width:278px;background:var(--nav);padding:31px 18px 12px;color:#e8efec;display:flex;flex-direction:column}
.brand{padding:0 12px 16px;color:#ebc57e;font:600 20px/1.6 "Songti SC",serif;letter-spacing:3px}
.brand small{display:block;font:12px "PingFang SC",sans-serif;letter-spacing:1px;color:#adced3}
input{flex-shrink:0;border:1px solid #58727b;background:#213f49;color:white;width:100%;padding:13px;border-radius:9px;font-size:15px;outline-color:goldenrod}input::placeholder{color:#c6dbdc}
nav{margin-top:18px;overflow:auto;scrollbar-width:thin}nav a{display:block;color:#dce8e7;font-size:15px;font-weight:550;border-radius:6px;text-decoration:none!important;line-height:1.5;padding:8px 12px}
nav a.minor{font-size:14px;color:#a5c4cc;padding:6px 10px 6px 28px;font-weight:400}
nav a:hover,nav a:focus{background:#254652;color:white}nav b{display:block;margin:10px 12px;color:#f9cb7e;font-size:13px}
main{margin-left:278px}header{height:clamp(410px,38vw,610px);display:flex;align-items:center;position:relative;background:#0b2235;color:wheat;isolation:isolate}
header img{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;z-index:-2}header:before{content:'';position:absolute;inset:0;z-index:-1;background:linear-gradient(90deg,#091a2df0,#11283e99 36%,#16385218 60%)}
header section{padding-left:7%}header h1{font:600 clamp(60px,7.7vw,138px) "Songti SC",serif;letter-spacing:.15em;color:white;margin:13px 0 7px}header p{color:#fff3d5;font:23px/1.65 "Songti SC",serif;margin:0 0 31px}
.hint{font-size:14px;letter-spacing:.13em}header a{display:inline-block;margin-bottom:5px;background:#f4d594;color:#102b36;padding:10px 18px;border-radius:4px;margin-right:8px;font-size:15px;font-weight:650;text-decoration:none}
article{max-width:1040px;margin:0 auto;padding:44px clamp(25px,5vw,80px) 140px}
article a{color:var(--sea);text-underline-offset:4px}h1,h2,h3,blockquote{font-family:"Songti SC","STSong",serif;line-height:1.42}
article h1{margin:0 0 10px;font-size:39px;color:#153f43}
h2{margin:3em 0 1.1em;padding-top:27px;font-size:29px;color:#162f40;border-top:1px solid var(--line)}
h2::before{content:'✦';font:22px Georgia;color:var(--amber);margin-right:12px}
h3{margin:2.1em 0 0.8em;color:var(--sea);font-size:24px}
blockquote{margin:36px 0;background:#e4edeb;border-left:3px solid var(--sea);padding:14px 30px;color:var(--sea);font-size:23px}
blockquote p{margin:12px 0}p{margin:0.85em 0}strong{color:#195053;font-weight:650}
.wrap{overflow:auto;margin:23px 0}table{width:100%;min-width:600px;border-collapse:collapse;font-size:15px;line-height:1.7;vertical-align:top;background:#fbf9f1}
th{color:white;background:var(--nav);white-space:nowrap}td,th{text-align:left;padding:16px;border-bottom:1px solid var(--line)}
td:first-child{font-weight:600;min-width:132px;color:var(--sea)}.dex td:first-child{min-width:65px}
.dex td:nth-child(-n+3){white-space:nowrap}.dex td:nth-child(4){min-width:99px}
.dex td:nth-child(2){color:#163d4e;font-weight:650}
tr:nth-child(2n){background:#f3eee1}tr:hover{background:#e0edec}
[id]{scroll-margin:32px}h1[id]{scroll-margin:55px}
:target:not(header):not(h1):not(h2):not(h3){background:#f7e2a9;outline:2px solid #c58d25}
figure{margin:21px 0 36px}figure img{display:block;width:100%;border-radius:8px;box-shadow:0 6px 22px #0a324638}figcaption{font-size:14px;color:#406168;margin:10px 0}
details{padding:14px 19px;border:1px solid var(--line);margin:18px 0;border-radius:8px;background:#fdf8ee}
summary{cursor:pointer;font-weight:600;color:var(--sea)}#appendix,#draft{margin-top:6em}.filter button{padding:9px 16px;background:#faf7f0;border:1px solid var(--line);color:var(--sea);border-radius:22px;cursor:pointer;font:inherit;font-size:14px;margin-right:6px}
.filter button[aria-pressed=true]{background:var(--sea);color:white}
@media(max-width:820px){aside{position:relative;width:auto;padding:12px 19px}.brand{display:none}nav{max-height:17vh;margin:8px 0 0}nav a{padding:5px}main{margin:0}header{min-height:320px}article{padding:36px 22px}header a{padding:7px;font-size:13px;margin-right:4px}}
</style>
<aside><div class="brand">✧　归航<small>宝可梦 重生　/　故事设定集</small></div>
<input type="search" id="search" autocomplete="off" placeholder="搜索人物、神兽或地名" aria-label="搜索全文"><nav id="toc"></nav></aside>
<main>
<header id="start"><img alt="" src="@@COVER">
<section><span class="hint">宝可梦 重生　 /　世界篇</span><h1>归航</h1><p>全世界都说他到了。<br>只有家里还在等。</p><a href="#travelers">旅人列传</a><a href="#story">全篇大纲</a><a href="#atlas">世界地图</a><a href="#dex">神兽行旅录</a></section></header>
<article><section id="visitors">@@TRAVELERS</section>
<figure><img src="@@ENSEMBLE" alt="在外庭重逢"><figcaption>《两个真新镇》　｜　阿尔宙斯认得每一个来过的人。Mac 引擎画面。</figcaption></figure>
<figure><img src="@@CLUES" alt="从两段旧话追问尚未揭晓的关系"><figcaption>《纸背上那个人》　｜　同一处折痕。</figcaption></figure>
<section id="draft">@@STORY</section>
<h2 id="atlas">两层世界地图</h2>
<p>来自游戏引擎的两个时刻。可在游戏中用 M 打开航图，T 切换图层。可见线索和可旅行地点分别标记。</p>
<figure><img src="@@EARTH" alt="世界地图，开场已知泉州和重生市"><figcaption>事故之后　｜　人间航图。地形来自 GEBCO Compilation Group (2025), <a href="https://doi.org/10.5285/37c52e96-24ea-67ce-e063-7086abc05f29">GEBCO 2025 Grid</a>，仅供游戏。</figcaption></figure>
<figure><img src="@@SKY" alt="外庭附近已知四座神殿"><figcaption>走过日月两台后　｜　神域星图。东、西侧殿的调查会揭示不同的神殿。</figcaption></figure>
<section id="appendix">@@LEGENDS</section></article></main>
<script>
const $=q=>document.querySelector(q), list=q=>Array.from(document.querySelectorAll(q))
$('#visitors h1').id='travelers'
$('#draft h1').id='story'
$('#appendix h1').id='legends'
list('#appendix h2').at(-1).id='dex'
const tables=list('table'),dex=tables.at(-1)
dex.className='dex'
tables.forEach(t=>{
  const d=document.createElement('div'); d.className='wrap'; t.before(d); d.appendChild(t)
})
const rows=list('.dex tbody tr')
const bar=document.createElement('div')
bar.className='filter'
dex.parentElement.before(bar)
function filter(title){
  for(const b of bar.children)b.setAttribute('aria-pressed',String(b.dataset.title===title))
  rows.forEach(row=>row.hidden=title!=='全部' && row.cells[2].textContent!==title)
}
for(const title of ['全部','可同行','可相见','规划']){
  const b=document.createElement('button')
  b.dataset.title=title
  b.textContent=title+'　'+rows.filter(r=>title==='全部' || r.cells[2].textContent===title).length
  b.onclick=()=>filter(title)
  bar.append(b)
}
filter('全部')
const nodes=list('article h1, article h2, article h3, article p, tbody tr')
nodes.forEach((n,i)=>{if(!n.id)n.id='page-'+i})
function render(){
  const v=$('#search').value.trim().toLocaleLowerCase()
  const found=nodes.filter(x=>v?!x.closest('details:not([open])')&&x.textContent.toLocaleLowerCase().includes(v):x.tagName[0]==='H')
  const target=$('#toc')
  target.replaceChildren()
  if(v){
    const label=document.createElement('b')
    label.textContent=found.length?'找到 '+found.length+' 处':'没找到，换个关键词试试。'
    target.append(label)
  }
  for(const n of found){
    const a=document.createElement('a')
    let s=n.textContent.trim().replace(/\\s+/g,' ')
    if(!v)s=s.split('｜')[0].trim()
    else if(s.length>45){
      let i=Math.max(0,s.toLowerCase().indexOf(v)-12)
      s=(i>0?'…':'')+s.slice(i,i+45)+(i+45<s.length?'…':'')
    }
    a.textContent=s
    a.href='#'+n.id
    if(!v&&n.tagName==='H3')a.className='minor'
    a.onclick=()=>{if(n.hidden)filter('全部')}
    target.append(a)
  }
  target.scrollTop=0
}
list('details').forEach(el=>el.ontoggle=render)
$('#search').oninput=render
render()
</script></html>'''
html = html.replace('@@STORY',chapter('story.md')).replace('@@LEGENDS',chapter('legends.md'))
html = html.replace('@@TRAVELERS',chapter('travelers.md'))
for token,path in [('ENSEMBLE','build/kanto-recognized.png'),('CLUES','build/kanto-clues.png'),('COVER','expedition/city/globe/cosmos.png'),('EARTH','build/world-earth.png'),
                   ('SKY','build/world-temples.png')]:
    html = html.replace('@@'+token,image(path))
out.write_text(html)
