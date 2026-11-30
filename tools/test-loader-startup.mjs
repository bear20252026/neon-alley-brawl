import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import vm from 'node:vm'
const source = readFileSync(new URL('../web/loader.js', import.meta.url), 'utf8')
const logic = source.slice(0, source.indexOf('const ENGINE_SCRIPT_ID')) + source.slice(source.indexOf('const runtimeState ='))
function fixture({ missing = [], constructorError = false } = {}) {
  const elements = new Map(), listeners = new Map(), intervals = new Map(), paints = [], errors = []
  let now = 0, options, resolve, reject, reloads = 0
  const started = new Promise((yes, no) => { resolve = yes; reject = no })
  const element = id => {
    if (!elements.has(id)) elements.set(id, { hidden: id === 'loader-notice' || id === 'loader-retry', textContent: '', dataset: {}, classList: { add() {}, toggle() {} },
      addEventListener(name, fn) { this[name] = fn }, removeAttribute(name) { delete this[name] },
      getBoundingClientRect: () => ({ width: 800, height: 600 }), focus() {}, remove() { this.removed = true } })
    return elements.get(id)
  }
  class Engine {
    static getMissingFeatures() { return missing }
    constructor() { if (constructorError) throw new Error('WASM constructor failed') }
    startGame(value) { options = value; return started }
  }
  const canvas = element('canvas')
  const window = { Engine, devicePixelRatio: 1, innerWidth: 800, innerHeight: 600, location: { reload: () => reloads++ },
    addEventListener: (name, fn) => listeners.set(name, fn), removeEventListener: name => listeners.delete(name),
    setInterval: fn => { intervals.set(1, fn); return 1 }, clearInterval: id => intervals.delete(id),
    requestAnimationFrame: fn => paints.push(fn), cancelAnimationFrame() {} }
  const context = vm.createContext({ window, document: { body: element('body') }, navigator: { maxTouchPoints: 0 }, performance: { now: () => now },
    console: { error: (...args) => errors.push(args) }, canvas, requireElement: element, searchParameters: new URLSearchParams(),
    SLOW_LOAD_NOTICE_MS: 15000, STALLED_LOAD_NOTICE_MS: 30000, GODOT_CONFIG: {}, webT: key => key })
  vm.runInContext(logic, context)
  return { element, listeners, intervals, errors, resolve, reject, reloads: () => reloads,
    progress: (current, total) => options.onProgress(current, total), tick(ms) { now += ms; for (const fn of intervals.values()) fn() },
    async settle() { await Promise.resolve(); await Promise.resolve() }, async paint() { paints.shift()?.(); await Promise.resolve() } }
}
const f = fixture()
assert.doesNotMatch(source, /<video|\.mp4/, 'static title must not request video media')
f.tick(130000); assert.equal(f.element('loader-notice').textContent, 'web.stalled_notice'); assert.equal(f.element('loader-retry').hidden, false)
f.progress(30, 100); assert.equal(f.element('loader-notice').textContent, 'web.loading_notice'); assert.equal(f.element('loader-percent').textContent, '30%')
f.tick(30000); f.progress(30, 100); assert.equal(f.element('loader-notice').textContent, 'web.stalled_notice')
f.progress(100, 0); f.tick(30000); f.progress(100, 100); assert.equal(f.element('loader-notice').textContent, 'web.loading_notice')
f.tick(30000); f.progress(100, 100); assert.equal(f.element('loader-notice').textContent, 'web.stalled_notice')
f.resolve(); await f.settle(); await f.paint(); await f.paint(); await f.settle()
assert.equal(f.element('runtime-state').removed, true); assert.equal(f.intervals.size, 0); assert.equal(f.errors.length, 0)
for (const kind of ['promise', 'error', 'unhandledrejection']) {
  const e = fixture(); e.tick(130000)
  if (kind === 'promise') e.reject(new Error('Network failed'))
  else e.listeners.get(kind)({ error: new Error('Runtime failed') })
  await e.settle(); const copy = e.element('loader-detail').textContent
  e.tick(130000); e.progress(100, 100); e.resolve(); await e.settle(); await e.paint(); await e.paint()
  assert.equal(e.element('loader-detail').textContent, copy); assert.equal(e.element('loader-notice').hidden, true)
  assert.equal(e.element('runtime-state').removed, undefined); assert.equal(e.intervals.size, 0)
  e.element('loader-retry').click(); assert.equal(e.reloads(), 1)
}
for (const options of [{ missing: ['WebGL2'] }, { constructorError: true }]) {
  const e = fixture(options); e.tick(130000); assert.equal(e.element('loader-retry').hidden, false); assert.equal(e.element('loader-notice').hidden, true); assert.equal(e.intervals.size, 0)
}
assert.doesNotMatch(source, /autoplay|preload="auto"/)
console.log('PASS: slow/stalled/resumed engine startup, late readiness, persistent true errors, Retry, and static title without video downloads.')
