import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';

const source = readFileSync(new URL('../web/loader.js', import.meta.url), 'utf8');
const hooks = source.slice(source.indexOf('const trackedAudioContexts ='), source.indexOf('const runtimeState ='));

function fixture(resumeMode = 'running') {
  const timers = new Map();
  let nextTimer = 1;
  let resumes = 0;
  class AudioContext {
    state = 'suspended';
    resume() {
      resumes++;
      if (resumeMode === 'pending') return new Promise(() => {});
      if (resumeMode === 'rejected') return Promise.reject(new Error('Audio blocked'));
      this.state = 'running';
      return Promise.resolve();
    }
  }
  const window = {
    AudioContext,
    setTimeout(fn, delay) {
      assert.equal(delay, 0, 'static title launch must have no media wait');
      const id = nextTimer++;
      timers.set(id, fn);
      return id;
    },
    clearTimeout(id) { timers.delete(id); },
  };
  vm.runInContext(hooks, vm.createContext({window}));
  new window.AudioContext();
  return {window, timers, resumes: () => resumes, flush() {
    const pending = [...timers.values()];
    timers.clear();
    for (const fn of pending) fn();
  }};
}

for (const mode of ['running', 'pending', 'rejected']) {
  const f = fixture(mode), stages = [];
  let commits = 0;
  assert.equal(f.window.protoScrollerScheduleTitleBeatCommit(() => commits++, (...args) => stages.push(args)), true);
  assert.equal(f.resumes(), 1, 'launch interaction resumes available browser audio');
  assert.equal(commits, 0);
  f.flush();
  assert.equal(commits, 1, 'audio permission or pending resume never blocks launch');
  assert.deepEqual(stages, [['scheduled', 0], ['complete']]);
  assert.equal(f.window.__PROTO_SCROLLER_TITLE_MUSIC_SYNC__.committed, true);
  f.flush();
  assert.equal(commits, 1);
  await Promise.resolve();
  await Promise.resolve();
}
const cancelled = fixture();
let commits = 0;
cancelled.window.protoScrollerScheduleTitleBeatCommit(() => commits++);
cancelled.window.protoScrollerCancelTitleBeatCommit('leave-title');
cancelled.flush();
assert.equal(commits, 0);
assert.equal(cancelled.window.__PROTO_SCROLLER_TITLE_MUSIC_SYNC__.cancelled, true);
const replaced = fixture();
replaced.window.protoScrollerScheduleTitleBeatCommit(() => { throw Error('stale commit'); });
replaced.window.protoScrollerScheduleTitleBeatCommit(() => commits++);
replaced.flush();
assert.equal(commits, 1, 'only latest title lifecycle commit runs');
console.log('PASS: static title immediate launch, audio unlock, blocked audio, cancellation and rescheduling.');
