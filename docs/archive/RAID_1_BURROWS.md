# Stage 1: the new burrows exist (they do not raid yet)

Read: scripts/caves.gd (`raid_source`, `_find_northern_source`), scripts/land_gen.gd, scripts/map_growth.gd, scripts/minimap.gd, scripts/save_game.gd.

- Each land growth adds one raid burrow on the newly added land, at most 5. Sides in order: east, south, west, north-east, south-west. If a side has no legal spot, use another.
- Legal spot: new land only, same keep clearance as the North Burrow, not on the player's land, buildings, camps or cave leashes, and with a walkable route to the Keep.
- They look like the North Burrow, appear on the minimap, cannot be cleared and do not count toward growth.
- They survive save and load. A save that already grew but has none gets them on load. A save that never grew behaves exactly as before.
- Raids still come only from the North Burrow in this stage.

Done when: a new test covers one burrow per growth, legal and reachable spots on several maps, and save/load including an older grown save; every tests/test_*.gd suite passes; you took a screenshot of a grown map with at least two burrows and looked at it.
