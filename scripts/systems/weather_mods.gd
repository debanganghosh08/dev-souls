class_name WeatherMods
extends RefCounted
## What the weather says of one hour's sky (W-WEATHER). DayNightCycle is still the only node that writes the
## lights, the sky material and the Environment; it hands the profile's sample through over() first. Every
## number is relative to the hour's own palette (a multiplier, or a share of the way to its own grey), so a
## midnight mist is as dark as midnight and a noon one as pale as noon. The defaults change nothing at all.

## How far the cloud cover is pushed toward a closed sky.
var cloud: float = 0.0
var cloud_dim: float = 1.0
var sun: float = 1.0
var moon: float = 1.0
var ambient: float = 1.0
var fog: float = 1.0
## How far sky, fog and cloud are washed toward their own grey.
var grey: float = 0.0
## Multiplier on the sky and fog colours.
var dim: float = 1.0

var _out: Dictionary = {}


func is_identity() -> bool:
	return cloud <= 0.0 and grey <= 0.0 and is_equal_approx(cloud_dim, 1.0) and is_equal_approx(sun, 1.0) \
			and is_equal_approx(moon, 1.0) and is_equal_approx(ambient, 1.0) and is_equal_approx(fog, 1.0) \
			and is_equal_approx(dim, 1.0)


## The largest difference to another set, for "has it moved enough to repaint".
func distance_to(other: WeatherMods) -> float:
	return maxf(maxf(maxf(absf(cloud - other.cloud), absf(cloud_dim - other.cloud_dim)), maxf(absf(sun - other.sun), absf(moon - other.moon))),
			maxf(maxf(absf(ambient - other.ambient), absf(fog - other.fog) * 0.25), maxf(absf(grey - other.grey), absf(dim - other.dim))))


func copy_from(other: WeatherMods) -> void:
	cloud = other.cloud
	cloud_dim = other.cloud_dim
	sun = other.sun
	moon = other.moon
	ambient = other.ambient
	fog = other.fog
	grey = other.grey
	dim = other.dim


## The sample as the weather leaves it. The dictionary handed back is reused by the next call.
func over(sample: Dictionary) -> Dictionary:
	_out.clear()
	_out.merge(sample)
	_out["cloud_cover"] = lerpf(float(sample["cloud_cover"]), 1.0, clampf(cloud, 0.0, 1.0))
	_out["sun_energy"] = float(sample["sun_energy"]) * sun
	# The disc goes before the light does: a thin overcast still lights the ground from a sun nobody can see.
	_out["sun_disc_energy"] = float(sample["sun_disc_energy"]) * sun * sun
	_out["moon_energy"] = float(sample["moon_energy"]) * moon
	_out["ambient_energy"] = float(sample["ambient_energy"]) * ambient
	_out["fog_density"] = float(sample["fog_density"]) * fog
	var horizon: Color = sample["sky_horizon"]
	_out["sky_top"] = _wash((sample["sky_top"] as Color).lerp(horizon, grey * 0.7), grey, dim)
	_out["sky_horizon"] = _wash(horizon, grey, dim)
	_out["fog_color"] = _wash(sample["fog_color"], grey, dim)
	_out["ground_color"] = _wash(sample["ground_color"], grey * 0.5, dim)
	_out["cloud_color"] = _wash(sample["cloud_color"], grey, cloud_dim)
	_out["cloud_shade"] = _wash(sample["cloud_shade"], grey, cloud_dim)
	_out["ambient_color"] = _wash(sample["ambient_color"], grey * 0.5, 1.0)
	return _out


static func _wash(colour: Color, share: float, scale: float) -> Color:
	var v: float = colour.get_luminance()
	return colour.lerp(Color(v, v, v, colour.a), clampf(share, 0.0, 1.0)) * Color(scale, scale, scale, 1.0)
