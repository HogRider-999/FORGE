const fs=require('node:fs'),path=require('node:path')
const dir=path.resolve(__dirname,'../../web/vision')
fs.mkdirSync(dir,{recursive:true})
function copy(src,name=path.basename(src)){
 fs.copyFileSync(path.join(__dirname,'node_modules',src),path.join(dir,name))
}
for(const lang of ['chi_tra','eng'])copy('@tesseract.js-data/'+lang+'/4.0.0_best_int/'+lang+'.traineddata.gz')
for(const name of ['worker.min.js','tesseract.min.js']){
 copy('tesseract.js/dist/'+name)
 copy('tesseract.js/dist/'+name+'.LICENSE.txt')
}
copy('tesseract.js-core/tesseract-core-lstm.wasm.js')
copy('@zxing/library/umd/index.min.js','zxing.js')
for(const pkg of ['tesseract.js','tesseract.js-core','@zxing/library'])copy(pkg+(pkg==='tesseract.js'?'/LICENSE.md':'/LICENSE'),path.basename(pkg)+'.LICENSE.txt')
