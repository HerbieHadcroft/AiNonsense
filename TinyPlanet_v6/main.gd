extends Node3D

# ---- Things you can safely tweak ----
const RADIUS = 40.0        # bigger number = bigger world
const DAY_LENGTH = 600.0   # seconds for a full day and night
const FOREST_TREES = 320
const LONE_TREES = 260
const SHEEP = 18
const RABBITS = 24
const WATER = -0.35

var MOUNTAIN = _place(-14, -10)
var HILL = _place(-6, 11)
var LAKE = _place(8, 2)
var FOREST = _place(9, -13)

var day = 0.6
var sway = []
var clouds = []
var storm = Node3D.new()
var rain = CPUParticles3D.new()
var flash = OmniLight3D.new()
var bow = StandardMaterial3D.new()
var water_look: StandardMaterial3D
const Assets = preload("res://assets.gd")
const TOON = """
void light() {
	vec3 safe = dot(NORMAL, NORMAL) > 0.0001 ? normalize(NORMAL) : vec3(0.0, 1.0, 0.0);
	float n = clamp(dot(safe, LIGHT), 0.0, 1.0) * ATTENUATION;
	DIFFUSE_LIGHT += (smoothstep(0.02, 0.2, n) * 0.6 + smoothstep(0.45, 0.62, n) * 0.4) * LIGHT_COLOR / PI;
}
"""
var storm_dir = _place(-11, -5)
var storm_axis = Vector3(0.3, 0.2, 1.0).normalized()
var rainbow: MeshInstance3D
var grass_looks = []
var pebbles: MultiMesh
var prints = MultiMesh.new()
var next_print = 0
var print_wait = 0.0
var noise = FastNoiseLite.new()
var rng = RandomNumberGenerator.new()
var pivot = Node3D.new()
var camera = Camera3D.new()
var sun = DirectionalLight3D.new()
var env = Environment.new()
var blur = CameraAttributesPractical.new()
var fireflies = Node3D.new()
var animals = []
var zoom = 22.0
var clock = 0.0

func _ready():
	rng.seed = 7  # change this for a different scatter
	noise.seed = 7
	noise.frequency = 0.12
	_make_view()
	_make_ground()
	_make_water()
	_make_plants()
	for item in Assets.LIST:
		if item.shape == "animal":
			for i in item.count:
				_make_animal(item.body, item.face, item.size, item.speed)
	_make_prints()
	_make_fireflies()
	_make_weather()
	_light()

# ---- Shape of the land ----
func _place(x, z):
	return Vector3(x / RADIUS, 1.0, z / RADIUS).normalized()

func _bump(d, centre, size):
	var width = size / RADIUS
	return smoothstep(0.0, 1.0, clampf(1.0 - d.angle_to(centre) / width, 0.0, 1.0))

func _height(d):
	var p = d * RADIUS
	var h = noise.get_noise_3dv(p) * 0.3
	h += _bump(d, HILL, 8.0) * 1.8
	var m = _bump(d, MOUNTAIN, 11.0)
	h += pow(m, 1.7) * 7.0 + m * noise.get_noise_3dv(p * 4.0) * 1.6
	h = lerpf(h, 0.05, smoothstep(0.0, 0.45, _bump(d, LAKE, 12.0)))
	return lerpf(h, -1.6, smoothstep(0.0, 0.7, _bump(d, LAKE, 7.5)))

# The one rule for what the land is, used by colour, plants and footprints
func _ground_type(d, h):
	var patch = noise.get_noise_3dv(d * RADIUS * 1.7)
	if h < WATER:
		return "water"
	if _bump(d, LAKE, 10.5) + patch * 0.15 > 0.1:
		return "sand"
	if h > 4.6 + patch:
		return "snow"
	if h > 2.3 + patch:
		return "rock"
	if patch > 0.28:
		return "soil"
	return "grass"

func _surface(d):
	return d * (RADIUS + _height(d))

# Each corner of the ground stores how much sand, soil, rock and snow it has
func _colour(d, h):
	var weights = {"water": Color(1, 0, 0, 0), "sand": Color(1, 0, 0, 0), "soil": Color(0, 1, 0, 0),
		"rock": Color(0, 0, 1, 0), "snow": Color(0, 0, 0, 1), "grass": Color(0, 0, 0, 0)}
	return weights[_ground_type(d, h)]

