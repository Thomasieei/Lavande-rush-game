#!/usr/bin/env python3
"""Fiches des bâtiments du bourg (source lisible) -> world/prefabs/specs.json.

Chaque objet est placé à la main (coordonnées explicites, mètres) dans le repère de construction :
origine au centre de l'emprise au sol, faîtage selon Z, pignon de largeur `gable_width` en X.
`door.side` = côté de la porte ; le prefab final est tourné pour que ce côté regarde +Z.
Rôles et IDs identiques aux brouillons world/prefabs_draft (préservés, non modifiés).
Usage : python3 world/prefabs/specs_source.py
"""
import json, pathlib

def it(m, x, y, z, r=0, **kw):
    d = {"m": m, "p": [x, y, z], "r": r}
    d.update(kw)
    return d

def pt(id_, kind, x, z, r=0, y=0.0):
    return {"id": id_, "kind": kind, "p": [x, y, z], "r": r}

def table_set(x, z, r=0, seats="bench"):
    """Table de 2,8 m avec assises de part et d'autre (r = orientation de la table)."""
    out = [it("Table_Large", x, 0, z, r, col=[2.8 if r % 180 == 0 else 1.1, 0.8, 1.1 if r % 180 == 0 else 2.8])]
    off = [(0, -0.8), (0, 0.8)] if r % 180 == 0 else [(-0.8, 0), (0.8, 0)]
    for i, (dx, dz) in enumerate(off):
        out.append(it("Bench", x + dx, 0, z + dz, r + (180 if i else 0)))
    out += [it("Table_Plate", x - 0.6 * (r % 180 == 0), 0.81, z - 0.6 * (r % 180 != 0)),
            it("Mug", x + 0.5 * (r % 180 == 0), 0.81, z + 0.3), it("CandleStick", x, 0.81, z)]
    return out

def lantern(x, z, yaw, y=1.95):
    return it("Lantern_Wall", x, y, z, yaw)

SPECS = []

# 1. Auberge : grande salle, comptoir, tables, terrasse. Porte sur le long pan (+X).
SPECS.append({
    "id": "tavern", "role": "tavern", "function": "auberge : repas, repos, rumeurs, embauche d'aventuriers",
    "gable_width": 8, "length": 12, "floors": 2, "styles": ["brick", "timber"],
    "door": {"side": "right", "slot": 2}, "enterable": True, "floor_tile": "Floor_WoodDark",
    "windows": {"right": [0, 1, 4, 5], "left": [1, 2, 3, 4], "front": [0, 3], "back": [0, 3]},
    "chimneys": [[-2.4, -4.0, 0.62], [2.4, 4.6, 0.62]],
    "interior": [
        it("Table_Large", -2.7, 0, -2.6, 90, col=[1.1, 1.0, 2.8]), it("Table_Large", -2.7, 0, 0.3, 90, col=[1.1, 1.0, 2.8]),
        it("Barrel_Holder", -3.45, 0, -4.6, 90), it("Barrel", -3.3, 0, 2.3), it("Barrel", -3.3, 0, 3.0),
        it("Shelf_Arch", -3.66, 1.55, -1.1, 90), it("Shelf_Small_Bottles", -3.66, 1.3, 0.8, 90),
        it("SmallBottles_1", -2.7, 0.81, -2.1), it("Mug", -2.6, 0.81, -0.2), it("Mug", -2.8, 0.81, 0.9),
        it("Bottle_1", -2.75, 0.81, -3.3),
        it("Stool", -1.75, 0, -3.2), it("Stool", -1.75, 0, -2.0), it("Stool", -1.75, 0, -0.4), it("Stool", -1.75, 0, 0.8),
        *table_set(1.3, -3.9), *table_set(1.3, 3.9), *table_set(-1.4, 4.2),
        it("Barrel", 3.25, 0, -5.25), it("Barrel", 2.55, 0, -5.3), it("Crate_Wooden", -3.25, 0, 5.2),
        it("Chandelier", 0.0, 2.95, -0.4), it("Chandelier", 0.0, 2.95, 3.8),
        it("CandleStick_Stand", 3.3, 0, -1.5), it("Cauldron", -3.1, 0, -5.1),
    ],
    "exterior": [
        *table_set(6.0, -3.6, 90), it("Barrel", 4.75, 0, 4.9), it("Barrel", 5.35, 0, 5.3), it("Crate_Wooden", 4.8, 0, -5.4),
        lantern(4.1, -0.2, 90), lantern(4.1, 2.2, 90), it("Banner_2", 4.12, 2.9, -2.0, 90),
    ],
    "points": [pt("entrance", "entrance", 5.6, 1.0, 90), pt("work_innkeeper", "work", -3.25, -1.2, 90),
               pt("work_service", "work", -0.8, 0.0, -90), pt("rest_table_1", "rest", 1.3, -3.1), pt("rest_table_2", "rest", 1.3, 3.1),
               pt("rest_table_3", "rest", -1.4, 3.4), pt("talk_hall", "talk", 0.6, 0.6), pt("rest_terrace", "rest", 6.0, -2.8),
               pt("shop_counter", "shop", -1.9, -1.2, -90)],
})

