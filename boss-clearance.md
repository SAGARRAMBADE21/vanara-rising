# Boss recheck · 80255bc

**Ready to merge.** I found no remaining blockers in the changes since 47aae89. The reviewed commit includes origin/main ba79b13.

- Vali stayed in phase 1 at 231 HP and entered phase 2 at 230.9995. One hit of 369.6 left him fighting at 50.4. A further 0.001, or 369.6005 from full health, made him yield at 50.4. Parried, blocked and zero-damage hits did not trigger yield.
- After 369.595 damage I sent 60,000 hits of 0.001. Health never fell below 50.4, 59,995 hits were ignored, and one vali_arrow preceded one out_of_fight. There was no defeat or shard.
- Removing the visible player with either free() or queue_free() produced no script errors. Vikataksha cancelled the throw for a missing, hidden or distant player. After restoring the target or removing cover, the next boulder hit for 24 damage in all four cases. Defeat immediately released target hold.

**Non-blocking rounding detail.** In `game/actors/enemies/enemy_combatant.gd:18–24`, 369.595 damage leaves 0.00499999999997414 of room in floating-point arithmetic. A subsequent 0.005 therefore triggers yield, even though those decimal amounts sum to 369.6. The strict comparison matches actual stored health and preserves the floor. I would keep it unless the game adopts fixed-precision damage.

**Test scope.** Godot 4.8 headless at 60 fps. The Vali, Vikataksha and reset scripts passed 135, 45 and 254 checks. I also ran the prior reproductions with the real spawner, additional boundary probes and 51 independent stress and recovery checks. Jolt reported a job-capacity warning during two runs. Both completed. No full-suite rerun or changes to author files.
