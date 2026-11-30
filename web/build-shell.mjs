import {readFileSync,writeFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {dirname,join} from 'node:path';
const dir=dirname(fileURLToPath(import.meta.url));
const catalogs=Object.fromEntries(['en','zh-CN'].map(locale => [locale,Object.fromEntries(Object.entries(JSON.parse(readFileSync(join(dir,'../localization/'+locale+'.json'),'utf8'))).filter(([key])=>key.startsWith('web.')))]));
let js='const WEB_CATALOGS = '+JSON.stringify(catalogs).replaceAll('<','\\u003c')+';\n'+readFileSync(join(dir,'i18n.js'),'utf8')+'\n'+readFileSync(join(dir,'loader.js'),'utf8');
const css=readFileSync(join(dir,'manus-fonts.css'),'utf8')+'\n'+readFileSync(join(dir,'loader.css'),'utf8');
const html='<!doctype html>\n<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><meta name="manus-game-loading-screen" content="1"><title>$GODOT_PROJECT_NAME</title><link rel="preload" as="image" href="loading-background.webp"><style>'+css+'</style>$GODOT_HEAD_INCLUDE</head><body><div id="root"></div><script>const GODOT_CONFIG = $GODOT_CONFIG; const GODOT_SCRIPT_URL = "$GODOT_URL";\n'+js+'</script></body></html>\n';
const args=process.argv.slice(2);
if (args.length===1 && args[0]==='--stdout') process.stdout.write(html);
else if (args.length===1 && args[0]==='--check') {
  if (html.includes('__TITLE_ASSETS__') || !html.includes('loading-background.webp')) throw new Error('Scroller Web shell has unresolved assets');
  console.log('Scroller Web shell verified.');
} else if (args.length===2 && args[0]==='--output') {
  writeFileSync(args[1],html);
} else throw new Error('Use --check, --stdout or --output <generated-shell-path>');
