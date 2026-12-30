class_name Moods
extends Node3D
## Light, sky, fog and weather. One mood for each part of the story, blended over time.

const BASE := {
	"sun": Vector2(28.0, -40.0),  # height, direction in degrees
	"sun_colour": Color(1.0, 0.86, 0.68), "sun_energy": 1.6,
	"top": Color(0.10, 0.22, 0.42), "horizon": Color(0.62, 0.70, 0.76), "low": Color(0.24, 0.23, 0.17),
	"cloud_light": Color(1.0, 0.94, 0.86), "cloud_dark": Color(0.40, 0.46, 0.54),
	"cover": 0.45, "density": 0.85, "stars": 0.0, "glow": 0.7, "sky": 1.0, "ambient": 1.5,
	"fog": Color(0.55, 0.64, 0.70), "fog_density": 0.0012, "fog_height": 60.0, "fog_low": 0.012, "aerial": 0.55, "scatter": 0.10,
	"mist": 0.012, "mist_colour": Color(0.72, 0.80, 0.86), "mist_glow": Color(0, 0, 0), "shafts": 0.55,
	"exposure": 1.0, "contrast": 1.06, "saturation": 1.04, "bloom": 0.35,
	"rain": 0.0, "snowfall": 0.0, "wet": 0.0, "wind": 0.35, "storm": 0.0, "fireflies": 0.0,
}

