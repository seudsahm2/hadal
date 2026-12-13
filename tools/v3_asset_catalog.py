"""HADAL v3 asset catalog — the single source of truth for asset identity.

Every v3 model is renamed to its canonical gameplay ID (the IDs used in
docs/HADAL v3 Balance & Data Contracts.md), so runtime code resolves
`id -> assets/models/<kind>/<id>.glb` with no per-file special cases.

Used by: tools/import_v3_models.py, tools/inspect_glb_sockets.py,
         tools/prepare_audio.py
"""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Designer originals (ZIPs + extracted masters). Never bundled, git-ignored.
MASTERS = os.path.join(ROOT, 'art_source', 'v3_masters')
MASTER_ZIPS = os.path.join(MASTERS, 'zips')
MASTER_MODELS = os.path.join(MASTERS, 'models')
MASTER_AUDIO = os.path.join(MASTERS, 'audio_wav')
MASTER_MANIFESTS = os.path.join(MASTERS, 'audio_manifests_original')

# Runtime (bundled) outputs.
MODELS_OUT = os.path.join(ROOT, 'assets', 'models')
AUDIO_OGG_OUT = os.path.join(ROOT, 'assets', 'audio', 'ogg')
AUDIO_MANIFEST_OUT = os.path.join(ROOT, 'assets', 'audio', 'manifests')
GLB_REGISTRY = os.path.join(MODELS_OUT, 'glb_registry.g.json')

SCHEMA_VERSION = 3

# Kinds drawn live at runtime are bundled as optimised GLBs. Structures are
# BUILD-TIME inputs: tools/build_ocean_course.py compiles them into compact
# course meshes (assets/ocean/), so their GLBs stay in the masters folder.
RUNTIME_KINDS = ('ships', 'powerups', 'creatures')

# Max texture edge (px) for bundled runtime GLBs. The ship renderer bakes
# hull albedo into a 256 px atlas, so 512 keeps a 2x margin.
TEXTURE_MAX = {'ships': 512, 'creatures': 512, 'powerups': 512, 'structures': 1024}

# (source-file prefix, canonical id, display name, extra)
SHIPS = [
    ('tier1_', 'tier1_rov7_reef_striker', 'ROV-7 Reef Striker', {'tier': 1}),
    ('tier2_', 'tier2_uaf9_shadow_ray', 'UAF-9 Shadow Ray', {'tier': 2}),
    ('tier3_', 'tier3_vx1_abyssal_viper', 'VX-1 Abyssal Viper', {'tier': 3}),
    ('tier4_', 'tier4_s12_barracuda', 'S-12 Barracuda', {'tier': 4}),
    ('tier5_', 'tier5_kr5_crimson_mako', 'KR-5 Crimson Mako', {'tier': 5}),
    ('tier6_', 'tier6_x13_cavitation_dart', 'X-13 Cavitation Dart', {'tier': 6}),
    ('tier7_', 'tier7_tr7_manta_sovereign', 'TR-7 Manta Sovereign', {'tier': 7}),
    ('tier8_', 'tier8_ox1_trench_leviathan', 'Ω-X1 Trench Leviathan', {'tier': 8}),
]

POWERUPS = [
    ('powerup1_', 'pwr_apex_trident', 'Apex Trident', {'slot': 1, 'role': 'attack'}),
    ('powerup2_', 'pwr_stinger_swarm', 'Stinger Swarm', {'slot': 2, 'role': 'attack'}),
    ('powerup3_', 'pwr_helix_nova', 'Helix Nova', {'slot': 3, 'role': 'attack'}),
    ('powerup4_', 'pwr_force_aegis', 'Force Aegis', {'slot': 4, 'role': 'defense'}),
    ('powerup5_', 'pwr_anchor_vortex', 'Anchor Vortex', {'slot': 5, 'role': 'trap'}),
    ('powerup6_', 'pwr_slipwarp_surge', 'Slipwarp Surge', {'slot': 6, 'role': 'speed'}),
    ('powerup7_', 'pwr_sonar_disruptor', 'Sonar Disruptor', {'slot': 7, 'role': 'disruption'}),
    ('powerup8_', 'pwr_pulsenet_hook', 'Pulse-Net Hook', {'slot': 8, 'role': 'control'}),
]

