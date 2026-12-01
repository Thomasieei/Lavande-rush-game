#!/usr/bin/env python3
"""Construit les modèles de personnages ETERNAL optimisés pour Android.

Sources (lecture seule, jamais modifiées ni référencées par le jeu) :
  quarantine/characters/universal_base  (Quaternius Universal Base Characters, CC0)
  quarantine/equipment/outfits          (Quaternius Modular Character Outfits Fantasy, CC0)

Sortie : assets/characters/eternal/  (GLB + textures externes, rapport build_report.json)

Le squelette (nœuds, matrices de liaison inverse) est copié tel quel : aucune réexportation
par un logiciel tiers, donc compatibilité exacte avec les animations UAL1/UAL2.
Traitements :
  - corps de base : suppression des triangles entièrement recouverts par la tenue
    (lancer de rayons le long de la normale), pour éviter les traversées et le surcoût ;
  - attributs inutilisés retirés (UV2-4, couleurs de sommet) ;
  - textures réduites (2048 couleur/normales, 1024 rugosité/ORM/cheveux) ;
  - matériaux opaques en face simple (le recto suffit, moitié moins de fragments).
Usage : python3 tools/build_characters.py
"""
import copy
import json
import pathlib
import struct

import numpy as np
import trimesh
from PIL import Image
from pygltflib import (GLTF2, Accessor, Asset, Buffer, BufferView, Image as GImage, Material,
                       Mesh, Node, Primitive, Attributes, Scene, Skin, Texture, Sampler)

ROOT = pathlib.Path(__file__).resolve().parent.parent
BASE = ROOT / "quarantine/characters/universal_base/Base Characters/Godot - UE"
HAIR = ROOT / "quarantine/characters/universal_base/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)"
OUTFITS = ROOT / "quarantine/equipment/outfits/Exports/glTF (Godot-Unreal)/Outfits"
OUT = ROOT / "assets/characters/eternal"
TEX = OUT / "textures"