# 2. Guilde des aventuriers : tableau des quêtes, archives, salle d'entraînement.
SPECS.append({
    "id": "guild_hall", "role": "guild_hall", "function": "guilde : inscription, quêtes, classement, entraînement",
    "gable_width": 8, "length": 10, "floors": 2, "styles": ["brick", "plaster"],
    "door": {"side": "front", "slot": 1}, "enterable": True, "floor_tile": "Floor_Brick",
    "windows": {"front": [0, 2, 3], "back": [0, 1, 2, 3], "right": [0, 1, 3, 4], "left": [1, 3]},
    "chimneys": [[2.6, -3.5, 0.55]],
    "interior": [
        it("Table_Large", 0.9, 0, -0.9, 90, col=[1.1, 1.0, 2.8]), it("Chair_1", 0.1, 0, -1.6, 90), it("Chair_1", 0.1, 0, -0.2, 90),
        it("Chair_1", 1.7, 0, -1.6, -90), it("Chair_1", 1.7, 0, -0.2, -90), it("Scroll_1", 0.9, 0.81, -1.2), it("Book_Stack_1", 0.9, 0.81, -0.4),
        it("CandleStick_Triple", 0.9, 0.81, -1.9),
        it("Bookcase_2", -2.4, 0, -4.55), it("Bookcase_2", -0.85, 0, -4.55), it("BookStand", 2.6, 0, -3.8, -30),
        it("Peg_Rack", -3.66, 1.7, 0.6, 90), it("Scroll_2", -3.6, 1.45, 0.2, 90), it("Scroll_1", -3.6, 1.45, 1.0, 90),
        it("Chest_Wood", -3.05, 0, -2.4, 90), it("WeaponStand", 3.25, 0, 0.8, -90), it("WeaponStand", 3.25, 0, 2.8, -90),
        it("Dummy", 2.1, 0, 3.6, 200), it("Shield_Wooden", 3.62, 1.6, -1.5, -90), it("Chandelier", 0.4, 2.95, 0.6),
        it("CandleStick_Stand", -2.9, 0, 3.7),
    ],
    "exterior": [
        it("Banner_1", 0.35, 2.95, 5.13), it("Banner_1", -3.95, 2.95, 5.13), lantern(-2.0, 5.08, 0), lantern(0.0, 5.08, 0),
        it("Dummy", 3.4, 0, 7.0, 210), it("WeaponStand", -3.3, 0, 6.6), it("Barrel", 4.6, 0, 4.4), it("Crate_Wooden", 4.7, 0, 3.6),
    ],
    "points": [pt("entrance", "entrance", -1.0, 6.5, 180), pt("work_clerk", "work", -2.9, 0.6, 90),
               pt("quest_board", "interact", -3.0, 0.6, -90), pt("train_dummy", "train", 2.1, 2.7), pt("train_yard", "train", 3.4, 6.2),
               pt("talk_table", "talk", 0.9, 0.6), pt("rest_archive", "rest", -1.6, -3.6)],
})

