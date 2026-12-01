class_name EquipmentComponent
extends Node
## Emplacements d'équipement d'un acteur, par IDs stables de GameData.
## L'étape 2 gère l'emplacement « outfit » (tenue complète) ; armes, armures par pièce
## et bijoux s'ajouteront comme nouveaux emplacements sans changer l'interface.

signal equipped(slot: StringName, item_id: String)

const SLOT_TABLES := {&"outfit": &"outfits"}

var slots: Dictionary = {}  # slot -> id

func equip(slot: StringName, item_id: String) -> bool:
	if not SLOT_TABLES.has(slot):
		push_warning("Emplacement inconnu : %s" % slot)
		return false
	var entry := GameData.get_entry(SLOT_TABLES[slot], item_id)
	if entry.is_empty() or StringName(str(entry.get("slot", ""))) != slot:
		push_warning("Objet %s incompatible avec %s" % [item_id, slot])
		return false
	if slots.get(slot) == item_id:
		return true
	slots[slot] = item_id
	equipped.emit(slot, item_id)
	return true

func get_item(slot: StringName) -> String:
	return str(slots.get(slot, ""))

func get_state() -> Dictionary:
	var out := {}
	for s in slots:
		out[String(s)] = slots[s]
	return out

func apply_state(state: Dictionary) -> void:
	for s in state:
		equip(StringName(s), str(state[s]))
