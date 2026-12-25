// Builds assets/cross_refs.tsv.gz from OpenBible.info cross_references.txt (CC BY 4.0).
// node tools/xref/build_xref.js [minVotes] [perVerse]
// Output rows: "B.C.V<TAB>B.C.V[-B.C.V];B.C.V..." (canonical ids 1..66, KJV/NWT numbering).
const fs = require('fs');
const zlib = require('zlib');
const minVotes = +(process.argv[2] ?? 2);
const perVerse = +(process.argv[3] ?? 15);
const osis = ['Gen','Exod','Lev','Num','Deut','Josh','Judg','Ruth','1Sam','2Sam','1Kgs','2Kgs','1Chr','2Chr','Ezra','Neh','Esth','Job','Ps','Prov','Eccl','Song','Isa','Jer','Lam','Ezek','Dan','Hos','Joel','Amos','Obad','Jonah','Mic','Nah','Hab','Zeph','Hag','Zech','Mal','Matt','Mark','Luke','John','Acts','Rom','1Cor','2Cor','Gal','Eph','Phil','Col','1Thess','2Thess','1Tim','2Tim','Titus','Phlm','Heb','Jas','1Pet','2Pet','1John','2John','3John','Jude','Rev'];
const id = Object.fromEntries(osis.map((o, i) => [o, i + 1]));
const conv = (r) => { const [b, c, v] = r.split('.'); if (!id[b]) throw new Error('book ' + r); return `${id[b]}.${c}.${v}`; };
const lines = fs.readFileSync(__dirname + '/cross_references.txt', 'utf8').split(/\r?\n/);
const map = new Map();
let kept = 0;
for (const line of lines.slice(1)) {
  if (!line.trim() || line.startsWith('#')) continue;
  const [from, to, votes] = line.split('\t');
  if (+votes < minVotes) continue;
  const target = to.split('-').map(conv).join('-');
  const key = conv(from);
  if (!map.has(key)) map.set(key, []);
  map.get(key).push([+votes, target]);
}
const out = [];
for (const [k, arr] of map) {
  arr.sort((a, b) => b[0] - a[0]);
  const top = arr.slice(0, perVerse).map((x) => x[1]);
  kept += top.length;
  out.push(`${k}\t${top.join(';')}`);
}
const header = '# Cross-references: OpenBible.info, https://www.openbible.info/labs/cross-references/, CC BY 4.0\n';
const gz = zlib.gzipSync(header + out.join('\n') + '\n', { level: 9 });
fs.writeFileSync(process.argv[4] ?? 'assets/cross_refs.tsv.gz', gz);
console.log({ minVotes, perVerse, verses: map.size, refs: kept, bytes: gz.length });
