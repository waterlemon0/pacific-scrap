"""Makes the Deep Zone's rocks and crystals (docs/deep-zone.md): the game's own
models and collision, with our colours and drawn from much further away (the
game's own versions disappear once they look small).

Writes Terrain/Renderable/deep_*.rend, Terrain/Database/AssetSets/deep.assetset
and Terrain/Textures/zone_deep_crystal.tga. The groups they're placed in are in
Scripts/deep_look.lua, which has the same names and uuids.

Run:  python Terrain/make_ground.py, then python Terrain/make_deep_rocks.py
(then clear the mod's Cache folder)
"""
import json
import os
import re

from make_ground import GAME, HERE, read_tga, write_tga

SURVIVAL = "$SURVIVAL_DATA"
ROCK_COLOUR = "30315cff"

# name: uuid, the game's model, collision, veined (teal light in its cracks)
ROCKS = {
    "tall": ("0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a01", "env_clumprock_large03", "env_primalrock_large03", False),
    "thin": ("0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a02", "env_clumprock_small03", "env_primalrock_small03", False),
    "block": ("0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a03", "env_clumprock_large01", "env_primalrock_large01", False),
    "island": ("0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a04", "env_clumprock_large02", "env_primalrock_large02", True),
    "slab": ("0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a05", "env_clumprock_ceiling01", "env_primalrock_ceiling01", True),
    "drop": ("0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a06", "env_clumprock_small04", "env_primalrock_small04", True),
    "chip": ("0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a07", "env_clumprock_small02", "env_primalrock_small02", True),
}
CRYSTALS = {
    "spire": ("0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a11", "env_iceformation_spike01"),
    "cluster": ("0b0dd6a8-5d1c-4e0f-9a51-6b1f0c7e2a12", "env_iceformation_spike02"),
}
# A model's last (simplest) version is drawn until it's this small on screen
LAST_VIEW_SIZE = 8


def load(path):
    text = open(path, encoding="utf-8-sig").read()
    try:
        return json.loads(text)
    except ValueError:
        text = re.sub(r'("(?:\\.|[^"\\])*")|//[^\n]*|/\*.*?\*/', lambda m: m.group(1) or "", text, flags=re.S)
        return json.loads(re.sub(r",(\s*[}\]])", r"\1", text))


def save(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="\n") as f:
        json.dump(data, f, indent="\t")


def main():
    ground = "$CONTENT_DATA/Terrain/Textures/Ground/"
    assets = []
    for name, (uuid, model, collision, veined) in ROCKS.items():
        rend = load(os.path.join(GAME, "Survival/Terrain/Renderable/Clumprock", model + ".rend"))
        for lod in rend["lodList"]:
            for part in lod["subMeshMap"].values():
                if veined:
                    part["textureList"][0] = ground + "zone_deep_veined.tga"
                    part["textureList"][1] = SURVIVAL + "/Terrain/Textures/Ground/gnd_lavarockglowing_asg.tga"
                    part["textureList"][3] = SURVIVAL + "/Terrain/Textures/Ground/gnd_lavarockglowing_nor.tga"
        rend["lodList"][-1]["minViewSize"] = LAST_VIEW_SIZE
        # (they're moved, stretched and leaned: nothing is hidden behind them by a guess)
        rend.pop("occluderCorners", None)
        save(os.path.join(HERE, "Renderable", "deep_%s.rend" % name), rend)
        assets.append({"uuid": uuid, "name": "Pacific Deep Rock " + name.capitalize(), "renderable": "$CONTENT_DATA/Terrain/Renderable/deep_%s.rend" % name,
                       "col": SURVIVAL + "/Terrain/Collision/Primalrock/" + collision + "_col.obj", "defaultColors": {"Color01": ROCK_COLOUR},
                       "physics": {"mass": 5000.0, "material": "Rock"}})
    for name, (uuid, model) in CRYSTALS.items():
        rend = load(os.path.join(GAME, "Survival/Terrain/Renderable/Iceformation", model + ".rend"))
        for lod in rend["lodList"]:
            for part in lod["subMeshMap"].values():
                part["textureList"][0] = "$CONTENT_DATA/Terrain/Textures/zone_deep_crystal.tga"
        rend["lodList"][-1]["minViewSize"] = LAST_VIEW_SIZE
        rend.pop("occluderCorners", None)
        save(os.path.join(HERE, "Renderable", "deep_%s.rend" % name), rend)
        assets.append({"uuid": uuid, "name": "Pacific Deep Crystal " + name.capitalize(), "renderable": "$CONTENT_DATA/Terrain/Renderable/deep_%s.rend" % name,
                       "col": SURVIVAL + "/Terrain/Collision/Iceformation/" + model + "_col.fbx", "defaultColors": {"rock": "38e0c8ff"},
                       "physics": {"mass": 1000.0, "material": "Ice"}})
    save(os.path.join(HERE, "Database", "AssetSets", "deep.assetset"), {"assetListRenderable": assets})

    # The crystals' colour: the ice's own brightness, turned teal
    width, height, size, desc, pixels = read_tga(os.path.join(GAME, "Survival/Textures/Tiled/Ice/t_tiled_icecracked_dif.tga"))
    for i in range(0, len(pixels), size):
        v = pixels[i] / 245.0  # (blue is its brightest channel)
        pixels[i], pixels[i + 1], pixels[i + 2] = int(195 * v + 14), int(228 * v + 12), int(110 * v * v)
    write_tga(os.path.join(HERE, "Textures", "zone_deep_crystal.tga"), width, height, size, desc, pixels)
    print(len(assets), "assets")


if __name__ == "__main__":
    main()