const ALL := {
	"dawn": {
		"sun": Vector2(15.0, 62.0), "sun_colour": Color(1.0, 0.86, 0.72), "sun_energy": 2.8,
		"top": Color(0.055, 0.13, 0.25), "horizon": Color(0.52, 0.55, 0.60), "cloud_light": Color(1.0, 0.74, 0.55), "cloud_dark": Color(0.22, 0.29, 0.40),
		"cover": 0.52, "glow": 1.0, "ambient": 2.4, "fog": Color(0.38, 0.50, 0.62), "fog_density": 0.0017, "fog_height": 78.0, "fog_low": 0.02,
		"mist": 0.022, "mist_colour": Color(0.58, 0.72, 0.84), "shafts": 0.7, "exposure": 1.02, "contrast": 1.1, "saturation": 0.96,
	},
	"forest": {
		"sun": Vector2(46.0, 28.0), "sun_colour": Color(1.0, 0.91, 0.72), "sun_energy": 2.9, "top": Color(0.14, 0.30, 0.50), "horizon": Color(0.70, 0.78, 0.74),
		"cover": 0.35, "ambient": 1.9, "fog": Color(0.42, 0.53, 0.58), "fog_density": 0.0015, "fog_height": 70.0, "fog_low": 0.014,
		"mist": 0.012, "mist_colour": Color(0.80, 0.88, 0.92), "shafts": 0.82, "contrast": 1.1, "saturation": 1.08, "fireflies": 0.3,
	},
	"night_city": {
		"sun": Vector2(38.0, -128.0), "sun_colour": Color(0.50, 0.64, 1.0), "sun_energy": 0.55, "top": Color(0.010, 0.022, 0.060), "horizon": Color(0.06, 0.10, 0.19), "low": Color(0.01, 0.015, 0.03),
		"cloud_light": Color(0.22, 0.29, 0.44), "cloud_dark": Color(0.03, 0.045, 0.09), "cover": 0.42, "stars": 1.0, "glow": 0.35, "ambient": 1.5,
		"fog": Color(0.045, 0.080, 0.155), "fog_density": 0.0024, "fog_height": 96.0, "fog_low": 0.012, "mist": 0.028, "mist_colour": Color(0.45, 0.58, 0.85), "shafts": 0.5,
		"exposure": 1.35, "contrast": 1.08, "saturation": 1.1, "bloom": 0.7, "wind": 0.2, "fireflies": 0.7,
	},
	"monsoon": {
		"sun": Vector2(40.0, -20.0), "sun_colour": Color(0.70, 0.78, 0.86), "sun_energy": 0.55, "top": Color(0.16, 0.20, 0.25), "horizon": Color(0.42, 0.47, 0.50),
		"cloud_light": Color(0.52, 0.57, 0.62), "cloud_dark": Color(0.15, 0.18, 0.22), "cover": 0.92, "density": 1.0, "glow": 0.1, "ambient": 1.1,
		"fog": Color(0.34, 0.40, 0.43), "fog_density": 0.0042, "fog_height": 90.0, "mist": 0.026, "shafts": 0.2, "saturation": 0.86, "rain": 1.0, "wet": 0.9, "wind": 0.8,
	},
	"snow": {
		"sun": Vector2(24.0, 24.0), "sun_colour": Color(1.0, 0.93, 0.84), "sun_energy": 1.7, "top": Color(0.13, 0.27, 0.50), "horizon": Color(0.74, 0.82, 0.90),
		"cloud_light": Color(1.0, 0.98, 0.95), "cloud_dark": Color(0.52, 0.60, 0.72), "cover": 0.6, "ambient": 1.1, "fog": Color(0.66, 0.75, 0.86), "fog_density": 0.0024, "fog_height": 150.0,
		"mist": 0.014, "mist_colour": Color(0.85, 0.92, 1.0), "exposure": 0.86, "saturation": 0.92, "snowfall": 0.7, "wind": 0.9,
	},
	"bear_grove": {
		"sun": Vector2(20.0, 96.0), "sun_colour": Color(0.90, 0.88, 0.70), "sun_energy": 0.9, "top": Color(0.08, 0.15, 0.20), "horizon": Color(0.32, 0.40, 0.40), "cover": 0.75,
		"ambient": 1.3, "fog": Color(0.15, 0.22, 0.21), "fog_density": 0.0058, "fog_height": 68.0, "fog_low": 0.022, "mist": 0.045, "mist_colour": Color(0.62, 0.78, 0.72), "shafts": 0.7,
		"contrast": 1.12, "saturation": 0.92, "wet": 0.35, "fireflies": 1.0, "exposure": 1.1,
	},
	"cliffs": {
		"sun": Vector2(30.0, -66.0), "sun_colour": Color(1.0, 0.88, 0.72), "sun_energy": 2.8, "top": Color(0.08, 0.21, 0.42), "horizon": Color(0.60, 0.67, 0.74), "cover": 0.45,
		"fog": Color(0.42, 0.52, 0.62), "fog_density": 0.0016, "contrast": 1.1, "saturation": 1.0, "wind": 0.7,
	},
	"muster": {
		"sun": Vector2(16.0, -84.0), "sun_colour": Color(1.0, 0.80, 0.58), "sun_energy": 2.8, "top": Color(0.08, 0.16, 0.32), "horizon": Color(0.62, 0.55, 0.52), "cloud_light": Color(1.0, 0.78, 0.58), "cloud_dark": Color(0.27, 0.29, 0.38),
		"cover": 0.6, "glow": 0.9, "ambient": 1.9, "fog": Color(0.38, 0.45, 0.54), "fog_density": 0.0015, "mist": 0.018, "mist_colour": Color(0.86, 0.84, 0.82), "shafts": 0.6, "bloom": 0.4, "contrast": 1.1, "wind": 0.6,
	},
	"cave": {
		"sun": Vector2(80.0, 0.0), "sun_energy": 0.0, "top": Color(0.004, 0.006, 0.009), "horizon": Color(0.006, 0.010, 0.014), "low": Color(0.002, 0.003, 0.004), "cover": 0.0, "density": 0.0, "glow": 0.0, "ambient": 0.6,
		"fog": Color(0.008, 0.016, 0.022), "fog_density": 0.012, "fog_height": -900.0, "fog_low": 0.0, "mist": 0.05, "mist_colour": Color(0.50, 0.66, 0.72), "mist_glow": Color(0.002, 0.005, 0.007), "exposure": 1.5, "contrast": 1.14, "bloom": 0.9, "wind": 0.0, "wet": 0.5, "aerial": 0.0,
	},
	"golden": {
		"sun": Vector2(15.0, 138.0), "sun_colour": Color(1.0, 0.83, 0.62), "sun_energy": 3.0, "ambient": 1.9, "top": Color(0.10, 0.20, 0.38), "horizon": Color(0.80, 0.68, 0.56), "cloud_light": Color(1.0, 0.82, 0.62), "cloud_dark": Color(0.34, 0.34, 0.42),
		"cover": 0.58, "glow": 0.9, "fog": Color(0.46, 0.53, 0.61), "fog_density": 0.0012, "scatter": 0.16, "mist": 0.012, "mist_colour": Color(0.90, 0.86, 0.80), "shafts": 0.7, "bloom": 0.4, "contrast": 1.1, "saturation": 1.0, "wind": 0.6,
	},
	"ashoka": {
		"sun": Vector2(52.0, 40.0), "sun_colour": Color(0.48, 0.78, 0.92), "sun_energy": 0.8, "top": Color(0.010, 0.05, 0.075), "horizon": Color(0.05, 0.17, 0.21), "low": Color(0.01, 0.03, 0.04), "cloud_light": Color(0.14, 0.30, 0.36), "cloud_dark": Color(0.02, 0.07, 0.09), "cover": 0.5, "stars": 0.35,
		"ambient": 1.5, "fog": Color(0.045, 0.16, 0.19), "fog_density": 0.012, "fog_height": 400.0, "fog_low": 0.0, "mist": 0.045, "mist_colour": Color(0.48, 0.84, 0.92), "shafts": 0.6, "exposure": 1.3, "saturation": 0.95, "wind": 0.15, "fireflies": 0.9, "bloom": 0.7,
	},
	"storm": {
		"sun": Vector2(20.0, 168.0), "sun_colour": Color(0.72, 0.70, 0.86), "sun_energy": 0.8, "top": Color(0.05, 0.055, 0.10), "horizon": Color(0.34, 0.31, 0.38), "low": Color(0.03, 0.03, 0.05), "cloud_light": Color(0.52, 0.46, 0.54), "cloud_dark": Color(0.055, 0.055, 0.10), "cover": 0.86, "density": 1.0,
		"glow": 0.5, "ambient": 1.2, "fog": Color(0.20, 0.21, 0.28), "fog_density": 0.0030, "fog_height": 40.0, "mist": 0.024, "mist_colour": Color(0.68, 0.68, 0.86), "exposure": 1.15, "contrast": 1.14, "saturation": 0.88, "rain": 0.85, "wet": 1.0, "wind": 1.0, "storm": 1.0, "bloom": 0.6,
	},
	"clouds": {
		"sun": Vector2(14.0, 172.0), "sun_colour": Color(1.0, 0.74, 0.46), "sun_energy": 2.6, "top": Color(0.13, 0.24, 0.46), "horizon": Color(1.0, 0.76, 0.54), "low": Color(0.62, 0.50, 0.46), "cloud_light": Color(1.0, 0.86, 0.68), "cloud_dark": Color(0.56, 0.46, 0.52),
		"cover": 0.4, "glow": 1.6, "fog": Color(0.92, 0.72, 0.56), "fog_density": 0.0008, "fog_height": -900.0, "fog_low": 0.0, "mist": 0.0, "bloom": 0.7, "wind": 1.0,
	},
}

