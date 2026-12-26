// All measurements are dialog units. The marks are decorative, never buttons.
// Each bar is [left, top, width, height] relative to its page's mark.
const marks = {
  audio: [[0,4,2,3],[4,2,2,7],[8,0,2,10],[12,3,2,5],[16,4,2,3]],
  frame: [[0,0,5,2],[0,1,2,3],[12,0,5,2],[15,1,2,3],[0,6,2,3],[0,8,5,2],[15,6,2,3],[12,8,5,2],[7,4,3,2]],
  rhythm: [[0,0,2,10],[5,4,2,6],[10,0,2,10],[15,4,2,6]],
  page: [[0,0,16,2],[0,4,12,2],[0,8,7,2]],
};
const palettes = {
  mimi: ['AB326E','D75591','FFDAEC','audio'],
  kiri: ['6742B4','9166D9','E8DEFF','frame'],
  tick: ['006F70','179697','CAEFED','rhythm'],
  viva: ['854C26','B77843','F9E4CC','page'],
};
export function presentation(id) {
  const [ink,accent,wash,mark] = palettes[id] ?? palettes.kiri;
  return { ink, accent, wash, mark:marks[mark] };
}

// Place the approved 4x portrait against the bottom edge of the window. The
// native and HTML previews share this exact composited BMP. Source art stays
// untouched. Only white paper connected to the outside is used as backdrop.
const rgb = hex => [4,2,0].map(i=>parseInt(hex.slice(i,i+2),16)); // BMP is BGR
export function renderPanel(source, id) {
  const w = 656, h = 1256, count = w*h, offset = 54;
  if (source.length !== offset + 3*count || source.readInt32LE(18)!==w || source.readInt32LE(22)!==h)
    throw new Error('Expected a bottom-up 4x sidebar');
  const paper = new Uint8Array(count), queue = new Int32Array(count);
  let n = 0;
  function visit(index) {
    if (paper[index]) return;
    const p = offset + index*3;
    if (Math.min(source[p],source[p+1],source[p+2]) < 248) return;
    paper[index] = 1; queue[n++] = index;
  }
  for (let x=0;x<w;x++) { visit(x); visit(count-1-x); }
  for (let i=0;i<n;i++) {
    const j=queue[i];
    if (j%w) visit(j-1);
    if (j%w<w-1) visit(j+1);
    if (j>=w) visit(j-w);
    if (j<count-w) visit(j+w);
  }
  // Ignore isolated flecks in the paper margin.
  let start=0;
  for (;start<Math.floor(h/4);start++) {
    let painted=0;
    for(let x=0;x<w;x++) painted+=1-paper[start*w+x];
    if (painted>w/8) break;
  }
  if (start>=Math.floor(h/4)) start=0;
  const out = Buffer.from(source), palette = presentation(id);
  const wash = rgb(palette.wash), accent = rgb(palette.accent);
  const stars = [[88,317,23],[545,244,30],[594,302,11],[153,214,12],[45,416,8]];
  for (let y=0;y<h;y++) for (let x=0;x<w;x++) {
    const dst=offset+((h-1-y)*w+x)*3, index=(h-1-y+start)*w+x;
    if (index<count && !paper[index]) {
      const p=offset+index*3;
      out[dst]=source[p]; out[dst+1]=source[p+1]; out[dst+2]=source[p+2];
      continue;
    }
    // A soft halo, a fine orbit and a few four-point highlights. Fade to the
    // white page on the right so the picture has no hard vertical seam.
    const dx=x-253, dy=y-727;
    const distance=Math.sqrt(dx*dx+dy*dy);
    const tint=Math.max(0,1-distance/720)*0.96+(distance<410?0.29:0);
    let shine=Math.abs(distance-457)<1.5 ? 0.35 : 0;
    if (y<448) for (const [cx,cy,r] of stars) {
      const a=Math.abs(x-cx), b=Math.abs(y-cy);
      if (a<r && b<r*1.34 && Math.sqrt(a/r)+Math.sqrt(b/(r*1.34))<1) shine=0.76;
    }
    const fade=Math.min(1,(w-x)/120)*Math.min(1,y/190);
    for(let c=0;c<3;c++) out[dst+c]=Math.max(0,Math.round(255-fade*((255-wash[c])*tint+(255-accent[c])*shine)));
  }
  return out;
}