func _make_ground():
	var t = (1.0 + sqrt(5.0)) / 2.0
	var points = []
	for v in [[-1,t,0],[1,t,0],[-1,-t,0],[1,-t,0],[0,-1,t],[0,1,t],[0,-1,-t],[0,1,-t],[t,0,-1],[t,0,1],[-t,0,-1],[-t,0,1]]:
		points.append(Vector3(v[0], v[1], v[2]).normalized())
	var faces = [[0,11,5],[0,5,1],[0,1,7],[0,7,10],[0,10,11],[1,5,9],[5,11,4],[11,10,2],[10,7,6],[7,1,8],[3,9,4],[3,4,2],[3,2,6],[3,6,8],[3,8,9],[4,9,5],[2,4,11],[6,2,10],[8,6,7],[9,8,1]]
	for level in 6:
		var cache = {}
		var next = []
		for f in faces:
			var a = _middle(f[0], f[1], points, cache)
			var b = _middle(f[1], f[2], points, cache)
			var c = _middle(f[2], f[0], points, cache)
			next.append_array([[f[0],a,c], [f[1],b,a], [f[2],c,b], [a,b,c]])
		faces = next
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d in points:
		var h = _height(d)
		st.set_color(_colour(d, h))
		st.add_vertex(d * (RADIUS + h))
	for f in faces:
		st.add_index(f[0])
		st.add_index(f[2])
		st.add_index(f[1])
	st.generate_normals()
	var ground = MeshInstance3D.new()
	ground.mesh = st.commit()
	var look = _look("""
varying vec3 pos;
varying vec4 land;
void vertex() {
	pos = VERTEX;
	land = COLOR;
}
float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1) * 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float vn(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
// detail that fades out before it can shimmer
float detail(float freq) {
	float blur = clamp(length(fwidth(pos)) * freq, 0.0, 1.0);
	return mix(vn(pos * freq), 0.5, blur);
}
void fragment() {
	float big = vn(pos * 0.2);
	float mid = detail(1.3);
	float fine = detail(5.0);
	float tiny = detail(17.0);
	vec3 col = mix(vec3(0.07, 0.19, 0.015), vec3(0.2, 0.36, 0.035), smoothstep(0.25, 0.75, big * 0.6 + mid * 0.4));
	col = mix(col, vec3(0.3, 0.42, 0.07), smoothstep(0.55, 0.8, fine) * 0.5);
	vec3 sand = mix(vec3(0.62, 0.43, 0.2), vec3(0.8, 0.62, 0.34), mid);
	sand *= 0.95 + 0.08 * sin(pos.x * 5.0 + pos.z * 3.0 + big * 14.0);
	vec3 soil = mix(vec3(0.17, 0.08, 0.03), vec3(0.33, 0.18, 0.07), mid);
	soil = mix(soil, vec3(0.42, 0.31, 0.19), smoothstep(0.66, 0.72, fine));
	vec3 rock = mix(vec3(0.13, 0.11, 0.1), vec3(0.34, 0.29, 0.24), smoothstep(0.3, 0.7, vn(pos * vec3(0.8, 3.0, 0.8)) * 0.6 + mid * 0.4));
	col = mix(col, sand, smoothstep(0.25, 0.75, land.r + (mid - 0.5) * 0.4));
	col = mix(col, soil, smoothstep(0.25, 0.75, land.g + (mid - 0.5) * 0.6));
	col = mix(col, rock, smoothstep(0.25, 0.75, land.b + (mid - 0.5) * 0.4));
	col = mix(col, vec3(0.82, 0.86, 0.95), smoothstep(0.25, 0.75, land.a + (mid - 0.5) * 0.4));
	ALBEDO = col * (0.9 + 0.2 * tiny);
	ROUGHNESS = 0.95;
	float bump = mid * 0.06 + fine * 0.035 + tiny * 0.008;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2));
}
""")
	ground.material_override = look
	add_child(ground)

func _middle(i, j, points, cache):
	var key = Vector2i(mini(i, j), maxi(i, j))
	if not cache.has(key):
		cache[key] = points.size()
		points.append((points[i] + points[j]).normalized())
	return cache[key]

func _paint(colour, use_vertex = false):
	var m = StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 0.95
	m.vertex_color_use_as_albedo = use_vertex
	m.vertex_color_is_srgb = use_vertex
	return m

func _ball(radius, material, segments = 32):
	var mesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = int(segments / 2.0)
	mesh.material = material
	return mesh

