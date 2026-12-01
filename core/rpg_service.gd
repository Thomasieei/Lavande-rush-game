extends Node
## État RPG persistant du joueur : niveau, expérience, monnaie, inventaire, équipement,
## compétences apprises, registre des récompenses déjà attribuées.
## Toutes les modifications passent par des transactions vérifiées ici (jamais par l'UI ou
## l'IA directement) : pas de duplication, pas de récompense attribuée deux fois, ventes et
## achats cohérents. Les données vivent dans SaveService.data (clé « player » et « rpg »).
## Ce découpage (règles ici, entrées ailleurs) prépare une autorité serveur à l'étape 7.

const SLOTS := ["weapon", "offhand", "accessory"]

var progression: Dictionary = {}
var _p: Dictionary = {}     # SaveService.data.player
var _r: Dictionary = {}     # SaveService.data.rpg
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	progression = JSON.parse_string(FileAccess.get_file_as_string("res://data/progression.json"))
	EventBus.game_started.connect(func(_s, _n): bind_save())

## Rattache le service à la partie active (nouvelle ou chargée). Idempotent.
func bind_save() -> void:
	if not SaveService.has_active_game():
		return
	var d: Dictionary = SaveService.data
	_p = d.player
	if not d.has("rpg") or not d.rpg is Dictionary:
		d.rpg = {}
	_r = d.rpg
	for k in ["ledger", "skills", "quests", "flags", "kills", "shop_stock"]:
		if not _r.has(k) or not _r[k] is Dictionary:
			_r[k] = {}
	if not _p.has("gear") or not _p.gear is Dictionary:
		_p.gear = {}
	_p.inventory = _clean_inventory(_p.get("inventory", {}))
	for s in SLOTS:
		var id := str(_p.gear.get(s, ""))
		if not id.is_empty() and count(id) < 1:
			_p.gear.erase(s)   # équipement non possédé : jamais d'objet fantôme
	_rng.seed = int(d.get("world", {}).get("seed", 1)) + int(_r.get("rng_step", 0))

func _clean_inventory(inv) -> Dictionary:
	var out := {}
	if inv is Dictionary:
		for id in inv:
			var n := int(inv[id])
			if n > 0 and GameData.has(&"items", str(id)):
				out[str(id)] = n
	return out

# --- Niveau et expérience --------------------------------------------------------

func level() -> int:
	return int(_p.get("level", 1))

func xp() -> int:
	return int(_p.get("xp", 0))

func xp_to_next() -> int:
	var table: Array = progression.xp_to_next
	var l := level()
	return int(table[l]) if l < table.size() else 0

func add_xp(amount: int, _reason := "") -> void:
	if amount <= 0 or _p.is_empty():
		return
	var cap := int(progression.max_level)
	_p.xp = xp() + amount
	while level() < cap and xp() >= xp_to_next():
		_p.xp = xp() - xp_to_next()
		_p.level = level() + 1
		EventBus.level_up.emit(level())
		for sk in GameData.ids(&"skills"):
			var e := GameData.get_entry(&"skills", sk)
			if bool(e.get("available", false)) and int(e.get("unlock_level", 99)) == level():
				EventBus.notify.emit("Nouvelle compétence : %s" % e.name, "skill")
	if level() >= cap:
		_p.xp = mini(xp(), 0)
	EventBus.xp_changed.emit(xp(), level(), xp_to_next())

## Modificateurs de caractéristiques : niveau + équipement + passifs (appliqués au StatsComponent).
func stat_modifiers() -> Dictionary:
	var per: Dictionary = progression.per_level
	var l := level() - 1
	var out := {}
	for k in per:
		out[k] = float(per[k]) * l
	for s in SLOTS:
		var e := GameData.get_entry(&"items", equipped(s))
		if e.is_empty():
			continue
		var st: Dictionary = e.get("stats", {})
		for k in ["max_health", "max_stamina", "max_mana", "power", "defense", "stamina_regen", "mana_regen"]:
			if st.has(k):
				out[k] = float(out.get(k, 0.0)) + float(st[k])
	for sk in ["dodge", "mana"]:
		if skill_unlocked(sk):
			var eff: Dictionary = GameData.get_entry(&"skills", sk).get("effects", {})
			if eff.has("mana_regen"):
				out["mana_regen"] = float(out.get("mana_regen", 0.0)) + float(eff.mana_regen)
	return out

# --- Monnaie ---------------------------------------------------------------------

func coins() -> int:
	return int(_p.get("coins", 0))

func add_coins(amount: int, _reason := "") -> void:
	if amount == 0 or _p.is_empty():
		return
	_p.coins = maxi(0, coins() + amount)
	EventBus.coins_changed.emit(coins())

