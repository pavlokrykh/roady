extends RefCounted
## Shared loot tables + spawners for roadside structures.
## Everything weighted, everything via the passed-in rng so world placement
## stays reproducible. Parts use inverse PartsDB rarity (high rarity number
## = rare find), body panels get a random paint job so loot looks scavenged.

const SNACKS := {
	"jerky": 3.0,
	"soda_can": 3.0,
	"canned_food": 1.6,
	"water_bottle": 1.4,
}

const PANTRY := {
	"canned_food": 3.0,
	"water_bottle": 2.6,
	"soda_can": 1.4,
	"jerky": 1.4,
	"bandage": 1.2,
}

const SUPPLY := {
	"water_bottle": 2.4,
	"canned_food": 2.2,
	"jerky": 1.6,
	"soda_can": 1.6,
	"bandage": 1.0,
	"oil_can": 1.0,
	"coolant_jug": 0.7,
	"jerry_can": 0.6,
}

const GARAGE_FLUIDS := {
	"oil_can": 3.0,
	"coolant_jug": 2.0,
	"jerry_can": 1.2,
}


## Weighted pick from a {id: weight} table (Dictionary order is stable).
static func pick(rng: RandomNumberGenerator, table: Dictionary) -> String:
	var total := 0.0
	for id in table:
		total += table[id]
	var roll := rng.randf() * total
	for id in table:
		roll -= table[id]
		if roll <= 0.0:
			return id
	return table.keys()[0]


## Spawn one Item as a child of `parent` (local position). Fluid containers
## arrive partly used — a brand-new full jerry can is a lucky day.
static func spawn_item(parent: Node, id: String, pos: Vector3,
		rng: RandomNumberGenerator) -> Item:
	var fluid := -1.0
	match id:
		"jerry_can":
			fluid = rng.randf_range(1.0, 8.0) if rng.randf() < 0.65 else 0.0
		"oil_can":
			fluid = rng.randf_range(0.5, 2.0)
		"coolant_jug":
			fluid = rng.randf_range(0.8, 4.0)
	var it := Item.create(id, fluid)
	parent.add_child(it)
	it.position = pos
	it.rotation.y = rng.randf_range(0.0, TAU)
	return it


static func spawn_from(parent: Node, table: Dictionary, pos: Vector3,
		rng: RandomNumberGenerator) -> Item:
	return spawn_item(parent, pick(rng, table), pos, rng)


## Scatter `count` table picks loosely around `center` (y kept from center).
static func scatter(parent: Node, table: Dictionary, center: Vector3,
		radius: float, count: int, rng: RandomNumberGenerator) -> void:
	for i in range(count):
		var ang := rng.randf_range(0.0, TAU)
		var d := rng.randf_range(radius * 0.25, radius)
		spawn_from(parent, table, center + Vector3(cos(ang) * d, 0.0, sin(ang) * d), rng)


## Rarity-weighted random part id: common consumables show up often,
## whole engines are the jackpot.
static func random_part_id(rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for id in PartsDB.DEFS:
		total += 1.0 / float(PartsDB.DEFS[id].get("rarity", 1.0))
	var roll := rng.randf() * total
	for id in PartsDB.DEFS:
		roll -= 1.0 / float(PartsDB.DEFS[id].get("rarity", 1.0))
		if roll <= 0.0:
			return id
	return "air_filter"


## Spawn one CarPart child of `parent`. Empty id = rarity-weighted random.
static func spawn_part(parent: Node, pos: Vector3, rng: RandomNumberGenerator,
		cond_min := 30.0, cond_max := 95.0, id := "") -> CarPart:
	if id == "":
		id = random_part_id(rng)
	var fluid := -1.0
	match id:
		"battery":
			fluid = rng.randf_range(5.0, 80.0)
		"fuel_tank":
			fluid = rng.randf_range(0.0, 10.0)
		"engine":
			fluid = rng.randf_range(0.0, 3.2)
		"radiator":
			fluid = rng.randf_range(0.0, 4.0)
	var paint: Color = Palette.CAR_COLORS[rng.randi_range(0, Palette.CAR_COLORS.size() - 1)]
	var part := CarPart.create(id, rng.randf_range(cond_min, cond_max), fluid, paint)
	parent.add_child(part)
	part.position = pos
	part.rotation.y = rng.randf_range(0.0, TAU)
	return part