func _cone(bottom, top, height, material):
	var mesh = CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = 32
	mesh.material = material
	return mesh

func _part(parent, mesh, at):
	var node = MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	parent.add_child(node)
	return node

func _make_water():
	water_look = _paint(Color(0.12, 0.38, 0.52, 0.85))
	water_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_look.roughness = 0.06
	water_look.metallic = 0.3
	var ripples = NoiseTexture2D.new()
	ripples.seamless = true
	ripples.as_normal_map = true
	ripples.noise = FastNoiseLite.new()
	water_look.normal_enabled = true
	water_look.normal_texture = ripples
	water_look.normal_scale = 0.35
	water_look.uv1_scale = Vector3(60, 30, 1)
	_part(self, _ball(RADIUS + WATER, water_look, 200), Vector3.ZERO)

# ---- Trees, grass and rocks ----
func _near(centre, spread):
	var offset = Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * spread
	return (centre + offset).normalized()

func _upright(up):
	var side = up.cross(Vector3.FORWARD)
	if side.length() < 0.1:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	return Basis(side, up, side.cross(up))

func _spots(count, near, grounds):
	var centres = {"forest": [FOREST, 6.0], "mountain": [MOUNTAIN, 7.0], "lake": [LAKE, 6.0]}
	var list = []
	var tries = 0
	while list.size() < count and tries < count * 8:
		tries += 1
		var d = _near(Vector3.ZERO, 1.0)
		if near != "any" and (near != "mountain" or tries % 4 > 0):
			d = _near(centres[near][0], centres[near][1])
		var h = _height(d)
		if _ground_type(d, h) in grounds:
			var tall = clampf(1.0 + noise.get_noise_3dv(d * RADIUS * 2.5) * 2.0, 0.5, 1.8)
			var turn = Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(1, tall, 1) * rng.randf_range(0.75, 1.25))
			list.append(Transform3D(_upright(d) * turn, d * (RADIUS + h)))
	return list

func _scatter(mesh, spots, lift, colours, shadows = true):
	var multi = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = spots.size()
	for i in spots.size():
		multi.set_instance_transform(i, spots[i].translated_local(Vector3(0, lift, 0)))
		multi.set_instance_color(i, colours[rng.randi() % colours.size()])
	var node = MultiMeshInstance3D.new()
	node.multimesh = multi
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _look(code):
	var shader = Shader.new()
	shader.code = "shader_type spatial;\nrender_mode cull_disabled;\n" + code + TOON
	var m = ShaderMaterial.new()
	m.shader = shader
	return m

func _windy(height, strength, base):
	var m = _look("""
uniform float height;
uniform float strength;
uniform float base;
uniform float gust = 1.0;
uniform vec3 wind = vec3(1.0, 0.0, 0.0);
uniform vec4 pushers[48];
void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float k = clamp((VERTEX.y + base) / height, 0.0, 1.0);
	k *= k;
	float wave = sin(TIME * 1.8 - dot(root, wind) * 0.5) + 0.35 * sin(TIME * 4.0 + root.x + root.z);
	vec3 off = wind * (wave + 0.6) * strength * gust;
	for (int i = 0; i < 48; i++) {
		vec3 away = root - pushers[i].xyz;
		float f = clamp(1.0 - length(away) / max(pushers[i].w, 0.001), 0.0, 1.0);
		off += normalize(away + vec3(0.001)) * f * 0.5;
	}
	VERTEX += inverse(mat3(MODEL_MATRIX)) * (off * k);
}
void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (0.65 + 0.7 * clamp(UV.y, 0.0, 1.0));
	ROUGHNESS = 1.0;
}
""")
	m.set_shader_parameter("height", height)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("base", base)
	sway.append(m)
	return m

func _blades(count, spread, width, tall, material):
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var root = Vector3(rng.randf_range(-spread, spread), 0, rng.randf_range(-spread, spread))
		var side = Vector3(width, 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
		var h = tall * rng.randf_range(0.6, 1.2)
		var mid = root + Vector3(side.z, h * 0.65, -side.x)
		var tip = root + Vector3(side.z * 4.0, h, -side.x * 4.0)
		var l = [root - side, 0.0]
		var r = [root + side, 0.0]
		var ml = [mid - side * 0.6, 0.65]
		var mr = [mid + side * 0.6, 0.65]
		for v in [l, r, mr, l, mr, ml, ml, mr, [tip, 1.0]]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0, v[1]))
			st.add_vertex(v[0])
	var mesh = st.commit()
	mesh.surface_set_material(0, material)
	return mesh