func spend_coins(amount: int) -> bool:
	if amount < 0 or coins() < amount:
		return false
	_p.coins = coins() - amount
	EventBus.coins_changed.emit(coins())
	return true

# --- Inventaire ------------------------------------------------------------------

func count(item_id: String) -> int:
	return int(_p.get("inventory", {}).get(item_id, 0))

func items() -> Dictionary:
	return _p.get("inventory", {})

func used_slots() -> int:
	var n := 0
	for id in items():
		var stack := maxi(1, int(GameData.get_entry(&"items", id).get("stack", 1)))
		n += int(ceil(float(count(id)) / stack))
	return n

func free_slots() -> int:
	return int(progression.inventory_slots) - used_slots()

func can_add(item_id: String, qty := 1) -> bool:
	var e := GameData.get_entry(&"items", item_id)
	if e.is_empty() or not bool(e.get("obtainable", true)) or bool(e.get("future", false)) or qty <= 0:
		return false
	var stack := maxi(1, int(e.get("stack", 1)))
	var have := count(item_id)
	var extra_slots := int(ceil(float(have + qty) / stack)) - int(ceil(float(have) / stack))
	return extra_slots <= free_slots()

func add_item(item_id: String, qty := 1, _reason := "") -> bool:
	if not can_add(item_id, qty):
		return false
	_p.inventory[item_id] = count(item_id) + qty
	EventBus.inventory_changed.emit(item_id, count(item_id))
	EventBus.objective_event.emit("collect", item_id, qty)
	return true

func remove_item(item_id: String, qty := 1) -> bool:
	if qty <= 0 or count(item_id) < qty:
		return false
	var left := count(item_id) - qty
	if left <= 0:
		_p.inventory.erase(item_id)
	else:
		_p.inventory[item_id] = left
	# Un objet équipé qui quitte l'inventaire est déséquipé.
	for s in SLOTS:
		if equipped(s) == item_id and count(item_id) < 1:
			unequip(s)
	EventBus.inventory_changed.emit(item_id, count(item_id))
	return true

# --- Équipement ------------------------------------------------------------------

func equipped(slot: String) -> String:
	return str(_p.get("gear", {}).get(slot, ""))

func can_equip(item_id: String) -> String:
	var e := GameData.get_entry(&"items", item_id)
	if e.is_empty():
		return ""
	if bool(e.get("future", false)):
		return ""
	var slot := str(e.get("slot", ""))
	if slot not in SLOTS or count(item_id) < 1:
		return ""
	return slot

func equip(item_id: String) -> bool:
	var slot := can_equip(item_id)
	if slot.is_empty():
		return false
	# Arme à deux mains : libère la main gauche.
	var e := GameData.get_entry(&"items", item_id)
	if slot == "weapon" and str(e.get("style", "")) == "two_hand" and not equipped("offhand").is_empty():
		unequip("offhand")
	if slot == "offhand":
		var w := GameData.get_entry(&"items", equipped("weapon"))
		if str(w.get("style", "")) == "two_hand":
			unequip("weapon")
	_p.gear[slot] = item_id
	EventBus.equipment_changed.emit(slot, item_id)
	return true

func unequip(slot: String) -> bool:
	if equipped(slot).is_empty():
		return false
	_p.gear.erase(slot)
	EventBus.equipment_changed.emit(slot, "")
	return true

# --- Consommables ----------------------------------------------------------------

## Consomme un objet sur les ressources données ; refusé si rien à restaurer.
func use_item(item_id: String, stats: StatsComponent) -> bool:
	var e := GameData.get_entry(&"items", item_id)
	if e.is_empty() or count(item_id) < 1:
		return false
	if str(e.get("type", "")) == "skill_book":
		var sk := str(e.get("teaches", ""))
		if sk.is_empty() or is_learned(sk):
			return false
		learn(sk)
		return remove_item(item_id, 1)
	var use: Dictionary = e.get("use", {})
	if use.is_empty():
		return false
	var useful := false
	for k in use:
		if stats.current[StringName(k)] < stats.max_of(StringName(k)) - 0.5:
			useful = true
	if not useful:
		return false
	if not remove_item(item_id, 1):
		return false
	for k in use:
		stats.restore(StringName(k), float(use[k]))
	return true

# --- Compétences -----------------------------------------------------------------

func is_learned(skill_id: String) -> bool:
	return bool(_r.get("skills", {}).get(skill_id, false))

func learn(skill_id: String) -> void:
	_r.skills[skill_id] = true
	EventBus.notify.emit("Compétence apprise : %s" % GameData.get_entry(&"skills", skill_id).get("name", skill_id), "skill")

