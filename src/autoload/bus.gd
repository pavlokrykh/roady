extends Node
## Global signal bus. Everything cross-system goes through here so systems
## never need hard references to each other.

# --- Car / parts ---
signal part_installed(car: Node, part: Node)            # part bolted into a slot
signal part_removed(car: Node, part: Node)              # part taken out by player
signal part_torn_off(car: Node, part: Node)             # part ripped off by a crash
signal part_broke(car: Node, part_id: String)           # condition hit zero while installed
signal car_crashed(car: Node, impulse: float, pos: Vector3)
signal car_started(car: Node)
signal car_stalled(car: Node, reason: String)
signal car_horn(car: Node)

# --- Player ---
signal player_entered_car(car: Node)
signal player_exited_car(car: Node)
signal player_died(cause: String)
signal player_slept()
signal item_consumed(item_id: String)
signal hands_changed(item: Node)                        # what the player is carrying (null = empty)
signal pockets_changed()

# --- World / flow ---
signal run_started()
signal distance_milestone(meters: int)                  # every 1000 m
signal hour_changed(hour: float)                        # 0..24, fractional
signal ufo_sighted()
signal toast(text: String)                              # one-liner message for the HUD