var environment: Environment
var sun: DirectionalLight3D
var sky_material: ShaderMaterial
var current: StringName = &""
var values: Dictionary = BASE.duplicate()
var follow: Node3D

var _from: Dictionary
var _to: Dictionary
var _time := 1.0
var _seconds := 1.0
var _flash := 0.0
var _next_bolt := 6.0
var _weather: Weather


func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 200.0
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.17
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_blend_splits = true
	sun.light_angular_distance = 0.5
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.4
	sun.directional_shadow_fade_start = 0.85
	add_child(sun)
	sky_material = ShaderMaterial.new()
	sky_material.shader = load("res://world/shaders/sky.gdshader")
	sky_material.set_shader_parameter("noise_map", load("res://textures/noise.webp"))
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.ssao_enabled = true
	environment.ssao_radius = 1.6
	environment.ssao_intensity = 2.2
	environment.ssil_intensity = 0.8
	environment.sdfgi_use_occlusion = false             # the cliffs are closed volumes: with it on, everything near them turns black
	environment.sdfgi_cascades = 4
	environment.sdfgi_min_cell_size = 0.4
	environment.sdfgi_energy = 1.5
	environment.sdfgi_bounce_feedback = 0.55
	RenderingServer.gi_set_use_half_resolution(true)
	environment.glow_enabled = true
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.glow_hdr_threshold = 1.1
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_length = 150.0
	environment.volumetric_fog_detail_spread = 2.0
	environment.volumetric_fog_ambient_inject = 0.04
	environment.volumetric_fog_sky_affect = 0.25
	environment.fog_sky_affect = 0.12
	environment.adjustment_enabled = true
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)
	_weather = Weather.new()
	add_child(_weather)
	Events.mood_requested.connect(change)
	Settings.changed.connect(func(_key: String) -> void: apply_quality())
	apply_quality()