CREATURES = [
    ('creature1_', 'creature_01_reef_dragon', 'Crush-Jaw Reef Dragon', {'tier': 1}),
    ('creature2_', 'creature_02_magma_kraken', 'Pyroclast Magma-Kraken', {'tier': 2}),
    ('creature3_', 'creature_03_volt_stinger', 'Volt-Stinger Goliath', {'tier': 3}),
    ('creature4_', 'creature_04_frost_squid', 'Frost-Bight Titan-Squid', {'tier': 4}),
    ('creature5_', 'creature_05_shadow_maw', 'Grave-Grip Shadow Maw', {'tier': 5}),
    ('creature6_', 'creature_06_dread_serpent', 'Cavitator Dread-Serpent', {'tier': 6}),
    ('creature7_', 'creature_07_bramble_ophidian', 'Spore-Mouth Bramble-Ophidian', {'tier': 7}),
    ('creature8_', 'creature_08_titan_maw', 'Core-Crush Titan-Maw', {'tier': 8}),
]

STRUCTURES = [
    ('structure1_', 'structure_01_vortex_caldera', 'The Vortex Caldera', {'number': 1}),
    ('structure2_', 'structure_02_magma_helix_corkscrew', 'Magma Helix Corkscrew', {'number': 2}),
    ('structure3_', 'structure_03_shattering_glacial_maze', 'Shattering Glacial Maze', {'number': 3}),
    ('structure4_', 'structure_04_shifting_tectonic_crush', 'Shifting Tectonic Crush', {'number': 4}),
    ('structure5_', 'structure_05_bramble_overgrowth_maze', 'Bramble Overgrowth Maze', {'number': 5}),
    ('structure6_', 'structure_06_spire_slalom', 'The Spire Slalom', {'number': 6}),
    ('structure7_', 'structure_07_multitier_subduction_gorge', 'Multi-Tier Subduction Gorge', {'number': 7}),
    ('structure8_', 'structure_08_geothermal_vent_escalator', 'Geothermal Vent Escalator', {'number': 8}),
    ('structure9_', 'structure_09_fossil_megaribs_tunnel', 'Fossil Mega-Ribs Tunnel', {'number': 9}),
    ('structure10_', 'structure_10_pitchblack_void_loop', 'Pitch-Black Void Loop', {'number': 10}),
    ('structure11_', 'structure_11_abyssal_charybdis_eye', 'Abyssal Charybdis Eye', {'number': 11}),
    ('structure12_', 'structure_12_hydrothermal_helix_spiral', 'Hydrothermal Helix Spiral', {'number': 12}),
    ('structure13_', 'structure_13_cryogenic_frost_shelf_labyrinth', 'Cryogenic Frost-Shelf Labyrinth', {'number': 13}),
    ('structure14_', 'structure_14_magma_rift_fault_crush', 'Magma-Rift Fault Crush', {'number': 14}),
    ('structure15_', 'structure_15_toxic_tanglewood_abyss', 'Toxic Tanglewood Abyss', {'number': 15}),
    ('structure16_', 'structure_16_needle_spire_colonnade', 'Needle-Spire Colonnade', {'number': 16}),
    ('structure17_', 'structure_17_cascade_tiered_subduction_trench', 'Cascade Tiered Subduction Trench', {'number': 17}),
    ('structure18_', 'structure_18_abyssal_vent_escalator', 'Abyssal Vent Escalator', {'number': 18}),
    ('structure19_', 'structure_19_ancient_leviathan_spine_vault', 'Ancient Leviathan Spine Vault', {'number': 19}),
    ('structure20_', 'structure_20_midnight_void_slalom_loop', 'Midnight Void Slalom Loop', {'number': 20}),
]

KINDS = {'ships': SHIPS, 'powerups': POWERUPS, 'creatures': CREATURES, 'structures': STRUCTURES}

# Audio: source ZIP stem -> runtime folder / bus.
AUDIO_CATEGORIES = [
    (1, 'category1_', '01_music', 'Adaptive Music & Stingers', 'bus_bgm'),
    (2, 'category2_', '02_ambience', 'Underwater Ambience & Structure Hazards', 'bus_ambience'),
    (3, 'category3_', '03_engines', 'Submersible Engines, Steering & Collisions', 'bus_engines'),
    (4, 'category4_', '04_abilities', 'Ship Special Abilities', 'bus_combat_abilities_powerups'),
    (5, 'category5_', '05_powerups', 'Track Power-Ups', 'bus_combat_abilities_powerups'),
    (6, 'category6_', '06_creatures', 'Ocean Hazard Creatures & Bosses', 'bus_creatures'),
    (7, 'category7_', '07_ui_mp', 'UI, Economy, Progression & Multiplayer', 'bus_ui_economy_mp'),
]


def match(kind, filename):
    """Catalog entry for a source GLB/ZIP filename (by numbered prefix)."""
    base = os.path.basename(filename).lower()
    best = None
    for entry in KINDS[kind]:
        if base.startswith(entry[0]) and (best is None or len(entry[0]) > len(best[0])):
            best = entry
    return best