func _lumpy(size, squash, material, detail = 48):
	var sphere = SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = detail
	sphere.rings = int(detail / 2.0)
	var data = sphere.get_mesh_arrays()
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in data[Mesh.ARRAY_VERTEX]:
		var n = v.normalized()
		var groove = pow(1.0 - absf(noise.get_noise_3dv(n * 18.0)), 8.0)
		var r = 1.0 + noise.get_noise_3dv(n * 9.0) * 0.6 - groove * 0.15
		st.add_vertex(n * r * size * Vector3(1, squash, 1))
	var verts = data[Mesh.ARRAY_VERTEX]
	var index = data[Mesh.ARRAY_INDEX]
	for i in range(0, index.size(), 3):
		if (verts[index[i + 1]] - verts[index[i]]).cross(verts[index[i + 2]] - verts[index[i]]).length() > 0.00001:
			for j in 3:
				st.add_index(index[i + j])
	st.generate_normals()
	var mesh = st.commit()
	mesh.surface_set_material(0, material)
	return mesh

# Put models/<asset id>.glb in the project and it is used instead of the built-in shape
func _load_model(id):
	var path = "res://models/" + id + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var scene = load(path).instantiate()
	var found = scene.find_children("*", "MeshInstance3D", true, false)
	var mesh = found[0].mesh if found.size() > 0 else null
	scene.free()
	return mesh

func _make_plants():
	var bark = _paint(Color(0.34, 0.22, 0.13))
	bark.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	for item in Assets.LIST:
		if item.shape in ["animal", "terrain"]:
			continue
		var spots = _spots(item.count, item.near, item.ground)
		var model = _load_model(item.id)
		if model:
			var sized = []
			for t in spots:
				sized.append(t * Transform3D(Basis.from_scale(Vector3.ONE * item.get("scale", 1.0)), Vector3.ZERO))
			_scatter(model, sized, 0.0, [Color.WHITE])
			if item.id == "pebble":
				pebbles = get_child(get_child_count() - 1).multimesh
			continue
		match item.shape:
			"tuft":
				var m = _windy(0.4, 0.1, 0.0)
				grass_looks.append(m)
				_scatter(_blades(6, 0.17, 0.035, 0.4, m), spots, 0.0, [Color(0.38, 0.6, 0.16), Color(0.48, 0.68, 0.18), Color(0.6, 0.66, 0.24)], false)
			"reed":
				_scatter(_blades(8, 0.2, 0.03, 1.0, _windy(1.0, 0.18, 0.0)), spots, 0.0, [Color(0.55, 0.62, 0.25), Color(0.68, 0.6, 0.3)])
			"pine":
				_scatter(_cone(0.13, 0.08, 1.0, bark), spots, 0.4, [Color.WHITE])
				var greens = [Color(0.16, 0.4, 0.2), Color(0.24, 0.48, 0.2)]
				_scatter(_cone(0.65, 0.0, 1.2, _windy(1.2, 0.05, 0.6)), spots, 1.15, greens)
				_scatter(_cone(0.45, 0.0, 1.0, _windy(1.0, 0.1, 0.5)), spots, 1.75, greens)
			"oak":
				_scatter(_cone(0.17, 0.1, 1.1, bark), spots, 0.45, [Color.WHITE])
				_scatter(_lumpy(0.75, 0.85, _windy(1.5, 0.08, 0.75)), spots, 1.35, [Color(0.36, 0.58, 0.16), Color(0.52, 0.66, 0.16), Color(0.82, 0.55, 0.14)])
			"flower":
				_scatter(_lumpy(0.07, 0.6, _windy(0.4, 0.1, 0.25), 12), spots, 0.28, [Color(1, 0.85, 0.25), Color(1, 0.55, 0.7), Color.WHITE], false)
			"rock":
				var stone = _paint(Color.WHITE, true)
				stone.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				_scatter(_lumpy(0.45, 0.75, stone), spots, 0.05, [Color(0.55, 0.52, 0.48), Color(0.45, 0.43, 0.42)])
			"pebble":
				var stone = _paint(Color.WHITE, true)
				_scatter(_lumpy(0.09, 0.6, stone, 16), spots, 0.04, [Color(0.6, 0.56, 0.5), Color(0.42, 0.4, 0.38)])
				pebbles = get_child(get_child_count() - 1).multimesh