# 3. Forge : atelier intérieur + forge en plein air sous appentis.
SPECS.append({
    "id": "smithy", "role": "smithy", "function": "forge : fabrication et réparation d'armes, outils",
    "gable_width": 6, "length": 8, "floors": 1, "styles": ["brick"],
    "door": {"side": "front", "slot": 1}, "enterable": True, "floor_tile": "Floor_Brick",
    "windows": {"front": [0, 2], "right": [1, 2], "back": [1], "left": []},
    "chimneys": [[0.0, -2.6, 0.45]],
    "interior": [
        it("Workbench", 1.9, 0, -3.2, 0, col=[2.0, 0.9, 1.0]), it("Anvil_Log", 0.2, 0, -1.6), it("Cauldron", -1.9, 0, -3.1),
        it("WeaponStand", -2.45, 0, 0.7, 90), it("Barrel", -2.4, 0, 2.9), it("Crate_Wooden", -2.4, 0, 2.0),
        it("Peg_Rack", -2.66, 1.6, -0.6, 90), it("Axe_Bronze", -2.6, 1.35, -0.9, 90), it("Pickaxe_Bronze", -2.6, 1.35, -0.3, 90),
        it("Sword_Bronze", 1.6, 0.9, -3.2, 90), it("Whetstone", 2.4, 0.9, -3.3), it("Bucket_Metal", -1.2, 0, -3.3),
        # Comptoir le long du mur droit : l'entrée reste dégagée (passage PNJ et joueur).
        it("Table_Large", 2.0, 0, 1.7, 90, col=[2.8, 0.9, 1.1]), it("Shield_Wooden", 2.0, 0.81, 1.1), it("Axe_Bronze", 2.0, 0.81, 2.3),
    ],
    "exterior": [
        it("Anvil_Log", -4.5, 0, 0.8), it("Workbench", -4.9, 0, -1.6, 90, col=[1.0, 0.9, 2.0]), it("Barrel", -4.4, 0, 3.0),
        it("Bucket_Wooden_1", -3.8, 0, 2.3), it("Crate_Wooden", -4.5, 0, -3.4), it("WeaponStand", -5.1, 0, 1.9, 90),
        it("arch:Roof_Wooden_2x1", -3.05, 2.55, -3.0, -90), it("arch:Roof_Wooden_2x1", -3.05, 2.55, -1.0, -90),
        it("arch:Roof_Wooden_2x1", -3.05, 2.55, 1.0, -90), it("arch:Roof_Wooden_2x1", -3.05, 2.55, 3.0, -90),
        it("arch:Prop_Support", -3.0, 0.0, -3.8, -90), it("arch:Prop_Support", -3.0, 0.0, 3.8, -90),
        it("Torch_Metal", -3.1, 1.9, 0.0, -90), lantern(1.0, 4.08, 0),
    ],
    "points": [pt("entrance", "entrance", 0.0, 5.4, 180), pt("work_forge_yard", "work", -4.0, 0.8, 90),
               pt("work_anvil", "work", 0.2, -0.9), pt("shop_counter", "shop", 1.0, 1.7, 90)],
})

# 4. Entrepôt : stockage des marchandises du bourg.
SPECS.append({
    "id": "warehouse", "role": "warehouse", "function": "entrepôt : stocks partagés de l'économie du bourg",
    "gable_width": 8, "length": 10, "floors": 1, "styles": ["brick"], "door": {"side": "front", "slot": 1},
    "door_model": "Door_8_Round", "windows": {"front": [3], "right": [1, 3], "left": [2], "back": []},
    "exterior": [
        it("arch:Prop_Crate", 3.2, 0, 6.2), it("arch:Prop_Crate", 3.25, 1.06, 6.2, 15), it("arch:Prop_Crate", 2.1, 0, 6.4, -10),
        it("Crate_Wooden", -3.3, 0, 6.0), it("Barrel", -2.6, 0, 6.5), it("Barrel", -3.3, 0, 6.8),
        it("arch:Prop_Wagon", 5.6, 0, 3.6, 0, col=[2.0, 1.5, 4.0]), it("Rope_1", 4.6, 0, 5.6), it("Bag", 1.6, 0, 5.8),
        lantern(-2.0, 5.08, 0),
    ],
    "points": [pt("entrance", "entrance", -1.0, 6.5, 180), pt("work_loading", "work", 2.6, 6.8), pt("storage_main", "storage", 0.0, 0.0)],
})

