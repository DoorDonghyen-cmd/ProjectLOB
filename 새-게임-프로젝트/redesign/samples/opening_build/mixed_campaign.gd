extends "res://redesign/live_campaign.gd"
## Playable comparison only. Launch from the opening build preview.

const STARTING_DECK := Model.MagazineBuild.MIXED_START_DECK
const SPECIALISTS := ["lens", "coil", "capacitor"]
const PART_PRICE := 18

func start(gun: String, seed_value: int, difficulty: int = 0, loadout: String = "balanced", map_version: int = Content.RouteMap.VERSION, outfit: String = "work", magazine_mode: bool = false) -> void:
	super.start(gun, seed_value, difficulty, loadout, map_version, outfit, magazine_mode)
	model.s.deck = STARTING_DECK.duplicate()
	model.s.mixed_opening_trial = true

func reward(choice: String, remove_id: String = "") -> bool:
	if not super.reward(choice, remove_id): return false
	# The starting deck takes the place of the first themed ammunition package.
	if opening_supply_ready(): opening = Opening.COMPLETE
	return true

func open_field_shop() -> bool:
	if not super.open_field_shop(): return false
	if early_terminal_open:
		var index := posmod(int(s.seed), SPECIALISTS.size())
		var candidates := [SPECIALISTS[index], SPECIALISTS[(index + 1) % SPECIALISTS.size()], "magazine_tail"]
		s.offers = candidates.map(func(id): return {"id": id, "type": "part", "price": PART_PRICE, "sold": false})
	return true

func field_shop_purchased() -> bool:
	if early_terminal_open: return s.offers.any(func(offer): return offer.sold)
	return super.field_shop_purchased()
