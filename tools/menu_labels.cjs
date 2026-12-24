// Render the approved TH08 lettering in the same canvas environment as its source.
const {chromium} = require("playwright");
const {pathToFileURL} = require("node:url");
const fs = require("node:fs");
(async () => {
  const browser = await chromium.launch({
    headless: true, executablePath: process.env.TH08_CHROME || undefined
  });
  try {
    const view = await browser.newPage();
    await view.goto(pathToFileURL(process.argv[2]).href);
    await view.waitForSelector("body[data-ready=yes]");
    const labels = await view.evaluate(async () => {
      await document.fonts.ready;
      const out = {};
      function paint(name, width, height, render) {
        const canvas = document.createElement('canvas');
        canvas.width = width * 2;
        canvas.height = height * 2;
        const ctx = canvas.getContext('2d');
        ctx.scale(2, 2);
        render(ctx);
        out[name] = canvas.toDataURL();
      }
      D.songs.forEach(([title, notes], i) => {
        paint('song'+i,247,16,c=>musicLine(c,title,2,8,13,243,0xc0e0ff));
        notes.slice(1).forEach((line,j)=>paint('note'+(i*8+j),300,16,c=>musicLine(c,line,2,8,13,296,0xffe0c0)));
      });
      ['処理落ち率','通常','処理落ち','ボスまで','再生'].forEach((name,i)=>
        paint('replayJa'+i,98,24,c=>text(c,name,49,12,i?17:14,white,'center',94)));
      for (let i=0;i<4;i++) {
        for(let selected=0;selected<2;selected++) {
          paint('column'+(i+4*selected),80,240,c=>{
            drawTeam(c,i,[62,51,49,38][i],115,.39,(48+207*selected)/255);
            teamShade(c,i,0,selected);
          });
        }
      }
      return out;
    });
    fs.writeFileSync(process.argv[3], JSON.stringify(labels));
  } finally {
    await browser.close();
  }
})().catch(e=>{ console.error(e); process.exitCode=1; });
