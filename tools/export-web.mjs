import {existsSync,mkdirSync,readFileSync,rmSync,statSync,writeFileSync} from 'node:fs';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {dirname,join} from 'node:path';

const root=join(dirname(fileURLToPath(import.meta.url)),'..');
const manifest=JSON.parse(readFileSync(join(root,'web/export.json'),'utf8'));
const lock=JSON.parse(readFileSync(join(root,'assets.lock.json'),'utf8')).assets;
const assets=Object.entries(manifest.assets).map(([target,source])=>{
  if (!statSync(join(root,source),{throwIfNoEntry:false})?.isFile()) throw new Error('Restore loading asset before export: '+source);
  const data=readFileSync(join(root,source)), pin=lock[source];
  if (!pin || pin.size!==data.length || pin.sha256!=='sha256:'+createHash('sha256').update(data).digest('hex')) throw new Error('Loading asset does not match assets.lock.json: '+source);
  return [target,data];
});
const output=join(root,'dist');
const shell=join(root,manifest.shell.output);
const previous=existsSync(shell) ? readFileSync(shell) : null;
mkdirSync(output,{recursive:true});
try {
  execFileSync(process.execPath,[join(root,manifest.shell.builder),'--output',shell],{cwd:root,stdio:'inherit'});
  execFileSync(process.env.GODOT_BIN || process.env.GODOT || 'godot',[
    '--headless','--path',root,'--export-release','Web',join(output,'index.html'),
  ],{cwd:root,stdio:'inherit'});
  for (const [target,data] of assets) writeFileSync(join(output,target),data);
} finally {
  if (previous !== null) writeFileSync(shell,previous);
  else rmSync(shell,{force:true});
}