# ---- Weather ----
func _cloud(parent, colour, height, wide):
	var m = _paint(colour)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 6.0
	m.distance_fade_max_distance = 18.0
	var puff = _ball(1.0, m, 24)
	var solid = _ball(0.8, _paint(Color.WHITE), 8)
	for i in 9:
		var at = Vector3(rng.randf_range(-wide, wide), height + rng.randf_range(-0.3, 0.3), rng.randf_range(-wide, wide) * 0.6)
		var size = Vector3.ONE * rng.randf_range(0.7, 1.4)
		var seen = _part(parent, puff, at)
		seen.scale = size * Vector3(1.2, 0.7, 1.2)
		seen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shade = _part(parent, solid, at)
		shade.scale = size
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	return m

var roam = {}
var local = {}
var local_id = -1

func _make_weather():
	for i in 35:
		var cloud = Node3D.new()
		add_child(cloud)
		var holder = Node3D.new()
		cloud.add_child(holder)
		cloud.basis = _upright(_near(Vector3.ZERO, 1.0))
		_cloud(holder, Color(1, 1, 1, 0.45), RADIUS + 10.0, 2.2)
		clouds.append(cloud)
	roam = _make_shower()
	local = _make_shower()
	flash.light_color = Color(0.75, 0.82, 1.0)
	flash.omni_range = 22.0
	flash.position.y = 7.0
	flash.light_energy = 0.0
	roam.root.add_child(flash)
	_make_rainbow()

func _make_shower():
	var root = Node3D.new()
	add_child(root)
	var cloud = Node3D.new()
	cloud.position.y = 9.0
	root.add_child(cloud)
	var mist = _cloud(cloud, Color(0.42, 0.46, 0.56, 0.0), 0.0, 3.0)
	var wet = _paint(Color(0.75, 0.85, 1.0, 0.0))
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var drop = CylinderMesh.new()
	drop.top_radius = 0.008
	drop.bottom_radius = 0.014
	drop.height = 0.4
	drop.material = wet
	var fall = CPUParticles3D.new()
	fall.mesh = drop
	fall.amount = 900
	fall.lifetime = 0.75
	fall.local_coords = true
	fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fall.emission_box_extents = Vector3(3.0, 0.3, 2.2)
	fall.direction = Vector3.DOWN
	fall.spread = 2.0
	fall.gravity = Vector3.ZERO
	fall.initial_velocity_min = 11.0
	fall.initial_velocity_max = 12.0
	fall.position.y = 8.5
	root.add_child(fall)
	return {"root": root, "cloud": cloud, "mist": mist, "wet": wet, "fall": fall}

func _set_shower(shower, gathered, falling):
	shower.cloud.visible = gathered > 0.01
	shower.cloud.scale = Vector3.ONE * lerpf(0.3, 1.0, gathered)
	shower.mist.albedo_color.a = 0.75 * gathered
	shower.wet.albedo_color.a = 0.5 * falling
	shower.fall.emitting = falling > 0.01

func _make_rainbow():
	var colours = [Color.RED, Color.ORANGE, Color.YELLOW, Color.GREEN, Color.DEEP_SKY_BLUE, Color.BLUE, Color.PURPLE]
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in 7:
		var outer = 7.0 - band * 0.22
		st.set_color(colours[band])
		for i in 48:
			var a = PI * i / 48.0
			var b = PI * (i + 1) / 48.0
			for corner in [[a, outer], [b, outer], [b, outer - 0.22], [a, outer], [b, outer - 0.22], [a, outer - 0.22]]:
				st.add_vertex(Vector3(cos(corner[0]), sin(corner[0]), 0) * corner[1])
	bow.vertex_color_use_as_albedo = true
	bow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bow.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node = _part(self, st.commit(), Vector3.ZERO)
	node.material_override = bow
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rainbow = node

