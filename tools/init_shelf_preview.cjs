const fs = require('node:fs'), crypto = require('node:crypto'), path = require('node:path');
const dir = path.join(process.env.LOCALAPPDATA, 'HadalPreview');
fs.mkdirSync(dir,{recursive:true});
const file = path.join(dir, 'internet.json');
if (!fs.existsSync(file)) {
 const {privateKey} = crypto.generateKeyPairSync('rsa',{modulusLength:2048});
 fs.writeFileSync(file, JSON.stringify({...privateKey.export({format:'jwk'}),access:crypto.randomBytes(32).toString('hex')}),{flag:'wx'});
}
