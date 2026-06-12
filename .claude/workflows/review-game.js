export const meta = {
  name: 'review-game',
  description: 'Multi-lens adversarial review of The Long Road codebase',
  phases: [
    { title: 'Review', detail: '5 parallel lenses' },
    { title: 'Verify', detail: 'skeptic per critical/major finding' },
  ],
}

const ROOT = '/Users/mac/Desktop/personal/games/road'

const CTX = `
Codebase: ${ROOT} — "The Long Road", a The-Long-Drive-style survival driving
game, Godot 4.6, all procedural, GDScript. Read docs/ARCHITECTURE.md first
for the system map. Core (hand-written): project.godot, src/main.gd,
src/autoload/, src/core/, src/car/, src/player/, src/items/. Modules
(agent-written, loaded by path, no class_name): src/world/, src/env/,
src/ui/, src/audio/, src/events/, plus tools/.
Validation commands that currently ALL PASS (do not report things these
already prove work): godot --headless -- --smoke | --boottest --seed=7 |
--drivetest --seed=7 (macOS: no timeout command; background + kill if needed).
Known/accepted: engine_force sign flipped on purpose in car.gd; cars
can_sleep=false; modules avoid class_name deliberately; --import must never
run; floors of structures are intentionally collision-free; single engine
audio voice; radio stays on after exit. Do not report these.
`

const FINDINGS_SCHEMA = {
  type: 'object',
  properties: {
    findings: {
      type: 'array',
      items: {
        type: 'object',
        properties: {
          file: { type: 'string' },
          line: { type: 'number' },
          severity: { type: 'string', enum: ['critical', 'major', 'minor', 'tuning'] },
          title: { type: 'string' },
          detail: { type: 'string', description: 'what breaks, when, and why — with code evidence' },
          fix: { type: 'string', description: 'concrete suggested fix' },
        },
        required: ['file', 'severity', 'title', 'detail', 'fix'],
      },
    },
  },
  required: ['findings'],
}

const LENSES = [
  {
    key: 'integration',
    prompt: `${CTX}
LENS: cross-module integration. Hunt for: wrong signal arities/names on Bus
connects, calls to core methods with wrong args or on possibly-null/freed
objects (despawned cars, freed parts, reload), assumptions that break when
get_tree().reload_current_scene() restarts the run (statics, Game state,
meta flags, leftover signal connections to freed nodes), module load-order
assumptions, duplicate WorldEnvironments/cameras, the player being
reparented into the car (get_tree().current_scene usage while seated),
structures/world contract mismatches. Severity critical = crash/softlock,
major = feature silently broken. Max 10 findings, only ones you can show in
code.`,
  },
  {
    key: 'godot-api',
    prompt: `${CTX}
LENS: Godot 4.6 API misuse. Hunt for: properties/methods that don't exist in
4.6 (would error only when that line executes — check rarely-executed paths:
death, tear-off, despawn, radio cycling, UFO, sleeping, siphoning), wrong
enum names, Godot 3-isms, await misuse (awaiting freed objects, timers during
pause), physics misuse (changing transforms of rigid bodies mid-step,
reparenting physics bodies without deferring, raycast layer math), Callable
captures of freed nodes (InteractZone lambdas capturing despawned cars),
tween on freed nodes. Verify each suspicion against the actual 4.6 API
(your training knowledge of Godot 4.x class reference; be precise about
property names). Max 10 findings.`,
  },
  {
    key: 'gameplay-core',
    prompt: `${CTX}
LENS: core gameplay logic edge cases in src/car/, src/player/, src/items/,
src/main.gd, src/autoload/. Hunt: remove/install parts while engine running
or while seated (wheel removal of the car you sit in!), tear-off of a door
while the player sits behind it, hands item when entering car (carried
CarPart visible through windshield? dropped correctly?), death while seated
(reparent/respawn flow), sleeping while seated then exiting, fuel siphon
into full can, installing a wheel while the car rolls, hood open + crash
tear-off of open hood (marker rotated -> torn part flies with rotated
basis?), battery ejection while driving, picking up a part that another
car's slot still references, distance reporting with derelict cars,
interaction ray hitting parts of a MOVING car, Game.eat negative water for
jerky. For each: is it actually broken in code? Max 12 findings.`,
  },
  {
    key: 'performance',
    prompt: `${CTX}
LENS: performance and leaks. Hunt: per-frame allocations in hot paths
(parts_for_sim() builds a Dictionary every physics frame for every car —
check what else), get_nodes_in_group/find_child in _process, unbounded
arrays (toasts, debris parts never despawned after tear-off, items dropped
forever, audio one-shot players), chunk/structure leaks on despawn (are
freed chunks actually freed — check the streamer), MultiMesh rebuilt per
frame anywhere, particles always emitting, audio generator buffer pushes
per frame size, star dome update cost, HUD per-frame string building
(acceptable if small — only flag egregious), physics costs (trimesh
collisions of many chunks, contact monitors). Quantify when possible. Max
10 findings, real ones only — this runs at 145 fps headless already, so
focus on growth-over-time leaks and worst-case spikes (long drives, many
torn parts).`,
  },
  {
    key: 'fun-balance',
    prompt: `${CTX}
LENS: fun & balance (numbers, not code style). Simulate mentally with the
actual constants in the code: Day = 960 s real. Thirst empties in ~24 real
min (1.5 day-lengths) — is eating/drinking pressure right vs loot density
(structures every 250-700 m, drive ~60-90 km/h)? Fuel: tank 40 L, burn rate
in engine_sim.gd — compute km per tank and compare with gas station spacing
and jerry can 10 L. Engine wear 0.012/s at 3000 rpm baseline — how many real
minutes until a 62% starter engine dies? Air filter -0.018/s scaled — too
fast/slow? Crash damage scale (impulse-2.8)*7.5 vs panel tear thresholds —
will doors fly off on every pothole or never? Battery 4.5%/s cranking with
0.2-0.95 catch chance — frustration risk? Derelict quality 0.2-0.9 — can you
realistically rebuild? Needs drain vs sleep benefits. Report findings as
severity "tuning" with CONCRETE new values + the math justifying them. Also
flag any fun-killer (e.g., stall-on-crank loops, undiscoverable mechanics
given the HUD prompts). Max 12 findings.`,
  },
]