func _weather(delta):
	for cloud in clouds:
		cloud.rotate(Vector3(0.3, 0.2, 1.0).normalized(), delta * 0.006)
	# The roaming storm: drifts about, building and fading slowly
	storm_axis = storm_axis.rotated(storm_dir, delta * 0.12 * sin(clock * 0.13)).normalized()
	storm_dir = storm_dir.rotated(storm_axis, delta * 1.6 / RADIUS).normalized()
	roam.root.transform = Transform3D(_upright(storm_dir), storm_dir * RADIUS)
	var strength = smoothstep(-0.6, 0.5, sin(clock * TAU / 190.0 + 1.0))
	_set_shower(roam, strength, smoothstep(0.4, 0.9, strength))
	if strength > 0.9 and rng.randf() < delta * 0.05:
		flash.light_energy = 7.0
	flash.light_energy = move_toward(flash.light_energy, 0.0, delta * 30.0)
	# A still shower: forms somewhere in view, rains, clears, leaves a rainbow
	var time = clock + 10.0
	var t = fmod(time, 150.0)
	if int(time / 150.0) != local_id:
		local_id = int(time / 150.0)
		var spot = (pivot.basis * Vector3(rng.randf_range(-0.25, 0.25), 1.0, rng.randf_range(-0.3, 0.05))).normalized()
		local.root.transform = Transform3D(_upright(spot), spot * RADIUS)
		var face = (pivot.basis.z - spot * pivot.basis.z.dot(spot)).normalized()
		var at = (spot - face * 3.0 / RADIUS).normalized()
		face = (face - at * face.dot(at)).normalized()
		rainbow.transform = Transform3D(Basis(at.cross(face), at, face), at * (RADIUS - 0.5))
	_set_shower(local, smoothstep(0.0, 25.0, t) * (1.0 - smoothstep(75.0, 105.0, t)),
		smoothstep(18.0, 35.0, t) * (1.0 - smoothstep(60.0, 82.0, t)))
	var daylight = 1.0 if day < 0.7 else 0.0
	bow.albedo_color.a = 0.32 * daylight * smoothstep(55.0, 75.0, t) * (1.0 - smoothstep(110.0, 140.0, t))
	var gust = 1.0 + 0.6 * sin(clock * 0.11) + 0.3 * sin(clock * 0.047)
	for m in sway:
		m.set_shader_parameter("gust", gust)
		m.set_shader_parameter("wind", Vector3(cos(clock * 0.03), 0.0, sin(clock * 0.03)))
	water_look.uv1_offset += Vector3(0.02, 0.01, 0) * delta * gust

# ---- Animals ----
func _blob(parent, material, at, shape):
	var node = _part(parent, _ball(0.5, material), at)
	node.scale = shape
	return node

func _make_animal(body, face, size, speed):
	var node = Node3D.new()
	add_child(node)
	var model = Node3D.new()
	model.scale = Vector3.ONE * size
	node.add_child(model)
	var coat = _paint(body)
	coat.rim_enabled = true
	coat.rim = 0.4
	var skin = _paint(face)
	var black = _paint(Color(0.03, 0.02, 0.02))
	black.roughness = 0.1
	var shine = _paint(Color.WHITE)
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var pink = _paint(Color(1.0, 0.55, 0.6))
	var sheep = size > 0.6
	var head = Vector3(0, 0.75, -0.42)
	_blob(model, coat, Vector3(0, 0.48, 0.05), Vector3(0.78, 0.68, 0.95))
	_blob(model, skin, head, Vector3(0.5, 0.46, 0.44))
	_blob(model, coat, Vector3(0, 0.55, 0.55), Vector3.ONE * 0.26)
	for x in [-1.0, 1.0]:
		_blob(model, black, head + Vector3(x * 0.12, 0.04, -0.19), Vector3.ONE * 0.1)
		_blob(model, shine, head + Vector3(x * 0.1, 0.07, -0.235), Vector3.ONE * 0.032)
		_blob(model, pink, head + Vector3(x * 0.17, -0.07, -0.16), Vector3(0.1, 0.06, 0.05))
		for z in [-0.22, 0.28]:
			_blob(model, skin, Vector3(x * 0.2, 0.14, z), Vector3(0.18, 0.3, 0.2))
		if sheep:
			var ear = _blob(model, skin, head + Vector3(x * 0.3, 0.04, 0.05), Vector3(0.28, 0.12, 0.16))
			ear.rotation.z = -x * 0.4
		else:
			var ear = _blob(model, coat, head + Vector3(x * 0.12, 0.38, 0.05), Vector3(0.16, 0.55, 0.1))
			ear.rotation.z = -x * 0.2
			var inner = _blob(model, pink, head + Vector3(x * 0.125, 0.38, 0.0), Vector3(0.08, 0.4, 0.04))
			inner.rotation.z = -x * 0.2
	_blob(model, pink, head + Vector3(0, -0.04, -0.225), Vector3(0.08, 0.055, 0.05))
	if sheep:
		for i in 26:
			var out = Vector3(rng.randfn(), absf(rng.randfn()), rng.randfn()).normalized()
			_blob(model, coat, Vector3(0, 0.5, 0.07) + out * Vector3(0.34, 0.3, 0.42), Vector3.ONE * rng.randf_range(0.24, 0.34))
		for i in 5:
			_blob(model, coat, head + Vector3((i - 2) * 0.08, 0.22, -0.02), Vector3.ONE * 0.17)
	var d = _near(LAKE.slerp(HILL, rng.randf()), 0.2)
	while _height(d) < 0.0:
		d = _near(HILL, 0.3)
	var heading = _upright(d).x.rotated(d, rng.randf() * TAU)
	animals.append({"node": node, "dir": d, "heading": heading, "speed": speed, "timer": rng.randf() * 4.0, "walking": false})