KEEP_ATTRS = ("POSITION", "NORMAL", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0")
COVER_RAY_START = 0.006   # départ du rayon sous la peau (m)
COVER_DIST = 0.08         # tissu jusqu'à 8 cm au-dessus de la peau
COVER_DIST_HEAD = 0.03    # tête : seulement si la tenue est collée (capuche)
INNER_DIST = 0.06         # tenue jusqu'à 6 cm SOUS la peau du corps de base (corps plus large)
HEAD_BONES = ("Head",)
NECK_BONES = ("neck_01",)  # le cou n'est jamais rogné : il descend sous le col sans jour visible

DTYPE = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Source:
    """glTF source avec lecture des accesseurs en numpy."""

    def __init__(self, path: pathlib.Path):
        self.path = path
        self.g = GLTF2().load(str(path))
        self.buffers = [(path.parent / b.uri).read_bytes() for b in self.g.buffers]

    def read(self, idx: int) -> np.ndarray:
        a = self.g.accessors[idx]
        bv = self.g.bufferViews[a.bufferView]
        dt = np.dtype(DTYPE[a.componentType])
        n = NCOMP[a.type]
        off = (bv.byteOffset or 0) + (a.byteOffset or 0)
        stride = bv.byteStride or n * dt.itemsize
        buf = self.buffers[bv.buffer]
        if stride == n * dt.itemsize:
            arr = np.frombuffer(buf, dt, count=a.count * n, offset=off)
        else:
            rows = [np.frombuffer(buf, dt, count=n, offset=off + i * stride) for i in range(a.count)]
            arr = np.concatenate(rows)
        return arr.reshape(a.count, n).copy() if n > 1 else arr.copy()

    def image_path(self, image_index: int) -> pathlib.Path:
        return self.path.parent / self.g.images[image_index].uri


class Packer:
    """Écrit un GLB neuf à tampon unique, images externes partagées."""

    def __init__(self):
        self.g = GLTF2(asset=Asset(generator="ETERNAL build_characters.py", version="2.0"))
        self.blob = bytearray()
        self.tex_cache = {}

    def view(self, data: bytes, target=None) -> int:
        while len(self.blob) % 4:
            self.blob += b"\0"
        self.g.bufferViews.append(BufferView(buffer=0, byteOffset=len(self.blob), byteLength=len(data), target=target))
        self.blob += data
        return len(self.g.bufferViews) - 1

    def accessor(self, arr: np.ndarray, ctype: int, atype: str, target=None, minmax=False) -> int:
        arr = np.ascontiguousarray(arr.astype(DTYPE[ctype]))
        acc = Accessor(bufferView=self.view(arr.tobytes(), target), componentType=ctype,
                       count=arr.shape[0], type=atype)
        if minmax:
            acc.min = arr.min(axis=0).tolist()
            acc.max = arr.max(axis=0).tolist()
        self.g.accessors.append(acc)
        return len(self.g.accessors) - 1

    def save(self, path: pathlib.Path):
        self.g.buffers = [Buffer(byteLength=len(self.blob))]
        self.g.set_binary_blob(bytes(self.blob))
        self.g.save_binary(str(path))


def texture_role(name: str) -> tuple[int, str]:
    low = name.lower()
    if "normal" in low:
        return (1024 if "hair" in low else 2048), "png"
    if "orm" in low or "roughness" in low:
        return 1024, "jpg"
    if "hair" in low:
        return 1024, "jpg"
    if "eye" in low:
        return 256, "png"
    return 2048, "jpg"


def export_texture(src_path: pathlib.Path) -> str:
    size, fmt = texture_role(src_path.name)
    stem = src_path.stem.replace("_png", "")
    out = TEX / f"{stem}.{fmt}"
    if not out.exists():
        img = Image.open(src_path)
        img = img.convert("RGB")
        if max(img.size) > size:
            img = img.resize((size, size), Image.LANCZOS)
        if fmt == "jpg":
            img.save(out, quality=92, optimize=True, subsampling=0)
        else:
            img.save(out, optimize=True)
    return f"textures/{out.name}"


def copy_material(src: Source, pk: Packer, mat_index: int, mat_map: dict) -> int:
    if mat_index in mat_map:
        return mat_map[mat_index]
    m = copy.deepcopy(src.g.materials[mat_index])  # ne jamais modifier la source partagée

    def tex(info):
        if info is None:
            return None
        image_index = src.g.textures[info.index].source
        uri = export_texture(src.image_path(image_index))
        if uri not in pk.tex_cache:
            pk.g.images.append(GImage(uri=uri))
            if not pk.g.samplers:
                pk.g.samplers.append(Sampler(magFilter=9729, minFilter=9987, wrapS=10497, wrapT=10497))
            pk.g.textures.append(Texture(source=len(pk.g.images) - 1, sampler=0))
            pk.tex_cache[uri] = len(pk.g.textures) - 1
        info.index = pk.tex_cache[uri]
        info.texCoord = 0
        return info

    pbr = m.pbrMetallicRoughness
    if pbr is not None:
        pbr.baseColorTexture = tex(pbr.baseColorTexture)
        pbr.metallicRoughnessTexture = tex(pbr.metallicRoughnessTexture)
    m.normalTexture = tex(m.normalTexture)
    m.occlusionTexture = tex(m.occlusionTexture)
    m.emissiveTexture = tex(m.emissiveTexture)
    m.doubleSided = False
    m.extensions = {}
    pk.g.materials.append(m)
    mat_map[mat_index] = len(pk.g.materials) - 1
    return mat_map[mat_index]


def build(sources: list, out_name: str, tri_filter=None) -> dict:
    """Assemble plusieurs sources partageant le même squelette en un GLB.
    Le squelette (nœuds 0..65 + root + Armature) vient de la première source."""
    pk = Packer()
    first = sources[0]
    g0 = first.g
    mesh_nodes = []
    stats = {"file": out_name, "triangles": 0, "removed_triangles": 0, "surfaces": 0}
    # Squelette : on recopie tous les nœuds non-mesh de la première source à l'identique.
    skel_nodes = [i for i, n in enumerate(g0.nodes) if n.mesh is None]
    remap = {}
    for i in skel_nodes:
        n = g0.nodes[i]
        remap[i] = len(pk.g.nodes)
        pk.g.nodes.append(Node(name=n.name, translation=n.translation, rotation=n.rotation, scale=n.scale,
                               matrix=n.matrix, children=list(n.children or [])))
    skin0 = g0.skins[0]
    ibm = first.read(skin0.inverseBindMatrices).reshape(-1, 16)
    pk.g.skins.append(Skin(name=skin0.name, joints=[remap[j] for j in skin0.joints],
                           inverseBindMatrices=pk.accessor(ibm, 5126, "MAT4"),
                           skeleton=remap.get(skin0.skeleton) if skin0.skeleton is not None else None))
    armature = next(i for i in skel_nodes if g0.nodes[i].name == "Armature")
    groups = {}  # nom de matériau -> {"src", "mat", "attrs": {clé: [tableaux]}, "idx": [], "n": 0}
    for src in sources:
        assert [src.g.nodes[j].name for j in src.g.skins[0].joints] == [g0.nodes[j].name for j in skin0.joints], \
            f"squelette différent : {src.path.name}"
        for n in src.g.nodes:
            if n.mesh is None:
                continue
            for pi, pr in enumerate(src.g.meshes[n.mesh].primitives):
                idx = src.read(pr.indices).reshape(-1, 3)
                if tri_filter is not None:
                    keep = tri_filter(src, n.mesh, pi, idx)
                    stats["removed_triangles"] += int((~keep).sum())
                    idx = idx[keep]
                if len(idx) == 0:
                    continue
                # Sommets réellement utilisés seulement (compactage).
                used, inverse = np.unique(idx.reshape(-1), return_inverse=True)
                key = src.g.materials[pr.material].name
                grp = groups.setdefault(key, {"src": src, "mat": pr.material, "attrs": {}, "types": {}, "idx": [], "n": 0})
                for k in KEEP_ATTRS:
                    a_idx = getattr(pr.attributes, k)
                    if a_idx is None:
                        continue
                    arr = src.read(a_idx)
                    acc = src.g.accessors[a_idx]
                    if k == "WEIGHTS_0" and acc.componentType != 5126:
                        arr = arr.astype(np.float32) / (255.0 if acc.componentType == 5121 else 65535.0)
                        grp["types"][k] = (5126, acc.type)
                    elif k == "JOINTS_0":
                        arr = arr.astype(np.uint16)
                        grp["types"][k] = (5123, acc.type)
                    else:
                        grp["types"][k] = (acc.componentType, acc.type)
                    grp["attrs"].setdefault(k, []).append(arr[used])
                grp["idx"].append(inverse.reshape(-1, 3) + grp["n"])
                grp["n"] += len(used)
    prims = []
    for key, grp in groups.items():
        counts = {k: sum(len(a) for a in v) for k, v in grp["attrs"].items()}
        assert len(set(counts.values())) == 1, f"attributs incomplets pour {key}: {counts}"
        attrs = Attributes()
        for k, parts in grp["attrs"].items():
            ctype, atype = grp["types"][k]
            setattr(attrs, k, pk.accessor(np.concatenate(parts), ctype, atype, 34962, minmax=(k == "POSITION")))
        idx = np.concatenate(grp["idx"])
        ind_arr = idx.reshape(-1).astype(np.uint32 if grp["n"] > 65535 else np.uint16)
        ind = pk.accessor(ind_arr, 5125 if ind_arr.dtype == np.uint32 else 5123, "SCALAR", 34963)
        prims.append(Primitive(attributes=attrs, indices=ind, material=copy_material(grp["src"], pk, grp["mat"], {})))
        stats["triangles"] += len(idx)
        stats["surfaces"] += 1
    pk.g.meshes.append(Mesh(name=out_name.rsplit(".", 1)[0], primitives=prims))
    pk.g.nodes.append(Node(name=out_name.rsplit(".", 1)[0], mesh=0, skin=0))
    mesh_nodes.append(len(pk.g.nodes) - 1)
    arm = pk.g.nodes[remap[armature]]
    arm.children = [remap[c] for c in (g0.nodes[armature].children or []) if c in remap] + mesh_nodes
    for i in skel_nodes:
        if i != armature:
            pk.g.nodes[remap[i]].children = [remap[c] for c in (g0.nodes[i].children or []) if c in remap]
    pk.g.scenes = [Scene(nodes=[remap[armature]])]
    pk.g.scene = 0
    pk.save(OUT / out_name)
    return stats


def coverage_filter(outfit: Source):
    """Filtre de triangles : retire ceux du corps entièrement cachés par la tenue."""
    tris = []
    for n in outfit.g.nodes:
        if n.mesh is None:
            continue
        for pr in outfit.g.meshes[n.mesh].primitives:
            pos = outfit.read(pr.attributes.POSITION)
            idx = outfit.read(pr.indices).reshape(-1, 3)
            tris.append(pos[idx])
    shell = trimesh.Trimesh(*_merge(tris), process=False)
    ray = trimesh.ray.ray_pyembree.RayMeshIntersector(shell)

    def flt(src: Source, mesh_index: int, prim_index: int, idx: np.ndarray) -> np.ndarray:
        mesh = src.g.meshes[mesh_index]
        mat = src.g.materials[mesh.primitives[prim_index].material].name
        if not mat.startswith("MI_Superhero"):
            return np.ones(len(idx), bool)  # yeux, sourcils : toujours visibles
        pr = mesh.primitives[prim_index]
        pos = src.read(pr.attributes.POSITION)
        nrm = src.read(pr.attributes.NORMAL)
        nrm /= np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-9
        joints = src.read(pr.attributes.JOINTS_0)
        weights = src.read(pr.attributes.WEIGHTS_0).astype(np.float32)
        if weights.max() > 1.5:
            weights /= 255.0 if weights.max() <= 255 else 65535.0
        names = [src.g.nodes[j].name for j in src.g.skins[0].joints]
        head_ids = [names.index(b) for b in HEAD_BONES]
        head_w = np.zeros(len(pos))
        for hid in head_ids:
            head_w += (weights * (joints == hid)).sum(axis=1)
        head = head_w > 0.5
        neck_ids = [names.index(b) for b in NECK_BONES]
        neck_w = np.zeros(len(pos))
        for nid in neck_ids:
            neck_w += (weights * (joints == nid)).sum(axis=1)
        protected = (neck_w + head_w) > 0.3
        covered = np.zeros(len(pos), bool)
        # 1) Tissu au-dessus de la peau (vers l'extérieur).
        out_limit = np.where(head, COVER_DIST_HEAD, COVER_DIST)
        origins = pos - nrm * COVER_RAY_START
        locs, ray_idx, _ = ray.intersects_location(origins, nrm, multiple_hits=False)
        if len(ray_idx):
            dist = np.linalg.norm(locs - origins[ray_idx], axis=1)
            covered[ray_idx] |= dist <= out_limit[ray_idx] + COVER_RAY_START
        # 2) Tenue sous la peau : le corps de base est plus large que la tenue, il la traverserait.
        in_limit = np.where(head, COVER_DIST_HEAD, INNER_DIST)
        origins = pos + nrm * COVER_RAY_START
        locs, ray_idx, _ = ray.intersects_location(origins, -nrm, multiple_hits=False)
        if len(ray_idx):
            dist = np.linalg.norm(locs - origins[ray_idx], axis=1)
            covered[ray_idx] |= dist <= in_limit[ray_idx] + COVER_RAY_START
        covered &= ~protected
        keep = ~covered[idx].all(axis=1)
        # Connexité par position (les coutures UV dupliquent les sommets).
        _, welded = np.unique(np.round(pos, 4), axis=0, return_inverse=True)
        return _largest_component(welded.reshape(-1)[idx], keep)

    return flt


def _largest_component(idx: np.ndarray, keep: np.ndarray) -> np.ndarray:
    """Ne garde que la plus grande zone connexe (tête + cou) : supprime les îlots isolés."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    kept = idx[keep]
    n = int(idx.max()) + 1
    rows = np.concatenate([kept[:, 0], kept[:, 1], kept[:, 2]])
    cols = np.concatenate([kept[:, 1], kept[:, 2], kept[:, 0]])
    graph = coo_matrix((np.ones(len(rows)), (rows, cols)), shape=(n, n))
    _, labels = connected_components(graph, directed=False)
    tri_label = labels[kept[:, 0]]
    main = np.bincount(tri_label).argmax()
    out = keep.copy()
    out[np.flatnonzero(keep)] = tri_label == main
    return out


def _merge(tri_list):
    tris = np.concatenate(tri_list)
    verts = tris.reshape(-1, 3)
    faces = np.arange(len(verts)).reshape(-1, 3)
    return verts, faces


VARIANTS = {
    "male": {"base": "Superhero_Male_FullBody.gltf", "outfits": ["Male_Peasant", "Male_Ranger"],
             "hair": ["Hair_SimpleParted", "Hair_Buzzed", "Hair_Beard"]},
    "female": {"base": "Superhero_Female_FullBody.gltf", "outfits": ["Female_Peasant", "Female_Ranger"],
               "hair": ["Hair_Long", "Hair_Buns", "Hair_BuzzedFemale"]},
}


def main():
    TEX.mkdir(parents=True, exist_ok=True)
    report = []
    for body, spec in VARIANTS.items():
        base = Source(BASE / spec["base"])
        for outfit_name in spec["outfits"]:
            outfit = Source(OUTFITS / f"{outfit_name}.gltf")
            tag = outfit_name.split("_", 1)[1].lower()
            report.append(build([outfit], f"{body}_outfit_{tag}.glb"))
            report.append(build([base], f"{body}_base_for_{tag}.glb", coverage_filter(outfit)))
        for hair in spec["hair"]:
            report.append(build([Source(HAIR / f"{hair}.gltf")], f"{body}_{hair.lower()}.glb"))
    for r in report:
        print(f"{r['file']:34s} {r['triangles']:6d} tri  {r['surfaces']} surf  -{r['removed_triangles']} masqués")
    (OUT / "build_report.json").write_text(json.dumps({
        "generator": "tools/build_characters.py",
        "sources": ["quarantine/characters/universal_base (CC0)", "quarantine/equipment/outfits (CC0)"],
        "outputs": report}, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