func skill_unlocked(skill_id: String) -> bool:
	var e := GameData.get_entry(&"skills", skill_id)
	if e.is_empty() or not bool(e.get("available", false)):
		return false   # pouvoirs exceptionnels : prévus, jamais distribués à cette étape
	return level() >= int(e.get("unlock_level", 99)) or is_learned(skill_id)

# --- Récompenses (attribution unique) ---------------------------------------------

func reward_claimed(reward_id: String) -> bool:
	return _r.get("ledger", {}).has(reward_id)

## Attribue une récompense une seule fois par partie. Tout ou rien : si l'inventaire ne peut
## pas tout recevoir, rien n'est donné et la récompense reste disponible.
func grant_reward(reward_id: String, spec: Dictionary) -> bool:
	if _p.is_empty() or reward_claimed(reward_id):
		return false
	var its: Dictionary = spec.get("items", {})
	var need := 0
	for id in its:
		var e := GameData.get_entry(&"items", id)
		if e.is_empty():
			return false
		var stack := maxi(1, int(e.get("stack", 1)))
		need += int(ceil(float(count(id) + int(its[id])) / stack)) - int(ceil(float(count(id)) / stack))
	if need > free_slots():
		EventBus.notify.emit("Inventaire plein : libérez de la place.", "warning")
		return false
	_r.ledger[reward_id] = {"t": int(SaveService.data.get("stats", {}).get("play_time_s", 0))}
	for id in its:
		_p.inventory[id] = count(id) + int(its[id])
		EventBus.inventory_changed.emit(id, count(id))
		EventBus.objective_event.emit("collect", id, int(its[id]))
	add_coins(int(spec.get("coins", 0)), reward_id)
	add_xp(int(spec.get("xp", 0)), reward_id)
	EventBus.reward_granted.emit(reward_id, spec)
	return true

## Butin aléatoire mais reproductible (graine de la partie + compteur sauvegardé).
func roll_loot(table: Array) -> Dictionary:
	var out := {}
	for row in table:
		_r.rng_step = int(_r.get("rng_step", 0)) + 1
		if _rng.randf() <= float(row.get("chance", 1.0)):
			var q: Array = row.get("qty", [1, 1])
			out[str(row.item)] = int(out.get(str(row.item), 0)) + _rng.randi_range(int(q[0]), int(q[1]))
	return out

func roll_range(r: Array) -> int:
	_r.rng_step = int(_r.get("rng_step", 0)) + 1
	return _rng.randi_range(int(r[0]), int(r[1]))

# --- Commerce ---------------------------------------------------------------------

func buy_price(item_id: String) -> int:
	return int(GameData.get_entry(&"items", item_id).get("value", 0))

func sell_price(item_id: String) -> int:
	return maxi(1, int(floor(buy_price(item_id) * float(progression.sell_ratio))))

func stock_left(shop_id: String, item_id: String, base_stock: int) -> int:
	var key := "%s:%s" % [shop_id, item_id]
	return base_stock - int(_r.shop_stock.get(key, 0))

## Achat : vérifie stock, place et monnaie avant tout changement ; puis applique les deux.
func buy(shop_id: String, item_id: String, base_stock: int) -> String:
	var price := buy_price(item_id)
	if price <= 0:
		return "invalid"
	if stock_left(shop_id, item_id, base_stock) <= 0:
		return "out_of_stock"
	if coins() < price:
		return "no_coins"
	if not can_add(item_id, 1):
		return "inventory_full"
	if not spend_coins(price):
		return "no_coins"
	_p.inventory[item_id] = count(item_id) + 1
	var key := "%s:%s" % [shop_id, item_id]
	_r.shop_stock[key] = int(_r.shop_stock.get(key, 0)) + 1
	EventBus.inventory_changed.emit(item_id, count(item_id))
	EventBus.objective_event.emit("buy", item_id, 1)
	return "ok"

func sell(item_id: String) -> String:
	var e := GameData.get_entry(&"items", item_id)
	if e.is_empty() or count(item_id) < 1:
		return "invalid"
	if bool(e.get("quest", false)) or str(e.get("type", "")) == "quest":
		return "quest_item"
	# On ne vend pas le dernier exemplaire d'un objet équipé.
	for s in SLOTS:
		if equipped(s) == item_id and count(item_id) <= 1:
			return "equipped"
	if not remove_item(item_id, 1):
		return "invalid"
	add_coins(sell_price(item_id), "sell")
	return "ok"

# --- Drapeaux de monde -----------------------------------------------------------

func flag(key: String) -> bool:
	return bool(_r.get("flags", {}).get(key, false))

func set_flag(key: String, value := true) -> void:
	_r.flags[key] = value

func add_kill(creature_id: String) -> void:
	_r.kills[creature_id] = int(_r.kills.get(creature_id, 0)) + 1

func quests_state() -> Dictionary:
	return _r.get("quests", {})
