extends RefCounted
## One optional acquisition candidate reads equipped specialization and paid growth.
## Does not redefine mastery/main_round or copy paid growth into factory stock.
const VERSION:=1
static var legacy_for_qa:=false
const PART_FAMILIES={
	"coil":["bore"],"igniter":["bore"],"tag_burning_mult":["bore"],"inferno":["bore","spread"],
	"rammer":["disrupt","push"],"momentum":["disrupt","push"],"tag_control_mult":["disrupt","push"],
	"capacitor":["arc"],"arc_splitter":["arc"],"duplex":["precise"],"resonator":["precise"],
	"tally":["precise"],"lens":["pierce","bypass"]
}

static func eligible(run:Dictionary,state:Dictionary)->bool:
	return int(run.get("map_version",0))>=6 and int(state.get("ammo_supply_version",0))==1 \
		and int(state.get("parts_version",0))==1 and int(state.get("weapon_magazine_version",0))==1

static func weights(state:Dictionary,ammo)->Dictionary:
	var result:Dictionary={}
	for part in ammo.equipped_parts(state):
		for family in PART_FAMILIES.get(part,[]):
			result[family]=int(result.get(family,0))+3+mini(2,ammo.PartsV3.stars(state,part))
	for id in state.get("deck",[]):
		var level:int=ammo.Growth.level(id,ammo.AMMO)
		if level<=0:continue
		var family:String=ammo.source_id(id)
		result[family]=int(result.get(family,0))+2*level
	# Repeated growth in one family must not erase the other active connections.
	for family in result:
		var value:int=mini(9,int(result[family]))
		if family in ["disrupt","push","cool","shatter","charge","charge_hot","charge_heat","spread","detonate"]:
			var count:int=state.get("deck",[]).filter(func(id):return ammo.source_id(id)==family).size()
			if count>=2:value=1
			elif count==1:value=maxi(1,ceili(value*0.5))
		result[family]=value
	return result

static func candidate(run:Dictionary,state:Dictionary,node:Dictionary,pool:Array,ammo,salt:int=0)->String:
	if legacy_for_qa or not eligible(run,state):return ""
	var ranked:Dictionary=weights(state,ammo)
	var choices:Array=ranked.keys().filter(func(id):return pool.has(id) and ammo.AMMO.has(id))
	choices.sort()
	if choices.is_empty():return ""
	var rng:=RandomNumberGenerator.new()
	rng.seed=absi(int(run.get("seed",0))+int(node.get("id",0))*7919+int(run.get("shop_revision",0))*37+salt)
	# Keep ordinary discovery opportunities. No family is guaranteed at each visit.
	if rng.randi_range(0,2)==0:return ""
	var total:=0
	for family in choices:total+=int(ranked[family])
	var ticket:int=rng.randi_range(1,total)
	for family in choices:
		ticket-=int(ranked[family])
		if ticket<=0:return str(family)
	return ""

static func reward_options(run:Dictionary,state:Dictionary,node:Dictionary,pool:Array,options:Array,ammo)->Array:
	var family:String=candidate(run,state,node,pool,ammo,6113)
	if family.is_empty() or options.any(func(existing):return ammo.source_id(existing)==family):return options
	var id:String=cartridge(family,state,ammo)
	if id.is_empty():return options
	var result:Array=options.duplicate()
	if result.size()>=3:result[2]=id
	else:result.append(id)
	return result

static func shop_offer(run:Dictionary,state:Dictionary,node:Dictionary,pool:Array,ammo)->Dictionary:
	if int(run.get("region",0))==0:return {}
	var family:String=candidate(run,state,node,pool,ammo,8731)
	if family.is_empty():return {}
	var id:String=cartridge(family,state,ammo)
	if id.is_empty():return {}
	# Use a legal base catalog cartridge. Paid per-copy growth stays on owned ammo.
	return {"id":id,"type":"ammo","sold":false,"build_supply_version":VERSION,"build_family":family}

static func cartridge(family:String,state:Dictionary,ammo)->String:
	if family!="basic":return family
	var best:=""
	for owned in state.get("deck",[]):
		if ammo.source_id(owned)!="basic":continue
		var id:String=ammo.Supply.profile(owned,state,ammo.AMMO)
		if id=="basic":continue
		if best.is_empty() or int(ammo.AMMO[id].dmg)>int(ammo.AMMO[best].dmg):best=id
	return best

static func slot(offers:Array)->int:
	# Preserve the explicit threat counter/bundle and at least one part discovery.
	for i in range(offers.size()):
		var offer:Dictionary=offers[i]
		if offer.type=="ammo" and not offer.has("response_stock_version") and not offer.has("rounds"):return i
	if offers.size()<3:return offers.size()
	var parts:Array=[]
	for i in range(offers.size()):
		if offers[i].type=="part":parts.append(i)
	if parts.size()>1:return parts.back()
	if offers.any(func(offer):return offer.type=="ammo" and offer.has("response_stock_version")):
		for i in range(offers.size()):
			if offers[i].type=="ammo" and offers[i].has("rounds") and not offers[i].has("response_stock_version"):return i
	return -1

static func tagged(offer:Dictionary)->bool:return offer.has("build_supply_version")

static func valid(run:Dictionary,offer:Dictionary,ammo)->bool:
	# Pending stock remains valid after unequipping/reinvesting. Restore validates
	# the saved campaign, not this instance's pre-restore combat model.
	if int(run.get("map_version",0))<6 or int(run.get("ammo_growth_version",0))!=1 or int(run.get("region",0))==0:return false
	var version:Variant=offer.get("build_supply_version")
	if not (version is int or version is float) or version!=VERSION:return false
	var family:Variant=offer.get("build_family")
	if not family is String or offer.get("type")!="ammo" or not ammo.AMMO.has(offer.get("id","")):return false
	if offer.id=="basic" or ammo.source_id(offer.id)!=family or ammo.is_temporary(offer.id):return false
	if ammo.Growth.level(offer.id,ammo.AMMO)!=0:return false
	for forbidden in ["intro_discount","upgrade","rounds","replace_basics","response_stock_version"]:
		if offer.has(forbidden):return false
	return true
