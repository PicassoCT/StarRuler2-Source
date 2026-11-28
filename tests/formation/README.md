# Formation and flight regression tests

Run from the repository root with Python 3, Make, and a C++ compiler installed:

```sh
python3 tests/formation/run.py
```

The harness builds the AngelScript runtime and array, string, and math add-ons
already bundled with the game. It compiles and executes the current production
`scripts/shared/formation_paint.as`, `scripts/shared/flight_path.as`,
`scripts/gui/formation_presets.as`, and
`scripts/server/orders/PaintedFlightOrder.as` without rewriting their logic.
Vector and quaternion operations use the game's C++
headers. A minimal JSON binding adapter uses the game's bundled RapidJSON with
the same tree/node lifetime model. `Design` is a small script stub used only to
satisfy the unrelated design-name helper. The harness resolves project module
imports by combining the source sections; all function bodies and the bundled
runtime's `tidy` class extension remain unchanged. Preset file reads,
writes, and listing use an isolated in-memory fixture with injectable write
failures, so no game profile files are created or changed.

Tests cover paint encoding and invalid inputs, type limits, connected volumes,
preservation of explicitly painted cells, bent plane axes, curve endpoints and
tangent continuity, recording capacity, JSON round trips, malformed network
data, transactional decoding, duplicate samples, and heading rotations through
all six cardinal directions and near the poles. Order tests execute the actual
tick, destination, and save/load methods against explicit movement and typed
save-field doubles, checking phase transitions and corrupt saved state.
Preset tests exercise UTF-8 and safe filename encoding, canonical listing,
alternating revisions, recovery from
interrupted writes, write failure reporting, and revision overflow.

This is an executable core regression suite. It does not claim to test the
rendered GUI, native camera input, fleet movement integration, the binary save
file format, native filesystem access, or multiplayer transport. Those require
the full game and separate smoke tests.
Build products stay under the ignored `.build` directory.
