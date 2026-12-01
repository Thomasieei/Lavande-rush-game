#!/usr/bin/env python3
"""Audit et enrichissement des objets (étape 4) -> data/items.json.
Les 56 IDs d'origine sont conservés (aucun renommage, aucun doublon) ; on ajoute nom, type,
rareté, valeur, statistiques. Les objets de décor (enclume, tonneaux...) restent dans la table
mais ne sont pas obtenables (type world_object). 8 objets ajoutés pour le butin et le gardien.
Raretés : common, uncommon, rare, epic (legendary réservé aux pouvoirs futurs)."""
import json, os
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
W = "assets/equipment/weapons/"
P = "assets/props/Exports/glTF/"
R = "assets/props/rpg/"

def weapon(id, model, name, rarity, value, dmg, style, speed=1.0, reach=1.9, stamina=1.0, poise=1.0, desc=""):
    return dict(id=id, model=model, category="equipment", type="weapon", slot="weapon", name=name, rarity=rarity,
                value=value, stats=dict(damage=dmg, speed=speed, reach=reach, stamina_mult=stamina, poise=poise),
                style=style, desc=desc)

def shield(id, model, name, rarity, value, block, desc=""):
    return dict(id=id, model=model, category="equipment", type="shield", slot="offhand", name=name, rarity=rarity,
                value=value, stats=dict(block=block), desc=desc)

def future(id, model, name, rarity, value, kind, desc):
    return dict(id=id, model=model, category="equipment", type=kind, slot="", name=name, rarity=rarity, value=value,
                stats={}, future=True, desc=desc)

def item(id, model, name, type, rarity, value, desc, **kw):
    d = dict(id=id, model=model, category="items", type=type, name=name, rarity=rarity, value=value, desc=desc)
    d.update(kw)
    return d

