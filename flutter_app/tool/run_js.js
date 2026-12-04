const p=require('./ref_parser.js');const fs=require('fs');
const cases=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
const out=cases.map(c=>{const r=p.parseDocument(c.text,c.known,c.year,undefined,c.pos);return r;});
fs.writeFileSync(process.argv[3],JSON.stringify(out));