# 5-7. Habitations (domiciles des PNJ).
SPECS.append({
    "id": "housing_a", "role": "housing_a", "function": "maison familiale (domicile de 2-3 PNJ)",
    "gable_width": 6, "length": 6, "floors": 2, "styles": ["plaster", "timber"], "door": {"side": "front", "slot": 1},
    "windows": {"front": [0, 2], "back": [1], "right": [0, 2], "left": [1]}, "chimneys": [[1.6, -1.4, 0.55]],
    "exterior": [it("Bench", 1.8, 0, 3.7), it("Bucket_Wooden_1", -2.3, 0, 3.6), it("arch:Prop_Vine2", -3.08, 0, 1.0, -90),
                 *[it("arch:Prop_WoodenFence_Single", -3.0 + 2.06 * i, 0, -5.2) for i in range(3)],
                 it("arch:Prop_WoodenFence_Single", -4.05, 0, -4.2, 90), it("arch:Prop_WoodenFence_Single", 4.05, 0, -4.2, 90),
                 it("FarmCrate_Carrot", 1.2, 0, -4.4), it("Barrel", 3.6, 0, 2.5), lantern(-1.0, 3.08, 0)],
    "points": [pt("entrance", "entrance", 0.0, 4.4, 180), pt("home", "home", 0.0, 0.0), pt("rest_bench", "rest", 1.8, 4.2),
               pt("work_garden", "work", 0.0, -4.4)],
})
SPECS.append({
    "id": "housing_b", "role": "housing_b", "function": "maison étroite (domicile d'un artisan)",
    "gable_width": 4, "length": 8, "floors": 2, "styles": ["brick", "timber"], "door": {"side": "front", "slot": 0},
    "windows": {"front": [1], "back": [0, 1], "right": [1, 2], "left": [0, 3]}, "chimneys": [[0.0, -3.0, 0.6]],
    "exterior": [it("Barrel", 1.6, 0, 4.6), it("Crate_Wooden", 2.4, 0, 4.4), it("arch:Prop_Vine5", 2.08, 0, -1.0, 90),
                 it("Bench", 3.3, 0, 1.0, 90), lantern(0.0, 4.08, 0)],
    "points": [pt("entrance", "entrance", -1.0, 5.4, 180), pt("home", "home", 0.0, 0.0), pt("rest_bench", "rest", 3.8, 1.0, -90)],
})
SPECS.append({
    "id": "housing_c", "role": "housing_c", "function": "longère de plain-pied (domicile de fermiers)",
    "gable_width": 6, "length": 8, "floors": 1, "styles": ["plaster"], "door": {"side": "right", "slot": 1},
    "windows": {"right": [0, 2, 3], "left": [1, 2], "front": [0, 2], "back": [1]}, "chimneys": [[-1.2, 2.8, 0.5]],
    "exterior": [*[it("arch:Prop_WoodenFence_Single", 6.2, 0, -3.1 + 2.06 * i, 90) for i in range(4)],
                 it("FarmCrate_Apple", 4.6, 0, -2.4), it("FarmCrate_Carrot", 5.0, 0, -1.9), it("Bucket_Wooden_1", 4.4, 0, 3.4),
                 it("Barrel_Apples", 3.9, 0, -3.6), lantern(3.08, -0.8, 90)],
    "points": [pt("entrance", "entrance", 4.4, 1.0, 90), pt("home", "home", 0.0, 0.0), pt("work_yard", "work", 5.2, -1.0)],
})