func _make_prints():
	var disc = _cone(0.09, 0.09, 0.01, _paint(Color(0.3, 0.2, 0.12)))
	prints.transform_format = MultiMesh.TRANSFORM_3D
	prints.mesh = disc
	prints.instance_count = 900
	prints.visible_instance_count = 0
	var node = MultiMeshInstance3D.new()
	node.multimesh = prints
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _touch_ground(a, leave_print):
	var here = _surface(a.dir)
	if leave_print and _ground_type(a.dir, _height(a.dir)) in ["sand", "soil", "snow"]:
		prints.set_instance_transform(next_print, Transform3D(_upright(a.dir), here + a.dir * 0.01))
		next_print = (next_print + 1) % prints.instance_count
		prints.visible_instance_count = maxi(prints.visible_instance_count, next_print)
	for i in pebbles.instance_count:
		var t = pebbles.get_instance_transform(i)
		if t.origin.distance_squared_to(here) < 0.16:
			var d = (t.origin + a.heading * 0.5).normalized()
			if _height(d) > WATER:
				pebbles.set_instance_transform(i, Transform3D(_upright(d), _surface(d) + d * 0.04))

func _move_animals(delta):
	print_wait -= delta
	var stepping = print_wait < 0.0
	if stepping:
		print_wait = 0.4
	for a in animals:
		a.timer -= delta
		if a.timer < 0.0:
			a.timer = rng.randf_range(2.0, 6.0)
			a.walking = not a.walking
			a.heading = a.heading.rotated(a.dir, rng.randf_range(-1.5, 1.5))
		var hop = 0.0
		if a.walking:
			var axis = a.dir.cross(a.heading).normalized()
			var angle = a.speed * delta / RADIUS
			var ahead = a.dir.rotated(axis, 0.6 / RADIUS)
			if _height(ahead) < 0.0 or _height(ahead) > 2.2:
				a.heading = -a.heading
			else:
				a.dir = a.dir.rotated(axis, angle).normalized()
				a.heading = a.heading.rotated(axis, angle)
				hop = absf(sin(clock * a.speed * 8.0)) * 0.08
				_touch_ground(a, stepping)
		a.heading = (a.heading - a.dir * a.heading.dot(a.dir)).normalized()
		var back = -a.heading
		a.node.transform = Transform3D(Basis(a.dir.cross(back), a.dir, back), _surface(a.dir) + a.dir * hop)

# ---- Camera and light ----
func _make_view():
	add_child(pivot)
	pivot.add_child(camera)
	pivot.add_child(sun)
	camera.fov = 55.0
	blur.dof_blur_near_enabled = true
	blur.dof_blur_far_enabled = true
	blur.dof_blur_amount = 0.05
	# depth blur removed: it looked grainy up close
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 80.0
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = false
	var world = WorldEnvironment.new()
	world.environment = env
	add_child(world)

