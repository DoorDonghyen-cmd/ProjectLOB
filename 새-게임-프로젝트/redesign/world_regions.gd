@tool
extends RefCounted
## IDs are save identities, not display order. Original five IDs never move.
const VERSION := 6
const LEGACY := [0, 1, 2, 3, 4]
const ORDER := [0, 1, 5, 2, 3, 4]
const LENGTHS := [7, 7, 7, 7, 10, 7]
const NAMES := ["판자촌 거주구", "축열 주조장", "우수 정원", "귀족 거주구", "중앙 통제구", "주거 통제구"]

static func order(version: int) -> Array:
	return ORDER if version >= VERSION else LEGACY

static func ordinal(region: int, version: int) -> int:
	return order(version).find(region)

static func next(region: int, version: int) -> int:
	var path := order(version)
	var at := path.find(region)
	return int(path[at + 1]) if at >= 0 and at + 1 < path.size() else -1

static func tier(region: int) -> int:
	# The recovered patrol is a middle-game threat, never a seventh-region tier.
	return 2 if region == 5 else clampi(region, 0, 4)