ITEMS = [
    future("weapon_arrow", W + "Arrow.glb", "Flèche", "common", 1, "ammo", "Munition. Le tir à l'arc arrivera avec les métiers de chasseur."),
    weapon("weapon_axe", W + "Axe.glb", "Hache de bûcheron", "common", 38, 14, "one_hand", 0.95, 1.9, 1.05, 1.2, "Lourde et franche : coupe bois et os."),
    weapon("weapon_axe_double", W + "Axe_Double.glb", "Hache double", "rare", 180, 26, "two_hand", 0.8, 2.2, 1.35, 1.8, "Arme à deux mains. Chaque coup brise la garde."),
    weapon("weapon_axe_small", W + "Axe_Small.glb", "Hachette", "common", 24, 10, "one_hand", 1.1, 1.7, 0.9, 0.9, "Légère, rapide, fiable."),
    future("weapon_bow_evil", W + "Bow_Evil.glb", "Arc maudit", "epic", 420, "ranged", "Arc d'os noirci. Tir à l'arc prévu à l'étape 8."),
    future("weapon_bow_golden", W + "Bow_Golden.glb", "Arc doré", "rare", 260, "ranged", "Arc d'apparat. Tir à l'arc prévu à l'étape 8."),
    future("weapon_bow_wooden", W + "Bow_Wooden.glb", "Arc de chasse", "common", 40, "ranged", "Arc simple. Tir à l'arc prévu à l'étape 8."),
    future("weapon_bow_wooden2", W + "Bow_Wooden2.glb", "Arc long", "uncommon", 75, "ranged", "Arc long. Tir à l'arc prévu à l'étape 8."),
    weapon("weapon_claymore", W + "Claymore.glb", "Claymore", "rare", 210, 28, "two_hand", 0.82, 2.35, 1.3, 1.6, "Grande épée à deux mains, portée exceptionnelle."),
    weapon("weapon_dagger", W + "Dagger.glb", "Dague", "common", 22, 8, "one_hand", 1.3, 1.5, 0.75, 0.6, "Frappe vite, enchaîne sans fatigue."),
    weapon("weapon_dagger_2", W + "Dagger_2.glb", "Dague effilée", "uncommon", 55, 11, "one_hand", 1.3, 1.5, 0.75, 0.7, "Lame fine des voleurs de grand chemin."),
    weapon("weapon_hammer_double", W + "Hammer_Double.glb", "Marteau de guerre", "rare", 190, 27, "two_hand", 0.78, 2.1, 1.4, 2.0, "Écrase les boucliers et les os."),
    weapon("weapon_hammer_small", W + "Hammer_Small.glb", "Masse", "uncommon", 60, 15, "one_hand", 0.95, 1.8, 1.05, 1.4, "Arme de garde, efficace contre les morts."),
    weapon("weapon_scythe", W + "Scythe.glb", "Faux", "uncommon", 70, 20, "two_hand", 0.85, 2.4, 1.2, 1.1, "Outil des champs devenu arme : grande portée."),
    shield("weapon_shield_celtic_golden", W + "Shield_Celtic_Golden.glb", "Bouclier du gardien", "epic", 380, 0.85, "Orné d'or celtique. Repousse presque tout."),
    shield("weapon_shield_heater", W + "Shield_Heater.glb", "Écu de chevalier", "uncommon", 85, 0.65, "Écu triangulaire de la garde."),
    shield("weapon_shield_heater_2", W + "Shield_Heater_2.glb", "Écu renforcé", "rare", 150, 0.72, "Écu cerclé de fer."),
    shield("weapon_shield_round", W + "Shield_Round.glb", "Rondache", "common", 35, 0.55, "Bouclier rond en bois cerclé."),
    shield("weapon_shield_round_2", W + "Shield_Round_2.glb", "Rondache cloutée", "uncommon", 70, 0.6, "Rondache renforcée de clous."),
    weapon("weapon_spear", W + "Spear.glb", "Lance", "uncommon", 65, 16, "one_hand", 0.95, 2.6, 1.0, 1.0, "Tient les bêtes à distance."),
    weapon("weapon_sword", W + "Sword.glb", "Épée d'acier", "common", 60, 15, "one_hand", 1.0, 1.95, 1.0, 1.0, "L'arme des aventuriers de la guilde."),
    weapon("weapon_sword_2", W + "Sword_2.glb", "Épée de garde", "uncommon", 110, 18, "one_hand", 1.0, 2.0, 1.0, 1.1, "Forgée pour la garde du bourg."),
    weapon("weapon_sword_big", W + "Sword_Big.glb", "Espadon", "rare", 220, 27, "two_hand", 0.82, 2.3, 1.3, 1.6, "Lame large à deux mains."),
    weapon("weapon_sword_golden", W + "Sword_Golden.glb", "Lame du gardien", "epic", 520, 24, "one_hand", 1.05, 2.05, 0.95, 1.3, "Arrachée au gardien de la crypte. Sa garde brille encore."),
    item("prop_anvil", P + "Anvil.gltf", "Enclume", "world_object", "common", 0, "Équipement de forge.", obtainable=False),
    weapon("prop_axe_bronze", P + "Axe_Bronze.gltf", "Hache de bronze", "common", 18, 11, "one_hand", 0.95, 1.85, 1.0, 1.1, "Vieille hache de bronze."),
    item("prop_bag", P + "Bag.gltf", "Sac de grain", "valuable", "common", 6, "Se vend à l'épicerie."),
    item("prop_barrel", P + "Barrel.gltf", "Tonneau", "world_object", "common", 0, "Décor.", obtainable=False),
    item("prop_barrel_apples", P + "Barrel_Apples.gltf", "Tonneau de pommes", "world_object", "common", 0, "Décor.", obtainable=False),
    item("prop_book_5", P + "Book_5.gltf", "Chronique du bourg", "valuable", "uncommon", 30, "Histoire des fondateurs. Les érudits la rachètent."),
    item("prop_book_7", P + "Book_7.gltf", "Grimoire usé", "valuable", "rare", 70, "Notes d'un mage disparu."),
    item("prop_book_simplified_single", P + "Book_Simplified_Single.gltf", "Carnet", "valuable", "common", 8, "Carnet de comptes."),
    item("prop_bottle_1", P + "Bottle_1.gltf", "Eau de source", "consumable", "common", 4, "Rend un peu d'endurance.", use=dict(stamina=40)),
    item("prop_bucket_metal", P + "Bucket_Metal.gltf", "Seau en métal", "world_object", "common", 0, "Décor.", obtainable=False),
    item("prop_bucket_wooden_1", P + "Bucket_Wooden_1.gltf", "Seau en bois", "world_object", "common", 0, "Décor.", obtainable=False),
    item("prop_carrot", P + "Carrot.gltf", "Carotte", "consumable", "common", 2, "Rend un peu de santé.", use=dict(health=12), stack=20),
    item("prop_chalice", P + "Chalice.gltf", "Calice d'argent", "valuable", "rare", 90, "Objet de culte, de grande valeur."),
    item("prop_chest_wood", P + "Chest_Wood.gltf", "Coffre", "world_object", "common", 0, "Décor.", obtainable=False),
    item("prop_coin", P + "Coin.gltf", "Pièce", "currency", "common", 1, "Monnaie du bourg.", obtainable=False),
    item("prop_coin_pile", P + "Coin_Pile.gltf", "Tas de pièces", "currency", "common", 25, "Converti en pièces au ramassage.", obtainable=False),
    item("prop_crate_wooden", P + "Crate_Wooden.gltf", "Caisse", "world_object", "common", 0, "Décor.", obtainable=False),
    item("prop_key_gold", P + "Key_Gold.gltf", "Clé du trésor", "quest", "epic", 0, "Laissée par le gardien. Ouvre le coffre de la crypte.", quest=True),
    item("prop_key_metal", P + "Key_Metal.gltf", "Clé de fer", "quest", "uncommon", 0, "Clé confiée par la guilde.", quest=True),
    item("prop_mug", P + "Mug.gltf", "Chope de bière", "consumable", "common", 5, "Réchauffe : santé et endurance.", use=dict(health=15, stamina=25)),
    weapon("prop_pickaxe_bronze", P + "Pickaxe_Bronze.gltf", "Pioche", "common", 16, 9, "one_hand", 0.9, 1.85, 1.1, 1.0, "Outil de mineur, arme de fortune."),
    item("prop_potion_1", P + "Potion_1.gltf", "Potion de soin", "consumable", "uncommon", 30, "Rend 60 points de santé.", use=dict(health=60), stack=10),
    item("prop_potion_2", P + "Potion_2.gltf", "Potion de mana", "consumable", "uncommon", 30, "Rend 50 points de mana.", use=dict(mana=50), stack=10),
    item("prop_potion_4", P + "Potion_4.gltf", "Élixir d'endurance", "consumable", "uncommon", 25, "Rend toute l'endurance.", use=dict(stamina=999), stack=10),
    item("prop_pouch_large", P + "Pouch_Large.gltf", "Bourse", "valuable", "uncommon", 40, "Bourse bien remplie."),
    item("prop_rope_1", P + "Rope_1.gltf", "Corde", "material", "common", 4, "Toujours utile."),
    item("prop_scroll_1", P + "Scroll_1.gltf", "Contrat de la guilde", "quest", "uncommon", 0, "Mission signée par la maîtresse de guilde.", quest=True),
    item("prop_scroll_2", P + "Scroll_2.gltf", "Parchemin de flamme", "skill_book", "rare", 120, "Enseigne la compétence Flamme.", teaches="fire"),
    weapon("prop_shield_wooden", P + "Shield_Wooden.gltf", "Bouclier de bois", "common", 12, 0, "one_hand", 1.0, 1.0, 1.0, 1.0, ""),
    weapon("prop_sword_bronze", P + "Sword_Bronze.gltf", "Épée de bronze", "common", 20, 11, "one_hand", 1.0, 1.9, 1.0, 0.9, "Épée d'entraînement de la guilde."),
    item("prop_torch_metal", P + "Torch_Metal.gltf", "Torche", "world_object", "common", 0, "Décor.", obtainable=False),
    item("prop_whetstone", P + "Whetstone.gltf", "Pierre à aiguiser", "material", "common", 6, "Servira à l'entretien des armes."),
    # Ajouts étape 4 (modèles Quaternius Ultimate RPG Pack, CC0)
    item("loot_bone", R + "Bone.glb", "Os ancien", "material", "common", 3, "Reste d'un mort sans repos."),
    item("loot_skull", R + "Skull.glb", "Crâne", "material", "uncommon", 12, "Les érudits en paient un bon prix."),
    item("loot_crystal", R + "Crystal1.glb", "Cristal d'ombre", "valuable", "rare", 60, "Cristal né dans les profondeurs de la crypte."),
    item("loot_gold_ingots", R + "Gold_Ingots.glb", "Lingots d'or", "valuable", "rare", 150, "Trésor du gardien."),
    dict(id="ring_guardian", model=R + "Ring1.glb", category="equipment", type="accessory", slot="accessory", name="Anneau du gardien",
         rarity="epic", value=300, stats=dict(max_health=25, power=4), desc="Lié au gardien vaincu : santé et puissance accrues."),
    dict(id="amulet_wanderer", model=R + "Necklace1.glb", category="equipment", type="accessory", slot="accessory", name="Amulette du voyageur",
         rarity="uncommon", value=90, stats=dict(max_stamina=20, stamina_regen=4), desc="Récompense de la guilde pour la chasse aux loups."),
    item("relic_guardian_crown", R + "Crown.glb", "Couronne du gardien", "quest", "epic", 0, "Preuve de la chute du gardien. La guilde l'attend.", quest=True),
    item("quest_parchment_map", R + "Parchment.glb", "Carte de la crypte", "quest", "uncommon", 0, "Plan griffonné de la crypte.", quest=True),
    item("res_herb", "assets/nature/glTF/Flower_4_Single.gltf", "Herbe de soin", "material", "common", 4, "Fleur des lisières, base des potions de la guérisseuse.", stack=20),
    item("res_mushroom", "assets/nature/glTF/Mushroom_Common.gltf", "Champignon des bois", "consumable", "common", 3, "Comestible une fois cuit... ou presque.", use=dict(health=8), stack=20),
]

# Le bouclier de bois des accessoires devient un vrai bouclier (offhand), même ID.
for it in ITEMS:
    if it["id"] == "prop_shield_wooden":
        it.update(type="shield", slot="offhand", stats=dict(block=0.45), desc="Bouclier d'entraînement en planches.")
        it.pop("style", None)
    it.setdefault("stack", 1 if it["type"] in ("weapon", "shield", "accessory", "skill_book") else (99 if it["type"] in ("material", "valuable", "ammo") else it.get("stack", 1)))

ids = [i["id"] for i in ITEMS]
assert len(ids) == len(set(ids)), "doublon d'ID"
old = [r["id"] for r in json.load(open(os.path.join(ROOT, "data/items.json")))]
missing = [o for o in old if o not in ids]
assert not missing, "IDs perdus : %s" % missing
json.dump(ITEMS, open(os.path.join(ROOT, "data/items.json"), "w"), ensure_ascii=False, indent=1)
print("items:", len(ITEMS), "(dont", len(ITEMS) - len(old), "ajoutés)")
