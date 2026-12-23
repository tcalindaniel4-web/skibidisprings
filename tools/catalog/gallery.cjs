// Writes one offline page with every item of the V3 catalogue: picture, name, state, price, level and what it is for.
//   node tools/catalog/gallery.cjs     -> tools/catalog/out/gallery.html (open it from the folder, it uses icons/atlas)
const fs = require("fs"), path = require("path");
const out = path.join(__dirname, "out");
const items = JSON.parse(fs.readFileSync(path.join(out, "catalog-v3.json"), "utf8"));
const icons = JSON.parse(fs.readFileSync(path.join(out, "icons/icons.json"), "utf8"));
const rows = items.map((x) => {
	const at = icons.cells[x.id] || icons.cells[x.code];
	return [x.code, x.name, x.old || "", x.category, x.role, x.rarity, x.width, x.height, x.stack, x.value, x.text, x.state, x.buy, x.links, at ? [at.page, at.x, at.y] : null];
});
const missing = rows.filter((x) => !x[14]).length;
const html = `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Skibidi Springs item catalogue V3</title>
<style>
:root{--bg:#0f0b1a;--panel:#1a1428;--line:#33294a;--text:#f3effc;--dim:#a79cc4;--Common:#c3cddd;--Uncommon:#56f3c5;--Epic:#a86cff;--Legendary:#ffc93c;--Exotic:#ff4b5f}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--text);font:15px/1.45 "Segoe UI",system-ui,sans-serif}
header{position:sticky;top:0;background:var(--bg);border-bottom:1px solid var(--line);padding:16px 24px;z-index:2}
h1{font-size:20px;margin:0 0 10px}.bar{display:flex;flex-wrap:wrap;gap:8px}
input,select{background:var(--panel);color:var(--text);border:1px solid var(--line);border-radius:8px;padding:8px 10px;font:inherit}input{flex:1 1 240px}
#n{color:var(--dim);align-self:center}main{display:grid;grid-template-columns:repeat(auto-fill,minmax(290px,1fr));gap:10px;padding:16px 24px}
article{display:grid;grid-template-columns:72px 1fr;gap:12px;background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:10px}
.pic{width:72px;height:72px;background-size:576px 576px;border-radius:8px}h2{font-size:14.5px;margin:0;line-height:1.25}.sub{color:var(--dim);font-size:12.5px}
p{margin:4px 0 0;font-size:13px}.state{float:right;font-size:11.5px;color:var(--dim)}
</style>
<header><h1>Item catalogue V3</h1><div class="bar"><input id="q" placeholder="Search a name, code or old name" aria-label="Search"><select id="c" aria-label="Category"></select><select id="r" aria-label="Rarity"></select><select id="s" aria-label="State"></select><span id="n"></span></div></header><main id="m"></main>
<script>
const R=${JSON.stringify(rows).replace(/</g, "\\u003c")};
const $=(x)=>document.getElementById(x),esc=(t)=>String(t).replace(/[&<>"]/g,(c)=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c]));
const fill=(el,all,list)=>el.innerHTML="<option value=''>"+all+"</option>"+list.map((x)=>"<option>"+esc(x)+"</option>").join("");
fill($("c"),"All categories",[...new Set(R.map((x)=>x[3]))].sort());fill($("r"),"All rarities",["Common","Uncommon","Epic","Legendary","Exotic"]);fill($("s"),"All states",["live","data","planned"]);
const usd=(v)=>"$"+v.toLocaleString("en-US");
function draw(){const q=$("q").value.toLowerCase(),c=$("c").value,r=$("r").value,s=$("s").value;
const L=R.filter((x)=>(!q||(x[0]+" "+x[1]+" "+x[2]).toLowerCase().includes(q))&&(!c||x[3]===c)&&(!r||x[5]===r)&&(!s||x[11]===s));
$("n").textContent=L.length+" of "+R.length;
$("m").innerHTML=L.map((x)=>{const i=x[14],b=x[12];return "<article><div class=pic style=\\""+(i?"background-image:url(icons/atlas/Icons-"+String(i[0]).padStart(2,"0")+".png);background-position:-"+i[1]*.5625+"px -"+i[2]*.5625+"px":"")+"\\"></div><div><span class=state>"+x[11]+"</span><h2 style=\\"color:var(--"+x[5]+")\\">"+esc(x[1])+"</h2><div class=sub>"+x[0]+" · "+esc(x[3])+" · "+(x[6]?x[6]+"×"+x[7]+", stack "+x[8]:"not a bag item")+"</div><div class=sub>Value "+usd(x[9])+(b?" · "+(b[0]?"research "+usd(b[0])+", ":"")+"price "+usd(b[1])+", level "+b[2]:"")+"</div><p>"+esc(x[10])+"</p></div></article>"}).join("")}
for(const e of ["q","c","r","s"])$(e).addEventListener("input",draw);draw();
</script></html>`;
fs.writeFileSync(path.join(out, "gallery.html"), html);
console.log(rows.length + " items, " + missing + " without a picture, " + Math.round(html.length / 1024) + " KB");
