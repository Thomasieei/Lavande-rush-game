# ETERNAL — Animation system

## Direction
One playable character family: Quaternius Characters Fantasy Races. UAL1 and UAL2 are the default motion sources. Alternate rigs, including KinemIQ, are quarantined until retargeted and visually tested. No KayKit. No animals from quarantine.

## Required coverage (targets, not claims of existing clips)
- Locomotion: idle variations, walk/jog/sprint, strafe/backpedal, turns, start/stop, crouch, swim, jump/land.
- Traversal: vault, climb, ledge transitions, falls, stairs, slopes.
- RPG combat: melee weapon types, bow, magic, guard/parry/dodge, hit reactions, knockdown/recovery, equip/unequip, death.
- Life: sit/stand, sleep/wake, eat/drink, carry, lift, conversation, greeting, fear/joy/anger, gestures.
- Work: smithing, farming, chopping, mining, fishing, construction, shop counter, hauling, cleaning.
- Mounts: mount/dismount, rider gait synchronization; deferred until approved mount models and rigs exist.

## Runtime architecture
Use Godot SkeletonProfileHumanoid and a verified BoneMap per character rig. Shared AnimationLibrary, one AnimationTree per nearby actor, locomotion BlendSpace2D, state machine, upper-body filters where appropriate. In-place clips for CharacterBody3D/navigation; only deliberate actions use root motion with collision checks. Speed-match gait to navigation velocity, preserve contact, add foot IK selectively, and prohibit sliding on stops and turns. Clip names and loop settings must be audited from clip_catalog.json, not inferred from pack names.

Mobile: full animation on close actors, reduced update cadence for distant actors, suspend offscreen animation; simulate distant PNJs with logical states, not skeleton evaluation. Profile on target Android: target 30 FPS minimum and test 60 FPS where possible; no performance claim until measured.

## Quality gate
Test each clip on actual character: skeleton mapping, hand/foot position, prop sockets, timing, loops, transitions, root drift, collision, visible deformation, and Android frame time. Reject poor clips. Alternate sources must fill a documented gap; no duplicates counted as unique animations. Keep root-motion and in-place variants distinct in inventory but not unique-motion counts.
