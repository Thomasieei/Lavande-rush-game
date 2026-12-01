class_name TreasureChest
extends Interactable
## Coffre du trésor de la crypte : scellé tant que le gardien vit ; s'ouvre avec la clé laissée
## par le gardien ; récompense unique (registre RPG) — rouvrir le coffre ne redonne rien.

const REWARD_ID := "chest:crypt_treasure"
const REWARD := {"items": {"weapon_sword_golden": 1, "ring_guardian": 1, "loot_gold_ingots": 1, "weapon_shield_celtic_golden": 1}, "coins": 180, "xp": 120}

var lid: Node3D

func _ready() -> void:
	prompt = "Ouvrir le coffre"
	action_anim = "open_chest"
	interaction_id = "crypt_treasure_chest"
	radius = 1.6
	super()
	interacted.connect(_on_open)

func can_interact(_actor: Node) -> bool:
	return true

func status() -> String:
	if RPG.reward_claimed(REWARD_ID):
		return "empty"
	if not RPG.flag("crypt_guardian_defeated"):
		return "sealed"
	if RPG.count("prop_key_gold") < 1:
		return "locked"
	return "ready"

func _process(_d: float) -> void:
	match status():
		"empty": prompt = "Coffre vide"
		"sealed": prompt = "Coffre scellé par le gardien"
		"locked": prompt = "Il faut la clé du trésor"
		_: prompt = "Ouvrir le coffre du trésor"

func _on_open(_actor: Node) -> void:
	match status():
		"empty":
			EventBus.notify.emit("Le coffre est vide.", "info")
		"sealed":
			EventBus.notify.emit("Une force maintient le coffre fermé. Le gardien veille.", "warning")
		"locked":
			EventBus.notify.emit("Le coffre est verrouillé : la clé du trésor manque.", "warning")
		"ready":
			if RPG.grant_reward(REWARD_ID, REWARD):
				RPG.remove_item("prop_key_gold", 1)
				Sfx.at("chest", global_position, 0.0)
				Sfx.ui("reward", -2.0)
				VfxLibrary.burst(global_position + Vector3.UP * 0.8, Color(1.0, 0.85, 0.35), 50, 4.5, 0.1, 1.1)
				VfxLibrary.ring(global_position, 2.5, Color(1.0, 0.85, 0.35), 0.9)
				EventBus.notify.emit("Trésor du gardien obtenu !", "reward")
