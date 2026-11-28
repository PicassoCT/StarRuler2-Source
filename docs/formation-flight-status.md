# Formation flight status

Updated 28 November 2026. Development branch: `feature/formation-painter`.

## Implemented scope

The prototype commands one mobile flagship and its support ships. Open
**Formations** in the selected flagship's ship panel. Paint support-design
colours into 11 by 11 cross sections across nine aft-to-fore layers. The
formation volume bridges matching colours between painted layers. Moving
and arrival layouts are edited independently. Named presets save an individual
layout and load it into the selected phase.

**Fly command path** makes the first-person camera the cursor. WASD moves,
Q/E descends or ascends, Shift boosts, and the mouse sets view direction.
Enter sends the recorded spline and both layouts to the authoritative fleet.
Esc returns to the painter without issuing the command. The moving formation
follows the spline tangent; the arrival formation uses the last view direction.
There is no multi-flagship or whole-army coordination yet.

## Reliability changes

- Corrected the exact backwards travel/arrival heading. The engine's general
  vector-to-vector rotation has an antiparallel-axis degeneracy; flight orders
  now use a scoped yaw/pitch composition.
- Kept recorded routes within the 128-point limit without creating duplicate
  neighbours when simplifying an out-and-back turn. Repeated A/B motion can
  remove a complete excursion. An unsimplifiable route stays in the editor
  with feedback instead of sending invalid data.
- Rejected out-of-world coordinates with double-precision comparisons and
  kept the previous route intact when decoding invalid data.
- Guarded saved flight progress, malformed layouts, and invalid rotations.
  Invalid restored orders complete without issuing movement; their destination
  falls back to the object's current position.
- Restored pointer/focus state when flight ends and discarded external pointer
  displacement after focus loss. The modal painter consumes game hotkeys;
  overview movement/zoom state is cleared so it cannot remain stuck on return.
- Distinguished preset name errors, failed writes, and failed loads. Failed
  loads keep the current painting. Canonical preset filenames are validated;
  alternate copies remain recoverable after interrupted writes.

These changes preserve the existing order serialization and network method
signatures. They do not establish a new save or multiplayer compatibility gate.

## Automated validation

Run:

```sh
python3 tests/formation/run.py
```

The suite builds the bundled AngelScript engine and executes the production
formation, flight-path, preset, and flight-order scripts. Vector/quaternion
operations use the original C++ headers. Tests cover geometry, serialization,
invalid inputs, route simplification, facing, saved progress, phase transitions,
and two-copy preset recovery. A GitHub Actions workflow runs the same suite.

See [the harness README](../tests/formation/README.md) for its explicit adapters
and fixtures. The mover, saved-field stream, and preset filesystem are controlled
fixtures. This suite does not test real rendering, native binary save files,
physical fleet movement, or network transport.

The current development environment lacks the full game's graphics/audio
development libraries, so a full engine build and `--test-scripts --no-window`
check have not been completed here. Earlier claims of a local multiplayer test
could not be verified from the repository; multiplayer remains an acceptance
item below.

## Gameplay acceptance still required

1. Build and run the full game; run its script compilation check, then open the
   painter at normal and scaled UI sizes. Verify buttons, typing, paint/erase,
   dropdowns, slice scrolling, and the oblique preview.
2. Fly a path with horizontal turns, vertical travel, and a backwards final
   view. Confirm the flagship and escorts follow it, switch layouts on arrival,
   and retain the chosen final direction.
3. Alt-Tab while moving, release keys outside the window, return, and exit the
   painter. Verify no camera jump, continuing movement, or overview drift.
4. Save and reload during an active flight. Verify native save compatibility,
   route progress, support assignments, and the final phase transition.
5. Run a host and client with the same branch. Issue the order from each player's
   own fleet; compare route completion, formation offsets, and arrival direction.
   Ownership checks are present in the existing restricted-remote dispatcher,
   but real network behavior has not yet been exercised by this suite.

## Open interaction and integration decisions

- A flagship may keep following an earlier order while the player draws its
  new route. The route currently retains its recorded starting position. Choose
  an explicit moving-origin policy before changing that behavior.
- Cancelling a flight currently leaves its travel layout active. Decide whether
  interruption should retain it or select a stationary layout, including when
  another queued command takes over.
- Unsaved layouts are session-local to the open painter. Cross-session draft
  persistence and saving a named travel/arrival pair are not implemented.
- Fleets forbidden from deep space validate recorded points, but the complete
  interpolated curve is not validated against allowed regions. An accepted
  curve can encounter movement boundary clamping.
