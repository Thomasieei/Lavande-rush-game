#!/usr/bin/env python3
"""Mise en page de la région de référence (source lisible) -> layout.json.

Tout ce qui structure la région est décidé ici à la main : relief (zones aplanies, collines,
falaise), tracés des chemins et du ruisseau, places, portes du bourg, champs, clairières,
points remarquables, points d'activité, zones de créatures, itinéraires.
Seule la végétation de remplissage (arbres de forêt, herbe) est répartie automatiquement à
l'intérieur des zones dessinées ici, avec une graine fixe (reproductible).
Le bourg suit world/plans/reference_town.json (lots, routes, place) sans le modifier.
Repère : mètres, Y vers le haut, nord = -Z. Usage : python3 world/regions/bourg_reference/layout_source.py
"""
import json, pathlib

L = {
  "id": "bourg_reference",
  "seed": 1207,
  "bounds": {"x0": -180, "x1": 180, "z0": -300, "z1": 150},   # monde jouable
  "cell": 2.0,                                                 # pas de la grille de relief
  "base_height": 0.0,
  # Relief : collines (x, z, rayon, hauteur), ajoutées au bruit doux.
  "hills": [
    [-150, -60, 70, 16], [150, -40, 75, 18], [-140, 90, 60, 10], [150, 110, 60, 12],
    [-90, -170, 70, 14], [90, -190, 80, 16], [0, -285, 90, 26], [-60, -250, 50, 18], [70, -255, 50, 20],
    [-30, -130, 40, 6], [55, -120, 35, 7],
  ],
  "noise": {"amp": 2.2, "freq": 0.018},
  "edge_rise": {"width": 56, "height": 24},                   # remparts naturels aux bords du monde
  # Zones aplanies : rectangles (cx, cz, w, d, hauteur, fondu)
  "flats": [
    [0, 0, 176, 146, 0.0, 14],          # bourg
    [0, 100, 150, 60, 0.4, 16],         # champs au sud
    [8, -232, 26, 18, 9.0, 8],          # parvis du donjon (au pied de la falaise)
    [-40, -150, 26, 22, 3.0, 10],       # clairière de la pierre levée
    [45, -95, 22, 18, 1.5, 8],          # clairière des champignons
    [-105, 30, 34, 28, -1.6, 10],       # étang (cuvette)
  ],
  # Chemins hors bourg (polylignes) : largeur, nature (route, sentier)
  "paths": [
    {"id": "route_nord", "w": 5.0, "kind": "road", "pts": [[0, -58], [2, -80], [-6, -105], [-2, -128], [10, -150], [16, -175], [10, -200], [8, -222]]},
    {"id": "sentier_pierre", "w": 2.6, "kind": "trail", "pts": [[-6, -105], [-22, -118], [-34, -140], [-40, -150]]},
    {"id": "sentier_champignons", "w": 2.4, "kind": "trail", "pts": [[2, -80], [22, -86], [40, -95], [45, -95]]},
    {"id": "sentier_crete", "w": 2.2, "kind": "trail", "pts": [[-40, -150], [-30, -175], [-8, -196], [10, -200]]},
    {"id": "route_sud", "w": 5.0, "kind": "road", "pts": [[0, 58], [0, 80], [-4, 102], [0, 126], [0, 140]]},
    {"id": "chemin_champs_o", "w": 3.0, "kind": "trail", "pts": [[-4, 96], [-40, 98], [-70, 92]]},
    {"id": "chemin_champs_e", "w": 3.0, "kind": "trail", "pts": [[0, 106], [40, 108], [64, 104]]},
    {"id": "route_ouest", "w": 5.0, "kind": "road", "pts": [[-68, 0], [-90, 4], [-118, 2], [-140, -6], [-160, -8]]},
    {"id": "route_est", "w": 4.0, "kind": "road", "pts": [[68, 0], [92, -4], [118, 4], [150, 0]]},
    {"id": "berge_etang", "w": 2.2, "kind": "trail", "pts": [[-90, 4], [-96, 18], [-100, 40]]},
  ],
  # Ruisseau : descend des collines du nord-ouest jusqu'à l'étang. (x, z, largeur, profondeur)
  "stream": [[-118, -190, 3.0, 1.0], [-110, -150, 3.4, 1.1], [-96, -110, 3.6, 1.2], [-98, -70, 4.0, 1.2],
             [-88, -40, 4.2, 1.3], [-92, -14, 4.2, 1.3], [-100, 10, 4.6, 1.4], [-106, 24, 5.0, 1.0]],
  "pond": {"x": -106, "z": 34, "rx": 14, "rz": 11, "water_y": -1.0},
  "bridges": [{"x": -91, "z": 3.5, "yaw": 85, "len": 8}],
  # Forêt : polygones de remplissage (arbres répartis à graine fixe, hors chemins et clairières).
  "forest": [
    {"id": "foret_nord", "kind": "mixed", "density": 0.013, "poly": [[-170, -72], [170, -72], [172, -290], [-172, -290]]},
    {"id": "bosquet_ouest", "kind": "broadleaf", "density": 0.010, "poly": [[-178, -60], [-120, -60], [-125, 60], [-178, 70]]},
    {"id": "bosquet_est", "kind": "broadleaf", "density": 0.009, "poly": [[118, -60], [178, -60], [178, 140], [120, 140]]},
    # Lisières qui ferment l'horizon au sud et à l'ouest (pas de crête nue derrière les champs).
    {"id": "lisiere_sud", "kind": "broadleaf", "density": 0.008, "poly": [[-178, 134], [178, 134], [178, 150], [-178, 150]]},
    {"id": "lisiere_ouest", "kind": "mixed", "density": 0.009, "poly": [[-178, 70], [-150, 70], [-150, 134], [-178, 134]]},
  ],
  "clear_radius": [[-40, -150, 13], [45, -95, 11], [8, -232, 16], [-106, 34, 18], [0, -66, 10]],
  # Champs cultivés (cx, cz, w, d, culture)
  "fields": [[-45, 112, 34, 20, "wheat"], [-48, 84, 30, 14, "veg"], [42, 120, 36, 20, "wheat"], [44, 92, 30, 14, "veg"]],
  # Portes du bourg (porche en arcades MegaKit)
  "gates": [{"id": "north_gate", "x": 0, "z": -60, "yaw": 0}, {"id": "south_gate", "x": 0, "z": 60, "yaw": 180},
            {"id": "west_gate", "x": -70, "z": 0, "yaw": 90}, {"id": "east_gate", "x": 70, "z": 0, "yaw": -90}],
  # Entrée du donjon (face à la route nord)
  "dungeon_entrance": {"x": 8, "z": -238, "yaw": 0},
  # Points remarquables posés à la main : [modèle, x, z, lacet, échelle]
  "landmarks": [
    ["Rock_Medium_1", -42, -153, 0, 4.0], ["Rock_Medium_2", -36, -147, 70, 2.6], ["Rock_Medium_3", -45, -146, 140, 2.2],
    ["Rock_Medium_1", -38, -156, 200, 2.0], ["DeadTree_2", -48, -158, 30, 1.6],
    ["Mushroom_Laetiporus", 44, -97, 0, 3.0], ["Mushroom_Common", 47, -93, 40, 2.6], ["Mushroom_Common", 41, -92, 110, 2.2],
    ["TwistedTree_3", 52, -99, 0, 1.8],
    ["Rock_Medium_2", -2, -244, 20, 7.0], ["Rock_Medium_1", 18, -246, 160, 7.5], ["Rock_Medium_3", -10, -236, 90, 5.0],
    ["Rock_Medium_2", 26, -238, 250, 5.5], ["Rock_Medium_1", 8, -252, 0, 9.0], ["Rock_Medium_3", 34, -248, 60, 6.0],
    ["Rock_Medium_2", -18, -248, 300, 6.0], ["DeadTree_4", 22, -228, 15, 1.4], ["DeadTree_1", -6, -226, 200, 1.3],
    ["TwistedTree_1", -96, 22, 0, 1.6], ["TwistedTree_4", -118, 44, 90, 1.5], ["Rock_Medium_3", -112, 22, 40, 1.8],
    ["CommonTree_3", 14, -64, 0, 1.4], ["CommonTree_5", -15, -65, 90, 1.3],
  ],
  # Points d'activité hors bâtiments (ID stables). Ceux des bâtiments viennent des prefabs.
  "points": [
    ["plaza_center", "talk", 5.5, 0], ["plaza_fountain_n", "rest", 0, -6], ["plaza_fountain_s", "rest", 0, 6],
    ["market_stall_1", "shop", -10.7, -10.7], ["market_stall_2", "shop", 10.7, -10.7], ["market_stall_3", "shop", -10.7, 10.7], ["market_stall_4", "shop", 10.7, 10.7],
    ["training_ground", "train", 30, -56], ["gate_north_guard", "work", 4, -62], ["gate_south_guard", "work", -4, 62],
    ["res_wood_1", "resource", -30, -100], ["res_wood_2", "resource", 30, -140], ["res_herbs_1", "resource", -44, -144],
    ["res_herbs_2", "resource", -100, 48], ["res_mushrooms", "resource", 45, -95], ["res_ore", "resource", 38, -236],
    ["res_fish", "resource", -95, 34], ["res_wheat_w", "resource", -45, 112], ["res_wheat_e", "resource", 42, 120],
    ["spawn_wolves", "creature_spawn", -60, -190], ["spawn_boars", "creature_spawn", 70, -140], ["spawn_deer", "creature_spawn", -120, -30],
    ["spawn_spiders", "creature_spawn", 40, -205], ["spawn_rabbits", "creature_spawn", 60, 80],
    ["rest_pond", "rest", -92, 30], ["rest_stone_circle", "rest", -34, -150], ["talk_south_road", "talk", 4, 84],
    ["player_start", "spawn", 0, 18], ["dungeon_return", "spawn", 8, -226],
  ],
  # Itinéraires (suite de points de passage), pour la navigation des futurs PNJ.
  "routes": [
    {"id": "patrouille_bourg", "pts": [[0, -54], [60, -50], [64, 0], [60, 50], [0, 54], [-60, 50], [-64, 0], [-60, -50]]},
    {"id": "marche_nord", "pts": [[0, -8], [0, -58], [-6, -105], [-40, -150]]},
    {"id": "champs", "pts": [[0, 10], [0, 58], [-4, 96], [-45, 104]]},
  ],
}

if __name__ == "__main__":
    out = pathlib.Path(__file__).with_name("layout.json")
    out.write_text(json.dumps(L, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print("layout ->", out)
