extends RefCounted
class_name GraphicsQuality
## The four picture qualities in the settings panel. Everything here is global to the renderer or the root
## viewport, so it can be applied from the title screen and again mid-game without reaching into the world.
## Every tier goes through FSR2, which does its own smoothing over time, so TAA and MSAA stay off. Measured on
## the owner's RTX 3070 Ti laptop at 1920x1051 from the shore: TAA with 2x MSAA 16.2 ms, and it smears far
## grass in a turn; FSR2 at full size 15.1 ms and crisp; at 0.77, 10.5 ms; at 0.6, 8.0 ms.

enum Tier { LOW, MEDIUM, HIGH, ULTRA }

const DEFAULT := Tier.HIGH
const NAMES: Array[String] = ["quality_low", "quality_medium", "quality_high", "quality_ultra"]
## A little softer than the engine's 0.2, which puts a grain on bare ground.
const SHARPNESS := 0.5
## scale: share of the window's width that is really drawn. shadow: the sun's atlas in pixels. filter: soft shadow quality.
## The top two used to draw 0.9 and 1.0 of the width with an 8192 atlas: over 60 FPS' 16.7 ms once the card was hot, and
## side by side nobody can tell. The 8192 atlas alone was 17 % of a frame; the sun's splits (sky.tscn) now sit closer in,
## which gives the near shadows the same grain from half the size.
## lod: how many pixels of error a simplified mesh may show.
const TIERS: Array[Dictionary] = [
	{"scale": 0.6, "shadow": 2048, "filter": 1, "lod": 3.0},
	{"scale": 0.67, "shadow": 4096, "filter": 1, "lod": 1.5},
	{"scale": 0.77, "shadow": 4096, "filter": 2, "lod": 1.0},
	{"scale": 0.85, "shadow": 4096, "filter": 3, "lod": 1.0},
]


static func clamp_tier(tier: int) -> int:
	return clampi(tier, 0, TIERS.size() - 1)


static func apply(tier: int, viewport: Viewport) -> void:
	var t: Dictionary = TIERS[clamp_tier(tier)]
	viewport.use_taa = false
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	viewport.scaling_3d_scale = t["scale"]
	viewport.fsr_sharpness = SHARPNESS
	viewport.mesh_lod_threshold = t["lod"]
	RenderingServer.directional_shadow_atlas_set_size(int(t["shadow"]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(int(t["filter"]) as RenderingServer.ShadowQuality)
