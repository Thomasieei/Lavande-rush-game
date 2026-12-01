# Original environment materials and NPC simulation prototype
The four new shaders are original project code, without external assets. They are draft source and have not yet been compiled in Godot or profiled on Android.
- water_mobile.gdshader: opaque water with small waves and view-angle tint; use a subdivided horizontal plane. No depth foam, true reflection, or refraction.
- terrain_mobile.gdshader: procedural grass/soil/rock tint based on position and slope; not a terrain mesh generator.
- foliage_wind.gdshader: height-weighted wind for foliage; assign the correct albedo texture and calibrate bend height/strength for each mesh. Do not apply to rigid trunks without review.
- portal_mobile.gdshader: additive animated ring on a UV-mapped quad; disable when distant; avoid stacking transparent quads.
Use a ShaderMaterial per effect; evaluate on the Godot mobile/compatibility renderers and actual Android target. No performance guarantee.
## NPC simulation
simulation/world_sim.py is a standalone deterministic Python reference prototype: NPC IDs, occupations, hunger, fatigue, simple daily schedule, production, stock limits, event history and JSON snapshots. Run cd simulation && python3 -m unittest -v && python3 world_sim.py. It is not a deployed server, real-time pathfinding, dialogue AI or complete economy. A future adapter must persist and synchronize state and map last_location to approved world points; clients must not author authoritative stock. No LLM required for these hourly updates. Events are a bounded demo log, not full historical storage.
## Characters
Universal Base Characters candidate has two rigged bodies and eight head accessories from CC0 Godot exports. All external glTF dependencies verified after repairing two normal-map filename aliases. Keep quarantine until outfit fit, facial appearance, retargeting and performance are tested. Do not mix with Fantasy Races (different body proportions; QAL source assets not in public repository). Decide one family after review.
