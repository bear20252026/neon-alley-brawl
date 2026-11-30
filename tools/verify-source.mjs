#!/usr/bin/env node
// Source contract for Neon Alley Brawl. Fast, engine-free checks that keep the
// project easy to adapt: data files parse, referenced assets exist, every
// localisation key exists in both languages, and script loads resolve.
import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import { join, relative } from 'node:path'
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'

const ROOT = fileURLToPath(new URL('..', import.meta.url))
const read = p => readFileSync(join(ROOT, p), 'utf8')
const json = p => JSON.parse(read(p))
const res = p => join(ROOT, p.replace(/^res:\/\//, ''))

// project wiring
const project = read('project.godot')
assert.match(project, /run\/main_scene="res:\/\/scenes\/main\.tscn"/)
for (const a of ['Game="\\*res://autoload/game.gd"', 'Sfx="\\*res://autoload/sfx.gd"']) assert.match(project, new RegExp(a))

// tuning + stages
const tuning = json('config/tuning.json')
const stages = json('config/stages.json').stages
for (const k of ['world', 'player', 'moves', 'combo_chain', 'combo', 'enemies', 'camera', 'rank']) assert.ok(tuning[k], `tuning.${k}`)
for (const [id, chain] of Object.entries(tuning.combo_chain)) {
  if (id.startsWith('_')) continue
  for (const next of Object.values(chain)) assert.ok(tuning.moves[next], `combo_chain ${id} -> ${next}`)
}
assert.equal(stages.filter(s => !s.boss).length, 2, 'exactly two regular stages')
assert.ok(stages.at(-1).boss, 'boss fight closes the run')
const kinds = new Set()
for (const s of stages) {
  for (const seg of s.segments) assert.ok(existsSync(join(ROOT, `assets/game/bg/${seg}.png`)), `background ${seg}`)
  assert.ok(existsSync(join(ROOT, `assets/game/audio/music/${s.music}.ogg`)), `music ${s.music}`)
  for (const z of s.zones) for (const w of z.waves) for (const sp of w.spawns) {
    assert.ok(tuning.enemies[sp.type], `enemy ${sp.type}`)
    kinds.add(sp.type)
  }
}
for (const k of ['grunt', 'shield', 'knife', 'boss']) assert.ok(kinds.has(k), `waves use ${k}`)
for (const e of Object.values(tuning.enemies)) {
  assert.ok(existsSync(join(ROOT, `assets/game/sprites/${e.sprite}.png`)), `sprite ${e.sprite}`)
  assert.ok(existsSync(join(ROOT, `assets/game/sprites/${e.sprite}.json`)), `sprite meta ${e.sprite}`)
}

// localisation parity (keys and {placeholders}) + referenced keys
const en = json('localization/en.json')
const zh = json('localization/zh-CN.json')
assert.deepEqual(Object.keys(en).sort(), Object.keys(zh).sort(), 'en/zh-CN keys must match')
for (const key of Object.keys(en)) {
  const ph = s => [...s.matchAll(/\{(\w+)\}/g)].map(m => m[1]).sort()
  assert.deepEqual(ph(en[key]), ph(zh[key]), `placeholders differ for ${key}`)
}
const walk = dir => readdirSync(dir).flatMap(n => {
  const p = join(dir, n)
  return statSync(p).isDirectory() ? walk(p) : [p]
})
const gd = walk(join(ROOT, 'scripts')).concat(walk(join(ROOT, 'autoload'))).filter(p => p.endsWith('.gd'))
for (const file of gd) {
  const src = readFileSync(file, 'utf8').split('\n').filter(l => !l.trim().startsWith('#')).join('\n')
  for (const m of src.matchAll(/L10n\.t\("([a-z0-9_.]+)"\s*[,)]/g)) assert.ok(en[m[1]] !== undefined, `${relative(ROOT, file)} uses missing key ${m[1]}`)
  for (const m of src.matchAll(/(?:pre)?load\("(res:\/\/[^"%]+)"\)/g)) assert.ok(existsSync(res(m[1])), `${relative(ROOT, file)} loads missing ${m[1]}`)
}
for (const s of stages) for (const k of [s.title_key, s.subtitle_key, ...s.zones.map(z => z.hint).filter(Boolean)]) assert.ok(en[k], `stage key ${k}`)
for (const t of tuning.combo.tiers) assert.ok(en[t.key], `combo tier key ${t.key}`)

// web shell + verification hooks
assert.ok(read('web/export.json').includes('loading-background.webp'))
assert.ok(existsSync(join(ROOT, 'assets/game/ui/loading-background.webp')))
const hooks = json('game-verification.json')
assert.equal(hooks.version, 1)
for (const c of hooks.checks) assert.ok(existsSync(res(c.path)), `hook ${c.path}`)

console.log(`Neon Alley source contract passed (${gd.length} scripts, ${Object.keys(en).length} strings, ${stages.length} stages).`)
