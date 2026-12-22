(() => {
const base=new URL('vision/',document.baseURI).href
function load(file){
 return new Promise((resolve,reject)=>{
 const s=document.createElement('script');s.src=base+file;s.onload=resolve;s.onerror=reject;document.head.appendChild(s)
 })
}
window.forgeDecode=async bytes=>{
 if(!window.ZXing)await load('zxing.js')
 const url=URL.createObjectURL(new Blob([bytes]))
 try{return (await new ZXing.BrowserMultiFormatReader().decodeFromImageUrl(url)).getText()}
 finally{URL.revokeObjectURL(url)}
}
let job
window.forgeCancel=()=>{if(job){job.cancelled=true;job.worker?.terminate();job=null}}
window.forgeRead=async (bytes,notify)=>{
 window.forgeCancel()
 const run=job={}
 try{
 if(!window.Tesseract)await load('tesseract.min.js')
 if(run.cancelled)throw Error('cancel')
 const worker=await Tesseract.createWorker(['chi_tra','eng'],1,{
 workerPath:base+'worker.min.js',workerBlobURL:false,corePath:base+'tesseract-core-lstm.wasm.js',langPath:base.slice(0,-1),
 logger:m=>{if(!run.cancelled)notify(m.status==='recognizing text'?0.5+m.progress*.5:m.progress*.45)}
 })
 run.worker=worker
 if(run.cancelled)throw Error('cancel')
 const {data}=await worker.recognize(new Blob([bytes]),{}, {blocks:true,text:true})
 return JSON.stringify(data.blocks?.flatMap(b=>b.paragraphs.flatMap(p=>p.lines.map(l=>[l.text,l.bbox.x0,(l.bbox.y0+l.bbox.y1)/2,l.bbox.y1-l.bbox.y0])))||[])
 }finally{run.worker?.terminate();if(job===run)job=null}
}
})()