# 8-11. Commerces et services.
SPECS.append({
    "id": "bakery", "role": "bakery", "function": "boulangerie : pain, provisions de voyage",
    "gable_width": 6, "length": 8, "floors": 1, "styles": ["brick"], "door": {"side": "front", "slot": 2},
    "windows": {"front": [0], "right": [1, 2], "left": [1, 2], "back": [1]}, "chimneys": [[-1.4, -2.4, 0.42], [1.4, 2.6, 0.5]],
    "exterior": [it("Stall_Empty", -1.6, 0, 5.4, 0, col=[1.8, 1.0, 0.9]), it("FarmCrate_Empty", -1.9, 0.95, 5.3),
                 it("Pot_1", -1.3, 0.95, 5.4), it("Barrel", 3.6, 0, 3.4), it("Crate_Wooden", 3.7, 0, 2.5), lantern(1.0, 4.08, 0)],
    "points": [pt("entrance", "entrance", 2.0, 5.4, 180), pt("shop_stall", "shop", -1.6, 6.3, 180), pt("work_oven", "work", 0.0, -2.0)],
})
SPECS.append({
    "id": "clinic", "role": "clinic", "function": "dispensaire : soins, potions, guérisseuse",
    "gable_width": 6, "length": 6, "floors": 2, "styles": ["plaster", "plaster"], "door": {"side": "front", "slot": 1},
    "windows": {"front": [0, 2], "back": [0, 2], "right": [1], "left": [1]}, "chimneys": [[-1.6, -1.2, 0.55]],
    "exterior": [it("Bench", -1.9, 0, 3.75), it("Cabinet", 2.2, 0, 3.4, 0), it("Potion_1", 2.0, 1.0, 3.4), it("Potion_2", 2.4, 1.0, 3.4),
                 it("arch:Prop_Vine1", 3.08, 0, 0.0, 90), it("Banner_2", 1.15, 2.85, 3.13), lantern(-1.0, 3.08, 0)],
    "points": [pt("entrance", "entrance", 0.0, 4.4, 180), pt("work_healer", "work", 1.15, 4.15, 0), pt("rest_bench", "rest", -1.9, 4.3)],
})
SPECS.append({
    "id": "market_shop", "role": "market_shop", "function": "échoppe : achat et vente d'objets",
    "gable_width": 6, "length": 8, "floors": 1, "styles": ["plaster"], "door": {"side": "front", "slot": 1},
    "enterable": True, "floor_tile": "Floor_WoodLight",
    "windows": {"front": [0, 2], "right": [1, 2], "left": [1], "back": []}, "chimneys": [],
    "interior": [
        it("Table_Large", 0.0, 0, 0.6, 0, col=[2.8, 0.9, 1.1]), it("Coin_Pile", 0.6, 0.81, 0.6), it("Pouch_Large", -0.7, 0.81, 0.5),
        it("Shelf_Simple", -1.6, 1.2, -3.66), it("Shelf_Simple", 0.0, 1.2, -3.66), it("Shelf_Simple", 1.6, 1.2, -3.66),
        it("Shelf_Simple", -1.6, 1.8, -3.66), it("Shelf_Simple", 1.6, 1.8, -3.66),
        it("Potion_1", -1.8, 1.32, -3.5), it("Potion_2", -1.4, 1.32, -3.5), it("Potion_4", 0.0, 1.32, -3.5), it("SmallBottle", 1.5, 1.32, -3.5),
        it("Book_5", -1.6, 1.92, -3.5), it("Vase_2", 1.6, 1.92, -3.5),
        it("Cabinet", -2.48, 0, -1.6, 90), it("Chest_Wood", 2.3, 0, -2.6, -90), it("Barrel", 2.4, 0, 2.8), it("Crate_Wooden", -2.3, 0, 2.8),
        it("CandleStick_Stand", 2.4, 0, -0.6),
    ],
    "exterior": [it("Stall_Cart_Empty", 3.3, 0, 5.6, 0, col=[3.0, 1.2, 1.1]), it("FarmCrate_Apple", 2.6, 0.9, 5.6),
                 it("Stall_Empty", -2.2, 0, 5.4, 0, col=[1.8, 1.0, 0.9]), it("Vase_4", -2.4, 0.95, 5.4), it("Bag", -1.9, 0.95, 5.5),
                 lantern(1.0, 4.08, 0)],
    "points": [pt("entrance", "entrance", 0.0, 5.4, 180), pt("shop_counter", "shop", 0.0, -0.4), pt("shop_stall", "shop", -2.2, 6.3, 180)],
})
SPECS.append({
    "id": "scribe", "role": "scribe", "function": "écrivain public : cartes, contrats, archives",
    "gable_width": 4, "length": 6, "floors": 2, "styles": ["plaster", "timber"], "door": {"side": "front", "slot": 1},
    "windows": {"front": [0], "back": [0, 1], "right": [0, 2], "left": [1]}, "chimneys": [[0.0, -2.0, 0.6]],
    "exterior": [it("Bench", -1.0, 0, 3.7), it("BookStand", 2.6, 0, 3.2), lantern(0.0, 3.08, 0), it("arch:Prop_Vine6", -2.08, 0, -0.6, -90)],
    "points": [pt("entrance", "entrance", 1.0, 4.4, 180), pt("work_desk", "work", 0.0, 0.0), pt("rest_bench", "rest", -1.0, 4.2)],
})

