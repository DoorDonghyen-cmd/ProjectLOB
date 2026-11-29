extends SceneTree
const Live = preload("res://redesign/live_campaign.gd")
var checks := 0
var failures: Array = []
func _initialize() -> void: run.call_deferred()
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr(label)
func run() -> void:
	if not OS.get_user_data_dir().replace("\\", "/").contains("/qa_runtime/faction_campaign_20261120/"): quit(2); return
	var output := OS.get_environment("QA_OUTPUT_DIR")
	# Unedited semantic snapshot of the naturally earned deadbolt/43 shop.
	var source := ProjectSettings.globalize_path("res://tests/fixtures/faction_patrol_shop.json")
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source))
	var c := Live.new()
	check(c.restore(source), "real patrol shop save restores")
	if not failures.is_empty(): quit(1); return
	check(c.region_number()==3 and c.s.phase=="shop", "same third-region shop")
	check(c.s.credits==original.campaign.credits and c.model.s.deck==original.combat.deck, "wallet and deck preserved before purchase")
	check(c.s.offers==original.campaign.offers, "stock and unsold flags preserved")
	var bundle: Dictionary = c.s.offers[2].duplicate(true)
	var before: int = c.s.credits
	var removed: Array = c.shop_bundle_sources(bundle)
	check(removed.size()==2 and c.buy(2), "buy actual stocked bundle")
	check(before-int(c.s.credits)==int(bundle.price), "debit advertised bundle price")
	var expected: Array = original.combat.deck.duplicate()
	for i in range(removed.size()): expected[expected.find(removed[i])]=bundle.rounds[i]
	check(c.model.s.deck==expected and c.s.offers[2].sold, "exact two replacements and sale flag")
	var path := output.path_join("purchased.json")
	check(c.save(path)==OK, "save purchased stock")
	var copy := Live.new()
	check(copy.restore(path), "purchased bundle restores")
	check(copy.s.credits==c.s.credits and copy.model.s.deck==c.model.s.deck and copy.s.offers==c.s.offers, "purchase survives restart without another debit")
	check(not copy.buy(2), "cannot buy sold bundle twice")
	check(copy.leave(), "leave restored shop")
	check(copy.save(output.path_join("left.json"))==OK and Live.new().restore(output.path_join("left.json")), "post-shop save restores")
	for change in ["price", "rounds", "replace_basics", "id"]:
		var data: Dictionary = original.duplicate(true)
		var offer: Dictionary = data.campaign.offers[2]
		match change:
			"price": offer.price=1
			"rounds": offer.rounds=["basic", "basic"]
			"replace_basics": offer.replace_basics=1
			"id": offer.id="arc"
		check(not Live.new().restore_state(data), "still rejects invalid bundle " + change)
	var data: Dictionary = original.duplicate(true)
	data.campaign.map_version=5
	check(not Live.new().restore_state(data), "old maps do not gain raw region5")
	FileAccess.open(output.path_join("checks.json"), FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"source":source},"  "))
	print("FACTION SHOP RESTORE checks=",checks," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
