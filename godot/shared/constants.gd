class_name GameConstants
extends RefCounted
## Single source of truth for the Godot rewrite.
## Numbers checked against shared/src/constants.ts and the live costs in
## server/src/game/World.ts (ADOPTION_CENTER_COST 250, GRAVITY_COST 300,
## ADVERTISING_COST 200, VAN_SPEED_COST 150, SHELTER_PET_UPKEEP 2,
## SHELTER_TOKENS_PER_ADOPTION 10, VAN_FIXED_RADIUS 30, MAX_MATCH_TICKS 40 min,
## BREEDER_GROWTH_TICKS 4500, BOSS_MODE_TIME_LIMIT_SECONDS 180).
##
## Declared in shared/src/constants.ts but not applied by the live tick:
## SHELTER_SPEED_LARGE, GROUNDED_ZONE_RATIO, SESSION_DURATION_MS,
## ADOPTION_MILESTONE_WIN, and the combat block. They are kept below so the
## port stays complete. Do not turn them into rules.

const TICK_RATE := 25
const TICK_SEC := 1.0 / 25.0
const MAP_WIDTH := 4800.0
const MAP_HEIGHT := 4800.0

const SHELTER_SPEED := 280.0
const SHELTER_BASE_RADIUS := 32.0
const SHELTER_RADIUS_PER_SIZE := 2.5
const RESCUE_RADIUS := 70.0
const PET_RADIUS := 16.0
const ADOPTION_ZONE_RADIUS := 140.0

const ADOPTION_TICKS_INTERVAL := 50
const ADOPTION_TICKS_INTERVAL_FAST := 20
const ADOPTION_FAST_PET_THRESHOLD := 10
const ADOPTION_TICKS_GROUNDED := 80
const GROWTH_PER_ADOPTION := 1
const INITIAL_SHELTER_SIZE := 1

# Present in shared/src/constants.ts. The running tick does not use these.
const SHELTER_SPEED_LARGE := 420.0
const SHELTER_LARGE_SIZE_THRESHOLD := 200
const GROUNDED_ZONE_RATIO := 2
const AUTO_JUMP_ADOPTIONS := 50
const SESSION_DURATION_MS := 5 * 60 * 1000
const MAX_PLAYERS_PER_SHARD := 100
const ADOPTION_MILESTONE_WIN := 150
const SATELLITE_ZONE_MILESTONE := 75

const MAX_FFA_PLAYERS := 8
const STRAY_SPAWN_TICKS := 25
const STRAY_SPAWN_COUNT := 3
const GROWTH_ORB_RADIUS := 18.0
const GROWTH_ORB_VALUE := 1
const SPEED_BOOST_DURATION_TICKS := 750
const SPEED_BOOST_MULTIPLIER := 1.5
const PICKUP_SPAWN_TICKS := 200
const SCARCITY_TRIGGER_TICKS := 30 * 25
const EVENT_MILESTONES: Array[int] = [50, 100, 200, 300]
const TOKENS_PER_ADOPTION := 5
const MAX_RT_PER_MATCH := 1000
const SHELTER_BUILD_COST := 250
const VAN_BASE_SIZE := 50.0
const VAN_MAX_CAPACITY := 50

# Live upgrade costs (World.ts, not shared/constants.ts).
const ADOPTION_CENTER_COST := 250
const GRAVITY_COST := 300
const ADVERTISING_COST := 200
const VAN_SPEED_COST := 150
const VAN_SPEED_MULT := 1.2
const UNDERDOG_SPEED_MULT := 1.1
const SHELTER_PET_UPKEEP := 2
const SHELTER_TOKENS_PER_ADOPTION := 10
const VAN_FIXED_RADIUS := 30.0
const VAN_LURE_BONUS_RADIUS := 50.0

const MAX_MATCH_TICKS := 40 * 60 * 25
const STRAY_LOSS_COUNT := 2000
const STRAY_WARNINGS: Array[int] = [400, 1000, 1700]

# Boss. The constants file assigns BOSS_MODE_TIME_LIMIT_SECONDS = 180 (the 5:00
# comment and the BossMode type comment of 7500 ticks are not what the tick uses).
# World.bossTimeLimitTicks() then multiplies by difficulty boss.timeMult.
const BOSS_MODE_TIME_LIMIT_SECONDS := 180
const BOSS_MODE_TIME_LIMIT_TICKS := 180 * 25
const BOSS_TYCOON_DWELL_TICKS := 10 * 25
const BOSS_TYCOON_SPEED := 8.0
const BOSS_TYCOON_DETECTION_RADIUS := 150.0
const BOSS_PETMALL_RADIUS := 400.0
const BOSS_MILL_RADIUS := 100.0
const BOSS_CAUGHT_PENALTY := 0.5
const BOSS_TYCOON_REBUILD_TICKS := 10 * 25

