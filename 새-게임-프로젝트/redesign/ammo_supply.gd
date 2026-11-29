extends RefCounted
## An owned cartridge's workshop growth is not a factory-stock specification.
## Explicit fixed grown stock is separate; already rolled offers stay untouched.
const VERSION := 1
static var legacy_for_qa := false

static func enabled(state: Dictionary) -> bool:
	return int(state.get("ammo_supply_version",0))==VERSION

static func profile(id: String, state: Dictionary, specs: Dictionary) -> String:
	if not enabled(state): return id
	return str(specs.get(id,{}).get("growth_base",id))

static func valid(state: Dictionary) -> bool:
	var version: Variant=state.get("ammo_supply_version",0)
	if not (version is int or version is float) or version!=int(version) or version<0 or version>VERSION: return false
	return version==0 or (int(state.get("ammo_growth_version",0))==1 and int(state.get("parts_version",0))==1 and int(state.get("weapon_magazine_version",0))==1 and int(state.get("focus_build_version",0))==1)
