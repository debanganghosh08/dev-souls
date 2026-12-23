extends RefCounted
class_name GraphicsQuality
## The four picture qualities in the settings panel. Everything here is global to the renderer or the root
## viewport, so it can be applied from the title screen and again mid-game without reaching into the world.
## Below High the world is drawn smaller and rebuilt by FSR2, which does its own temporal smoothing: TAA is
## then off, and so is MSAA (it would be resolved before the upscale and paid for twice).

enum Tier { LOW, MEDIUM, HIGH, ULTRA }

const DEFAULT := Tier.HIGH
const NAMES: Array[String] = ["quality_low", "quality_medium", "quality_high", "quality_ultra"]
## scale: share of the window's width that is really drawn. msaa: a Viewport.MSAA value (1 is 2x, 2 is 4x;
## project.godot's "2" is therefore 4x). shadow: the sun's atlas in pixels. filter: soft shadow quality.
## lod: how many pixels of error a simplified mesh may show.
const TIERS: Array[Dictionary] = [
	{"scale": 0.6, "msaa": 0, "shadow": 2048, "filter": 1, "lod": 3.0},
	{"scale": 0.77, "msaa": 0, "shadow": 4096, "filter": 2, "lod": 1.5},
	{"scale": 1.0, "msaa": 1, "shadow": 8192, "filter": 2, "lod": 1.0},
	{"scale": 1.0, "msaa": 2, "shadow": 8192, "filter": 3, "lod": 1.0},
]


static func clamp_tier(tier: int) -> int:
	return clampi(tier, 0, TIERS.size() - 1)


static func apply(tier: int, viewport: Viewport) -> void:
	var t: Dictionary = TIERS[clamp_tier(tier)]
	var scale: float = t["scale"]
	var upscaled: bool = scale < 1.0
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if upscaled else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = scale
	viewport.use_taa = not upscaled
	viewport.msaa_3d = int(t["msaa"]) as Viewport.MSAA
	viewport.mesh_lod_threshold = t["lod"]
	RenderingServer.directional_shadow_atlas_set_size(int(t["shadow"]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(t["filter"]) as RenderingServer.ShadowQuality)