const BOSS_INGREDIENT_COSTS := {
	"bowl": 20,
	"water": 20,
	"carrot": 8,
	"apple": 5,
	"chicken": 15,
	"seeds": 5,
	"treat": 25,
}

const BOSS_MILL_PET_COUNTS := {0: 5, 1: 6, 2: 6, 3: 5, 4: 5}
const BOSS_MILL_NAMES := {
	0: "Horse Stable",
	1: "Cat Boutique",
	2: "Dog Depot",
	3: "Bird Barn",
	4: "Rabbit Hutch",
}
# Per-pet recipe. enterBossMode multiplies by pet count.
const BOSS_MILL_RECIPES := {
	0: {"bowl": 1, "water": 2, "carrot": 2, "apple": 1},
	1: {"bowl": 1, "water": 2, "chicken": 2, "treat": 1},
	2: {"bowl": 1, "water": 2, "chicken": 2, "treat": 1},
	3: {"bowl": 1, "water": 1, "seeds": 2, "carrot": 1},
	4: {"bowl": 1, "water": 2, "carrot": 2, "apple": 1},
}
const BOSS_REWARDS := {
	"full_clear_kp": 1,
	"full_clear_rt": 100,
	"partial_clear_rt": 50,
	"minimal_clear_rt": 25,
	"speed_bonus_rt": 20,
}

const SEASON_SPEED := {"winter": 0.82, "spring": 0.93, "summer": 1.0, "fall": 0.93}
const SPRING_VEGETATION_SPEED := 0.7
const FALL_WIND_CYCLE_TICKS := 50
const FALL_WIND_MIN := 0.8
const FALL_WIND_MAX := 1.2

const INPUT_LEFT := 1
const INPUT_RIGHT := 2
const INPUT_UP := 4
const INPUT_DOWN := 8

const PICKUP_GROWTH := 0
const PICKUP_SPEED := 1
const PICKUP_PORT := 2
const PICKUP_BREEDER := 3
const PICKUP_SHELTER_PORT := 4

const PET_CAT := 0
const PET_DOG := 1
const PET_BIRD := 2
const PET_RABBIT := 3
const PET_SPECIAL := 4

const CAMERA_SMOOTH := 0.22
const JOYSTICK_DEADZONE := 28.0
const JOYSTICK_RADIUS := 60.0
const NET_PORT := 7777
## TCP port for WebSocketMultiplayerPeer. Public clients use wss on NET_WS_PATH.
const NET_WS_PATH := "/ws-godot"

# Breeder timing from World.ts statics.
const BREEDER_WAVE_MIN_TICKS := 1125
const BREEDER_WAVE_MAX_TICKS := 1875
const BREEDER_FIRST_WAVE_DELAY_TICKS := 250
const BREEDER_GROWTH_TICKS := 4500
const BREEDER_GROWTH_RADIUS := 80.0
const BREEDER_SHELTER_LEVEL := 4
const MAX_BREEDER_LEVEL := 20
const INITIAL_SPAWN_PERIOD_TICKS := 25 * 60 * 5
const BREEDER_SHELTER_SPAWN_INTERVAL := 125
const BREEDER_STRAY_SPEED := 3.5
const BREEDER_NO_STRAY_RADIUS := 100.0
const BREEDER_STRAY_MIN_SPAWN_DIST := 200.0
const MAX_BREEDER_SHELTERS := 3
const MIN_MILL_MILL_DISTANCE := 450.0
const MIN_MILL_EVENT_DISTANCE := 550.0
const WILD_STRAY_WANDER_CAP := 500

# Client feeding minigame (client/src/main.ts). Server deducts these on breederUseFood.
const FOOD_COSTS := {
	"apple": 5,
	"carrot": 8,
	"chicken": 15,
	"seeds": 5,
	"water": 20,
	"bowl": 20,
}

const BOT_NAMES: Array[String] = [
	"Whiskers", "Buddy", "Shadow", "Luna", "Milo", "Daisy", "Rocky", "Bella",
	"Gizmo", "Coco", "Ziggy", "Pepper", "Biscuit", "Noodle", "Patches", "Mocha",
	"Waffles", "Sprout", "Pickle", "Muffin", "Clover", "Pebbles", "Taco", "Oreo",
	"Nugget", "Maple", "Bandit", "Boots", "Chip", "Jellybean", "Snickers", "Rascal",
	"Bubbles", "Truffle", "Barkley", "Domino", "Pudding", "Sage", "Scooter", "Mittens",
]