const VERDICT_SCHEMA = {
  type: 'object',
  properties: {
    real: { type: 'boolean' },
    reasoning: { type: 'string' },
    corrected_fix: { type: 'string', description: 'best concrete fix if real, empty if not' },
  },
  required: ['real', 'reasoning'],
}

phase('Review')
const reviews = await parallel(LENSES.map(l => () =>
  agent(l.prompt, { label: `review:${l.key}`, phase: 'Review', schema: FINDINGS_SCHEMA })))

// Barrier justified: dedup across lenses before paying for verification.
const all = reviews.filter(Boolean).flatMap((r, i) => r.findings.map(f => ({ ...f, lens: LENSES[i].key })))
const seen = new Set()
const deduped = all.filter(f => {
  const k = (f.file + '|' + f.title).toLowerCase().replace(/[^a-z0-9|]/g, '')
  if (seen.has(k)) return false
  seen.add(k)
  return true
})
const bugs = deduped.filter(f => f.severity === 'critical' || f.severity === 'major')
const rest = deduped.filter(f => f.severity !== 'critical' && f.severity !== 'major')
log(`${all.length} raw findings -> ${deduped.length} deduped (${bugs.length} critical/major to verify)`)

const verified = await parallel(bugs.map(f => () =>
  agent(`${CTX}
You are a SKEPTIC. A reviewer claims this bug in ${ROOT}:
FILE: ${f.file} ${f.line ? '(around line ' + f.line + ')' : ''}
CLAIM: ${f.title}
DETAIL: ${f.detail}
PROPOSED FIX: ${f.fix}
Read the actual code (and any related files) and try to REFUTE it: does the
claimed scenario actually occur? Is there a guard the reviewer missed? Is
the API actually fine in Godot 4.6? You may run the validation commands or
write a tiny throwaway probe under /tmp (NOT in the project tree) if that
settles it. Default to real=false if you cannot demonstrate the failure
path concretely.`,
    { label: `verify:${(f.title || '').slice(0, 40)}`, phase: 'Verify', schema: VERDICT_SCHEMA })
    .then(v => ({ ...f, verdict: v }))))

const confirmed = verified.filter(Boolean).filter(f => f.verdict && f.verdict.real)
log(`${confirmed.length}/${bugs.length} bugs confirmed by skeptics`)
return {
  confirmed_bugs: confirmed.map(f => ({ file: f.file, line: f.line, severity: f.severity, title: f.title, detail: f.detail, fix: f.verdict.corrected_fix || f.fix, lens: f.lens })),
  refuted: verified.filter(Boolean).filter(f => f.verdict && !f.verdict.real).map(f => ({ title: f.title, why: f.verdict.reasoning.slice(0, 300) })),
  minor_and_tuning: rest,
}