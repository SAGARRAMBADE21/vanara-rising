extends Node3D

# Attach to an empty Node3D. Set options before adding it to the live scene.
@export var reduced_flash := false
@export var reduced_detail := false

const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying flat float phase;
float hash(vec2 p) {
    vec3 p3 = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}
float noise_at(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
               mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), f.x), f.y);
}
void vertex() {
    phase = float(INSTANCE_ID) * 17.31;
    mat4 facing = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
                       INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
    VERTEX *= length(MODEL_MATRIX[0].xyz);
    MODELVIEW_MATRIX = VIEW_MATRIX * facing;
}
void fragment() {
    vec2 p = UV * 2.0 - 1.0;
    vec2 q = p * 3.0 + vec2(phase, TIME * 1.3);
    float n = noise_at(q) * 0.56 + noise_at(q * 2.4) * 0.28 + noise_at(q * 5.4) * 0.16;
    float density = clamp(1.0 - dot(p,p) * 1.65 + (n - 0.5) * 1.4, 0.0, 1.0);
    ALBEDO = COLOR.rgb * (0.5 + n);
    ALPHA = COLOR.a * smoothstep(0.0, 0.7, density);
}
"""
static var _cloud_material: ShaderMaterial

func _ready() -> void:
    var smoke := _cloud("Smoke", 7 if reduced_detail else 16, 1.8, 1.7)
    smoke.gravity = Vector3(0.4, 1.45, 0.0)
    smoke.color_ramp = _ramp(Color("53453f00"), Color("504741c0"), Color("72727b00"), 0.34)
    smoke.color_ramp.add_point(0.14, Color("53453f00"))
    var fire := _cloud("Fire", 6 if reduced_detail else 15, 0.68, 1.55)
    fire.sorting_offset = 0.8
    fire.initial_velocity_min = 2.7
    fire.initial_velocity_max = 5.1
    fire.damping_min = 5.5
    fire.damping_max = 8.0
    fire.gravity = Vector3.UP * 3.0
    var core := Color("f89035aa") if reduced_flash else Color("fff7cfff")
    fire.color_ramp = _ramp(core, Color("ff7412ff"), Color("a5290400"), 0.49)
    _sparks()
    if not reduced_flash:
        var light := OmniLight3D.new()
        light.name = "Flash"
        light.light_color = Color("ff9c44")
        light.light_energy = 6.0
        light.omni_range = 6.0
        light.position.y = 0.7
        add_child(light)
        create_tween().tween_property(light, "light_energy", 0.0, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
    # The longest-lived particles last 1.8 seconds. Respect game pause.
    create_tween().tween_interval(2.0).finished.connect(queue_free)

func _ramp(first: Color, middle: Color, last: Color, at: float) -> Gradient:
    var ramp := Gradient.new()
    ramp.offsets = PackedFloat32Array([0.0, at, 1.0])
    ramp.colors = PackedColorArray([first, middle, last])
    return ramp

func _burst(label: String, count: int, seconds: float) -> CPUParticles3D:
    var emitter := CPUParticles3D.new()
    emitter.name = label
    emitter.emitting = false
    emitter.amount = count
    emitter.one_shot = true
    emitter.explosiveness = 1.0
    emitter.lifetime = seconds
    emitter.direction = Vector3.UP
    emitter.spread = 85.0
    emitter.position.y = 0.25
    emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    return emitter

func _cloud(label: String, count: int, seconds: float, size: float) -> CPUParticles3D:
    if _cloud_material == null:
        var shader := Shader.new()
        shader.code = CLOUD_SHADER
        _cloud_material = ShaderMaterial.new()
        _cloud_material.shader = shader
    var quad := QuadMesh.new()
    quad.size = Vector2.ONE * size
    quad.material = _cloud_material
    var emitter := _burst(label, count, seconds)
    emitter.mesh = quad
    emitter.initial_velocity_min = 0.65
    emitter.initial_velocity_max = 1.3
    emitter.scale_amount_min = 0.75
    emitter.scale_amount_max = 1.25
    var growth := Curve.new()
    growth.add_point(Vector2(0.0, 0.44))
    growth.add_point(Vector2(0.32, 0.86))
    growth.add_point(Vector2(1.0, 1.0))
    emitter.scale_amount_curve = growth
    add_child(emitter)
    emitter.emitting = true
    return emitter

func _sparks() -> void:
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.vertex_color_use_as_albedo = true
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
    var streak := BoxMesh.new()
    streak.size = Vector3(0.023, 0.17, 0.023)
    streak.material = mat
    var sparks := _burst("Sparks", 12 if reduced_detail else 46, 0.82)
    sparks.mesh = streak
    sparks.particle_flag_align_y = true
    sparks.initial_velocity_min = 3.0
    sparks.initial_velocity_max = 8.0
    sparks.gravity = Vector3.DOWN * 10.0
    sparks.color_ramp = _ramp(Color("ffd778"), Color("ff8a23"), Color("ff490000"), 0.28)
    add_child(sparks)
    sparks.emitting = true