static func get_current_season() -> String:
	# Time.get_datetime_dict_from_system month is 1-12. TS getUTCMonth is 0-11.
	# winter: Dec, Jan, Feb. spring: Mar-May. summer: Jun-Aug. fall: Sep-Nov.
	var month: int = int(Time.get_datetime_dict_from_system(true).month)
	if month == 12 or month <= 2:
		return "winter"
	if month <= 5:
		return "spring"
	if month <= 8:
		return "summer"
	return "fall"


static func season_label() -> String:
	var d: Dictionary = Time.get_datetime_dict_from_system(true)
	var season := get_current_season()
	var year: int = int(d.year)
	if int(d.month) == 12:
		year += 1
	return "%d-%s%s" % [year, season.substr(0, 1).to_upper(), season.substr(1)]


static func is_in_vegetation_patch(x: float, y: float) -> bool:
	# Exact copy of shared/src/constants.ts isInVegetationPatch.
	var scale := 300.0
	var val := sin(x / scale * 1.7 + 0.3) * cos(y / scale * 2.3 + 0.7) * sin((x + y) / scale * 0.9)
	return val > 0.25


static func get_wind_multiplier(tick: int) -> float:
	var cycle := int(floor(float(tick) / float(FALL_WIND_CYCLE_TICKS)))
	var hashv: float = sin(float(cycle) * 12.9898 + 78.233) * 43758.5453
	var t: float = hashv - floor(hashv)
	return FALL_WIND_MIN + t * (FALL_WIND_MAX - FALL_WIND_MIN)


static func normalize_difficulty(value: String) -> String:
	if value == "easy" or value == "medium" or value == "hard":
		return value
	return "medium"


static func difficulty_config(name: String) -> Dictionary:
	# shared/src/constants.ts DIFFICULTY_CONFIG
	match normalize_difficulty(name):
		"easy":
			return {
				"camps_per_wave": [1, 2],
				"wave_interval_mult": 1.5,
				"first_wave_delay_mult": 2.0,
				"growth_ticks_mult": 1.8,
				"level_advance_every_waves": 3,
				"boss": {
					"time_mult": 1.4,
					"tycoon_speed_mult": 0.7,
					"detection_mult": 0.7,
					"ingredient_cost_mult": 0.6,
					"pet_count_mult": 0.7,
					"rebuild_mult": 1.6,
				},
				"bot": {
					"hesitation": [0.02, 0.05],
					"targeting": [0.25, 0.55],
					"rt_skew": 3.0,
					"shelter_prob": 0.55,
					"boss_prob": 0.25,
					"boost_level": 0.2,
					"hunt_camps": true,
				},
			}
		"hard":
			return {
				"camps_per_wave": [3, 4],
				"wave_interval_mult": 0.7,
				"first_wave_delay_mult": 0.6,
				"growth_ticks_mult": 0.7,
				"level_advance_every_waves": 1,
				"boss": {
					"time_mult": 0.8,
					"tycoon_speed_mult": 1.3,
					"detection_mult": 1.25,
					"ingredient_cost_mult": 1.25,
					"pet_count_mult": 1.2,
					"rebuild_mult": 0.7,
				},
				"bot": {
					"hesitation": [0.0, 0.008],
					"targeting": [0.9, 0.98],
					"rt_skew": 1.0,
					"shelter_prob": 1.0,
					"boss_prob": 1.0,
					"boost_level": 1.0,
					"hunt_camps": true,
				},
			}
		_:
			return {
				"camps_per_wave": [2, 3],
				"wave_interval_mult": 1.0,
				"first_wave_delay_mult": 1.0,
				"growth_ticks_mult": 1.0,
				"level_advance_every_waves": 2,
				"boss": {
					"time_mult": 1.0,
					"tycoon_speed_mult": 1.0,
					"detection_mult": 1.0,
					"ingredient_cost_mult": 1.0,
					"pet_count_mult": 1.0,
					"rebuild_mult": 1.0,
				},
				"bot": {
					"hesitation": [0.008, 0.03],
					"targeting": [0.5, 0.8],
					"rt_skew": 2.0,
					"shelter_prob": 0.7,
					"boss_prob": 0.5,
					"boost_level": 0.5,
					"hunt_camps": true,
				},
			}


static func shelter_tier(size: float) -> int:
	if size < 75:
		return 1
	if size < 150:
		return 2
	if size < 250:
		return 3
	if size < 500:
		return 4
	return 5


static func shelter_visual_radius(size: float) -> float:
	return SHELTER_BASE_RADIUS + min(size, 1000.0) * SHELTER_RADIUS_PER_SIZE


static func shelter_max_pets(player_size: float) -> int:
	return maxi(25, int(floor(player_size)))


static func random_pet_type() -> int:
	var roll := randf()
	if roll < 0.35:
		return PET_CAT
	if roll < 0.70:
		return PET_DOG
	if roll < 0.85:
		return PET_BIRD
	return PET_RABBIT
