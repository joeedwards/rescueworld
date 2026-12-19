class_name GameTypes
extends RefCounted
## Entity shapes from shared/src/types.ts.
## Numeric ids and tuning live on GameConstants (res://shared/constants.gd).
## The Godot sim stores these as Dictionaries, not as custom resources.

# Match mode strings used by World.setMatchMode.
const MODE_SOLO := "solo"
const MODE_FFA := "ffa"
const MODE_TEAMS := "teams"

const TEAM_RED := "red"
const TEAM_BLUE := "blue"

const DIFFICULTY_EASY := "easy"
const DIFFICULTY_MEDIUM := "medium"
const DIFFICULTY_HARD := "hard"

const SEASON_WINTER := "winter"
const SEASON_SPRING := "spring"
const SEASON_SUMMER := "summer"
const SEASON_FALL := "fall"

# Adoption event type strings from AdoptionEvent.type.
const EVENT_TYPES: Array[String] = ["school_fair", "farmers_market", "petco_weekend", "stadium_night"]

# Boss ingredient keys. Costs are GameConstants.BOSS_INGREDIENT_COSTS
# and, for the camp minigame, GameConstants.FOOD_COSTS (no "treat" there).
const BOSS_INGREDIENTS: Array[String] = ["bowl", "water", "carrot", "apple", "chicken", "seeds", "treat"]

## Player dictionary fields the snapshot and sim share:
## id, display_name, x, y, vx, vy, size, total_adoptions, pets_inside (Array of pet ids),
## speed_boost_until, input_seq, last_input_flags.
## Money, teams, ports, and upgrades are stored beside the player in the world,
## matching server/src/game/World.ts (not all of them live on PlayerState).

## Pet dictionary: id, x, y, vx, vy, inside_shelter_id ("" when outdoor), pet_type.

## Shelter dictionary: id, owner_id, x, y, has_adoption_center, has_gravity,
## has_advertising, pets_inside, size, total_adoptions, tier.
## has_advertising is stored. The live tick never reads it.

## Pickup dictionary: id, x, y, type, level (breeders only).

## Boss mill dictionary: id, pet_type, pet_count, recipe, purchased, completed, x, y.