# 12-14. Écurie, ferme, garde.
SPECS.append({
    "id": "stable", "role": "stable", "function": "écurie : montures (étape future), relais des voyageurs",
    "gable_width": 6, "length": 10, "floors": 1, "styles": ["timber"], "door": {"side": "right", "slot": 2},
    "door_model": "Door_8_Round", "extra_doors": ["right:0", "right:4"], "windows": {"right": [], "left": [1, 3], "front": [1], "back": []},
    "shutters": False, "chimneys": [],
    "exterior": [*[it("arch:Prop_WoodenFence_Single", 3.6 + 2.06 * i, 0, -5.6) for i in range(3)],
                 *[it("arch:Prop_WoodenFence_Single", 9.85, 0, -4.6 + 2.06 * i, 90) for i in range(4)],
                 it("Bucket_Wooden_1", 5.0, 0, -4.6), it("Barrel", 4.0, 0, 4.8), it("Crate_Wooden", 4.6, 0, 5.2),
                 it("arch:Prop_Wagon", 7.6, 0, 4.2, 90, col=[4.0, 1.5, 2.0]), lantern(3.08, -1.0, 90)],
    "points": [pt("entrance", "entrance", 4.4, 1.0, 90), pt("work_groom", "work", 6.0, -3.0), pt("mount_paddock", "spawn", 7.0, -2.5)],
})
SPECS.append({
    "id": "farm_shop", "role": "farm_shop", "function": "comptoir agricole : semences, récoltes",
    "gable_width": 6, "length": 6, "floors": 1, "styles": ["timber"], "door": {"side": "front", "slot": 1},
    "windows": {"front": [0, 2], "right": [1], "left": [1], "back": []}, "chimneys": [],
    "exterior": [it("Stall_Empty", -2.0, 0, 4.4, 0, col=[1.8, 1.0, 0.9]), it("FarmCrate_Apple", -2.3, 0.95, 4.3), it("FarmCrate_Carrot", -1.7, 0.95, 4.4),
                 it("Barrel_Apples", 2.3, 0, 3.9), it("FarmCrate_Apple", 2.9, 0, 4.6), it("FarmCrate_Carrot", 3.3, 0, 3.9),
                 it("Bag", 3.4, 0, 2.8), lantern(1.0, 3.08, 0)],
    "points": [pt("entrance", "entrance", 0.0, 4.4, 180), pt("shop_stall", "shop", -2.0, 5.3, 180), pt("work_sorting", "work", 2.6, 4.4)],
})
SPECS.append({
    "id": "guardhouse", "role": "guardhouse", "function": "poste de garde : sécurité du bourg, avis de recherche",
    "gable_width": 6, "length": 6, "floors": 2, "styles": ["brick", "brick"], "door": {"side": "front", "slot": 1},
    "windows": {"front": [0, 2], "back": [1], "right": [0, 2], "left": [0, 2]}, "chimneys": [[1.6, -1.6, 0.55]],
    "exterior": [it("WeaponStand", 2.4, 0, 3.8), it("Barrel", -2.4, 0, 3.6), it("Torch_Metal", -1.0, 1.9, 3.09),
                 it("Torch_Metal", 1.0, 1.9, 3.09), it("Banner_1", -0.8, 5.6, 3.15), it("Shield_Wooden", 2.9, 1.6, 3.08)],
    "points": [pt("entrance", "entrance", 0.0, 4.4, 180), pt("work_guard_post", "work", 1.6, 4.4, 180), pt("train_guard", "train", -2.2, 4.8)],
})

if __name__ == "__main__":
    out = pathlib.Path(__file__).with_name("specs.json")
    out.write_text(json.dumps(SPECS, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{len(SPECS)} fiches -> {out}")
