# Neon Alley Brawl / 霓虹街头 — Adapting guide

A pixel-art side-scrolling beat 'em up built on Godot 4 (2D, Web export). The game has two stages
(Neon Street, Parking Garage) and one boss fight (Rooftop, Baron Vex). This page covers what to
edit when you adapt it.

霓虹街头是基于 Godot 4（2D，Web 导出）的像素风横版清版格斗游戏：两个关卡（霓虹街道、地下停车场）加一场天台 Boss 战（巴伦·维克斯）。下面列出改编时要动的文件。

## Where things live / 文件分布

| Want to change / 想改什么 | Edit / 改这里 |
| --- | --- |
| Damage, speed, combo windows, hit-stop, knockback, camera, ranks | `config/tuning.json` |
| Stages, fight zones, waves, spawns, props, music, par time | `config/stages.json` |
| All text (EN / 简体中文) | `localization/en.json`, `localization/zh-CN.json` |
| Key / gamepad bindings | `scripts/core/input_setup.gd` |
| Player moves (combo, jump kick, roll, grab/throw, weapons) | `scripts/world/player.gd` |
| Shared body physics, hurt, knockdown | `scripts/world/actor.gd` |
| Enemy AI: grunt / shield / knife / boss | `scripts/world/enemy*.gd`, `scripts/world/boss.gd` |
| Hit resolution, juice, scoring, wave flow | `scripts/world/stage.gd` |
| Sparks, particles, damage pop-ups / camera shake | `scripts/world/fx.gd` / `scripts/world/cam.gd` |
| Screens: title, HUD, pause, settings, results, touch | `scripts/ui/*.gd` (shared style in `ui_kit.gd`) |
| Flow: title → guide → stages → results, save data | `scripts/main.gd`, `autoload/game.gd` |
| Sound effects and music routing | `autoload/sfx.gd`, files in `assets/game/audio/` |

## Tuning (`config/tuning.json`)

- `moves`: every player attack (`jab`, `cross`, `highkick`, `uppercut`, `heavy`, `jumpkick`, `grab_knee`,
  `throw`, `sign_swing`, `sign_smash`, `crate_throw`) uses the same fields: `startup` / `active` /
  `recovery` (s), `damage`, `reach` [min, max] (world px), `knock` (px/s), `launch`, `knockdown`, `stun`,
  `hitstop` (frames), `shake`, `lunge`, `sfx`, `fx`. `guard_break: true` breaks a Riot Brute's guard;
  `finisher: true` counts toward breaking the boss's poise.
- `combo_chain`: what the next light / heavy press turns into after each move (jab → cross → high kick;
  heavy from jab or cross → uppercut launcher).
- `combo`: combo window, rating tiers (hit counts, text key, colour) and the score multiplier.
- `enemies.<kind>`: HP, speeds, score and attack for `grunt`, `shield`, `knife`, `boss`. `think` is the
  pause between decisions and `aggression` how eagerly it asks for an attack slot.
- `ai`: how many enemies may commit to an attack at the same time.
- `items`: heal values for food drops. `rank`: thresholds of the S–D stage rank.

Keys starting with `_` are comments. Values are read at runtime through `Game.T("section.key", default)`.

## Stages and waves (`config/stages.json`)

Stages play in order. The last stage is the boss stage.

```json
{"x": 440, "hint": "hint.first_fight", "waves": [
  {"spawns": [{"type": "grunt", "side": "right", "lane": 0.3},
              {"type": "knife", "side": "left", "lane": 0.8, "delay": 0.8}]},
  {"next_when_alive": 0, "spawns": [{"type": "shield", "side": "right", "lane": 0.5}]}
]}
```

- `x`: when the player walks past this point, the camera locks and the waves start. When the zone is
  clear, "GO ▶" appears and scrolling unlocks.
- `type`: `grunt`, `shield`, `knife` or `boss`. `side`: `left` / `right`. `lane`: 0 = back of the walkable
  band, 1 = front. `delay`: seconds.
- `next_when_alive`: the next wave starts once this many enemies (or fewer) are left alive.
- `props`: `crate` / `trashcan` / `tires` break when hit; crates can also be lifted and thrown. `sign` is a melee weapon.
  `drop` spawns food (`can`, `noodle`) that heals.

## How to beat each enemy (design intent)

- **Hoodie Thug (grunt)**: a standard target for light combos. Ends in the launcher.
- **Riot Brute (shield)**: blocks attacks from the front. Hit it from behind, grab it, or use a heavy attack to break its guard (then it's open for a combo). It turns slowly.
- **Knife Dancer (knife)**: keeps its distance and throws knives along your depth lane. Step off the lane, roll through the knife, or hit the knife to send it back. It backflips away if you get close, so corner it or jump-kick it.
- **Baron Vex (boss)**: has super armor while he attacks, so punish his recovery. Enough finisher damage breaks his poise and knocks him down. Jump his ground shockwave and sidestep his bull charge; if the charge hits the arena wall, he's left dizzy. At half HP he enters phase 2: he gets faster and calls in backup.

## Art and audio pipeline

`tools/art/build_sprites.py` turns high-res 4×2 pose sheets into low-res pixel atlases
(`assets/game/sprites/<name>.png` + `.json` frame map). `tools/art/build_env.py` pixelates the
backgrounds and converts audio. To re-skin a character, replace its raw sheet, rerun the script and keep
the frame names.

Walk cycles use their own 4×2 sheet per character (`walk/<name>_walk.png` in the raw folder) with the
8 classic phases: contact, down, passing, up, then the same for the other leg. Every frame is scaled to
the character's `walk_height` times its phase ratio (`WALK_PHASE_HEIGHT`). This keeps the feet planted
while the head bobs. The frame order and fps each character plays live in the `"walk"` entry of its
script (`player.gd`, `enemy*.gd`, `boss.gd`), so you can skip a bad frame without redrawing it.

Nova's walk is cut from a generated video instead. That gives better frame-to-frame consistency
(colours, proportions, arm swing). The steps:

1. Put one walk pose on a flat `#00FF00` 1280×720 frame and use it as the first keyframe of an
   image-to-video clip. Prompt for walking in place, a locked camera, a strict side view and a plain
   green background.
2. Run `python3 tools/art/video_to_sheet.py --video clip.mp4 --out <raw>/walk/<name>_walk_video.png`.
   The script keys out the green, finds one full left+right gait period by self-similarity and samples
   8 evenly spaced frames into a 4×2 sheet.
3. Point the character's sheet list in `build_sprites.py` at `walk/<name>_walk_video`. Sheets ending
   in `_video` share one scale, which keeps the real body bob from the clip. Then set the `"walk"` fps
   so that one cycle covers about two strides at the character's `walk_speed`.

## Checks / 检查

- `npm run check`: boot, combat outcome check (`selftest/combat_check.tscn`) and data check.
- `./verify.sh`: the above plus a full headless bot playthrough (`scripts/dev/autoplay.gd`).
- Debug Preview only: add `?stage=0|1|2` to jump straight to a stage and `&touch=1` to show the phone controls on a desktop.