func _light():
	var dawn = [0.0, Color(0.85, 0.66, 0.68), Color(1.0, 0.75, 0.6), 1.0, Color(0.55, 0.52, 0.72), Vector3(-18, -65, 0)]
	var noon = [0.2, Color(0.52, 0.73, 0.94), Color(1.0, 0.95, 0.86), 1.35, Color(0.55, 0.66, 0.85), Vector3(-60, -10, 0)]
	var late = [0.5, Color(0.6, 0.76, 0.92), Color(1.0, 0.9, 0.72), 1.35, Color(0.55, 0.62, 0.82), Vector3(-45, 40, 0)]
	var dusk = [0.65, Color(0.93, 0.56, 0.42), Color(1.0, 0.6, 0.32), 1.6, Color(0.5, 0.4, 0.65), Vector3(-18, 70, 0)]
	var night = [0.77, Color(0.025, 0.045, 0.11), Color(0.45, 0.58, 1.0), 0.35, Color(0.13, 0.17, 0.34), Vector3(-45, 30, 0)]
	var late_night = night.duplicate()
	late_night[0] = 0.94
	var end = dawn.duplicate()
	end[0] = 1.0
	var keys = [dawn, noon, late, dusk, night, late_night, end]
	for i in keys.size() - 1:
		var a = keys[i]
		var b = keys[i + 1]
		if day >= a[0] and day <= b[0]:
			var f = smoothstep(a[0], b[0], day)
			env.background_color = a[1].lerp(b[1], f)
			sun.light_color = a[2].lerp(b[2], f)
			sun.light_energy = lerpf(a[3], b[3], f)
			env.ambient_light_color = a[4].lerp(b[4], f)
			env.ambient_light_energy = 0.65
			sun.rotation_degrees = a[5].lerp(b[5], f)
	fireflies.visible = day > 0.72 and day < 0.96

func _make_fireflies():
	add_child(fireflies)
	var m = _paint(Color(1.0, 0.85, 0.35))
	m.emission_enabled = true
	m.emission = Color(1.0, 0.75, 0.25)
	m.emission_energy_multiplier = 4.0
	var mesh = _ball(0.05, m, 6)
	for i in 80:
		var d = _near(FOREST if i % 2 == 0 else LAKE, 0.1)
		_part(fireflies, mesh, d * (RADIUS + maxf(_height(d), WATER) + rng.randf_range(0.4, 1.6)))

func _process(delta):
	clock += delta
	var speed = 8.0 if Input.is_key_pressed(KEY_T) else 1.0
	day = fmod(day + delta * speed / DAY_LENGTH, 1.0)
	_light()
	_weather(delta)
	var turn = delta * 0.35
	if Input.is_key_pressed(KEY_W): pivot.rotate_object_local(Vector3.RIGHT, -turn)
	if Input.is_key_pressed(KEY_S): pivot.rotate_object_local(Vector3.RIGHT, turn)
	if Input.is_key_pressed(KEY_A): pivot.rotate_object_local(Vector3.BACK, turn)
	if Input.is_key_pressed(KEY_D): pivot.rotate_object_local(Vector3.BACK, -turn)
	if Input.is_key_pressed(KEY_Q): pivot.rotate_object_local(Vector3.UP, turn)
	if Input.is_key_pressed(KEY_E): pivot.rotate_object_local(Vector3.UP, -turn)
	pivot.orthonormalize()
	var focus = Vector3(0, RADIUS, 0)
	var at = focus + Vector3(0, cos(0.87), sin(0.87)) * zoom
	camera.transform = Transform3D(Basis.looking_at(focus - at, Vector3.UP), at)
	blur.dof_blur_near_distance = zoom * 0.6
	blur.dof_blur_near_transition = 5.0
	blur.dof_blur_far_distance = zoom + 14.0
	blur.dof_blur_far_transition = 12.0
	_move_animals(delta)
	var pushers = []
	for a in animals:
		pushers.append(Vector4(a.node.position.x, a.node.position.y, a.node.position.z, 0.9))
	for m in grass_looks:
		m.set_shader_parameter("pushers", pushers)
	for i in fireflies.get_child_count():
		var fly = fireflies.get_child(i)
		fly.position += Vector3(sin(clock + i), cos(clock * 1.3 + i), sin(clock * 0.7 + i)) * delta * 0.3

func _unhandled_input(event):
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var k = zoom * 0.000028
		pivot.rotate_object_local(Vector3.BACK, event.relative.x * k)
		pivot.rotate_object_local(Vector3.RIGHT, -event.relative.y * k)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = maxf(zoom - 2.0, 12.0)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = minf(zoom + 2.0, 32.0)
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_R: get_tree().reload_current_scene()
		if event.keycode == KEY_1: day = 0.3
		if event.keycode == KEY_2: day = 0.65
		if event.keycode == KEY_3: day = 0.8