func apply_quality() -> void:
	var quality: String = Settings.get_value("quality")
	var fine := quality == "high" or quality == "ultra"
	environment.volumetric_fog_enabled = quality != "low"
	environment.ssao_enabled = quality != "low"
	environment.ssil_enabled = fine
	environment.sdfgi_enabled = fine                    # light that bounces between ground, cliffs and trunks
	var view := get_viewport()
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2          # also smooths the edges, so it stays on at full size
	view.scaling_3d_scale = {"low": 0.55, "medium": 0.67, "high": 0.77}.get(quality, 1.0)
	sun.directional_shadow_max_distance = {"low": 110.0, "medium": 180.0}.get(quality, 260.0)
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality == "low" else 4096, true)


func change(mood: StringName, seconds: float) -> void:
	if not ALL.has(String(mood)) or mood == current:
		return
	current = mood
	_from = values.duplicate()
	_to = BASE.duplicate()
	_to.merge(ALL[String(mood)], true)
	_seconds = maxf(seconds, 0.001)
	_time = 0.0
	if seconds <= 0.0:
		values = _to.duplicate()
		_time = 1.0
		_apply()


func _process(delta: float) -> void:
	if _time < 1.0:
		_time = minf(_time + delta / _seconds, 1.0)
		var t := smoothstep(0.0, 1.0, _time)
		for key: String in _to:
			values[key] = lerp(_from[key], _to[key], t)
		_apply()
	_lightning(delta)
	if follow:
		_weather.global_position = follow.global_position


func _apply() -> void:
	var v := values
	sun.rotation_degrees = Vector3(-v.sun.x, v.sun.y, 0.0)
	sun.light_color = v.sun_colour
	sun.light_energy = v.sun_energy * 1.3
	sun.visible = v.sun_energy > 0.01
	sun.light_volumetric_fog_energy = 0.8 + v.shafts * 1.2
	for pair: Array in [["top_colour", "top"], ["horizon_colour", "horizon"], ["ground_colour", "low"], ["cloud_light", "cloud_light"], ["cloud_dark", "cloud_dark"],
			["sun_colour", "sun_colour"], ["cover", "cover"], ["density", "density"], ["stars", "stars"], ["glow", "glow"], ["energy", "sky"]]:
		sky_material.set_shader_parameter(pair[0], v[pair[1]])
	environment.ambient_light_energy = v.ambient * 0.72
	environment.fog_light_color = v.fog
	environment.fog_density = v.fog_density * 0.62
	environment.fog_height = v.fog_height
	environment.fog_height_density = v.fog_low * 0.08
	environment.fog_aerial_perspective = v.aerial
	environment.fog_sun_scatter = v.scatter
	environment.volumetric_fog_density = v.mist * 0.075
	environment.volumetric_fog_albedo = v.mist_colour
	environment.volumetric_fog_emission = v.mist_glow
	environment.volumetric_fog_anisotropy = v.shafts * 0.75
	environment.tonemap_exposure = v.exposure
	environment.adjustment_contrast = v.contrast * 1.05
	environment.adjustment_saturation = v.saturation
	environment.glow_intensity = 0.5 + v.bloom
	environment.glow_bloom = v.bloom * 0.12
	RenderingServer.global_shader_parameter_set("world_wetness", v.wet)
	RenderingServer.global_shader_parameter_set("world_snowfall", v.snowfall * 0.2)
	RenderingServer.global_shader_parameter_set("world_wind", v.wind)
	RenderingServer.global_shader_parameter_set("world_storm", v.storm)
	_weather.set_amounts(v.rain, v.snowfall, v.fireflies, v.wind)


func _lightning(delta: float) -> void:
	_flash = move_toward(_flash, 0.0, delta * 3.2)
	if values.storm > 0.5:
		_next_bolt -= delta
		if _next_bolt <= 0.0:
			_next_bolt = randf_range(4.0, 11.0)
			_flash = 0.18 if Settings.get_value("reduced_flash") else 1.0
			if follow:
				Events.sfx.emit(&"thunder", follow.global_position + Vector3(randf_range(-90, 90), 60, 140))
	sky_material.set_shader_parameter("flash", _flash * _flash)
