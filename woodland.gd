extends Node3D

# All geometry and materials are authored here. No imported third-party art.
const HALF := 37
const STEP := 1.0
var rng := RandomNumberGenerator.new()
var mats: Dictionary = {}
var camera: Camera3D
var player: CharacterBody3D
var arm: SpringArm3D
var pivot: Node3D
var view_pitch: Node3D
var yaw: float = 0.0
var pitch: float = -0.24
var touch_move: int = -1
var touch_look: int = -1
var touch_origin: Vector2
var stick: Vector2 = Vector2.ZERO
var preview: bool = false
var mesh_cache: Dictionary = {}
var world_root: Node3D
var stats := {"trees":0,"grass":0,"flowers":0,"cottages":0}
var overlay: CanvasLayer

func _ready() -> void:
	rng.seed = 428112
	preview = "--capture" in OS.get_cmdline_user_args() or "--smoke" in OS.get_cmdline_user_args()
	world_root = Node3D.new()
	world_root.name = "OriginalWoodland"
	add_child(world_root)
	setup_materials()
	setup_sky()
	build_terrain()
	build_stream()
	build_cottage(Vector2(-8,-6), 0.12, 1.0)
	build_cottage(Vector2(9,-14), -0.40, 0.9)
	build_cottage(Vector2(-9,-21), 0.22, 0.85)
	build_bridge()
	build_forest()
	build_grass()
	build_details()
	if preview:
		camera = Camera3D.new()
		camera.fov = 62.0
		camera.far = 180.0
		add_child(camera)
		camera.current = true
		call_deferred("capture_or_smoke")
	else:
		setup_player()
		setup_overlay()

func sample_range(lo: float, hi: float) -> float:
	return rng.randf_range(lo,hi)

func path_x(z: float) -> float:
	return 2.0 * sin(z * 0.12)

func stream_z(x: float) -> float:
	return 7.0 + 1.4 * sin(x * 0.15)

func ground(x: float, z: float) -> float:
	var base := 0.40 + 0.34*sin(x*0.14+z*0.10) + 0.22*cos(z*0.21-x*0.16)
	var edge := smoothstep(23.0,37.0,maxf(absf(x),absf(z)))
	var river := 1.0-smoothstep(1.35,3.15,absf(z-stream_z(x)))
	return base + edge * (3.0 + 0.8*sin(x*0.23+z*0.19)) - river * 1.40

func make_mat(color: Color, rough: float = 0.88, emissive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 0.7
	return m

func setup_materials() -> void:
	for data in [
		["bark","#64442d"],["bark_light","#886044"],["root","#735137"],
		["leaf1","#365d35"],["leaf2","#52733b"],["leaf3","#6b8949"],["leaf4","#294c37"],
		["wood","#996b42"],["beam","#5c3a27"],["roof","#644931"],["roof2","#87633c"],
		["plaster","#e1c694"],["door","#754a33"],["stone","#85877a"],["stone2","#a1a18d"],
		["window","#f6d28a"],["flower","#e8d693"],["flower2","#c3a8d8"],["mushroom","#bc7657"],
		["tunic","#447e4b"],["skin","#d5aa7c"],["boots","#51412e"]
	]:
		mats[data[0]] = make_mat(Color(data[1]),0.87,data[0]=="window")
	for key in ["leaf1","leaf2","leaf3","leaf4","bark","bark_light","roof","roof2"]:
		var textured := ShaderMaterial.new()
		textured.shader = preload("res://surface_detail.gdshader")
		var original := mats[key] as StandardMaterial3D
		textured.set_shader_parameter("base_color",original.albedo_color)
		textured.set_shader_parameter("bark_style",key.begins_with("bark"))
		textured.set_shader_parameter("roof_style",key.begins_with("roof"))
		mats[key]=textured

func setup_sky() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#5595c2")
	sm.sky_horizon_color = Color("#c0d6cf")
	sm.ground_horizon_color = Color("#c9d5b7")
	sm.ground_bottom_color = Color("#75886e")
	sm.sun_angle_max = 12.0
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d3dfda")
	env.ambient_light_energy = 0.42
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color("#9db5a9")
	env.fog_density = 0.008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-33,0)
	sun.light_color = Color("#ffefcf")
	sun.light_energy = 0.72
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 62.0
	sun.shadow_bias = 0.07
	sun.shadow_normal_bias = 1.0
	add_child(sun)

func mesh_instance(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = material
	parent.add_child(n)
	n.position = at
	return n

func box(parent: Node3D, size: Vector3, at: Vector3, mat: String) -> MeshInstance3D:
	var key := "box" + str(size)
	if not mesh_cache.has(key):
		var m := BoxMesh.new()
		m.size = size
		mesh_cache[key] = m
	return mesh_instance(parent,mesh_cache[key],mats[mat],at)

func solid(n: MeshInstance3D) -> void:
	n.create_trimesh_collision()

func limb(parent: Node3D, a: Vector3, b: Vector3, r1: float, r2: float, mat: String) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.bottom_radius = r1
	m.top_radius = r2
	m.height = a.distance_to(b)
	m.radial_segments = 7
	m.rings = 1
	var n := mesh_instance(parent,m,mats[mat],(a+b)*0.5)
	n.quaternion = Quaternion(Vector3.UP,(b-a).normalized())
	return n

func blob(parent: Node3D, at: Vector3, size: Vector3, mat: String) -> MeshInstance3D:
	if not mesh_cache.has("blob"):
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = 9
		m.rings = 5
		mesh_cache["blob"] = m
	var n := mesh_instance(parent,mesh_cache["blob"],mats[mat],at)
	n.scale = size
	n.rotation.y = sample_range(0.0,TAU)
	return n

func build_terrain() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-HALF,HALF):
		for z in range(-HALF,HALF):
			var a := Vector3(x,ground(x,z),z)
			var b := Vector3(x+STEP,ground(x+STEP,z),z)
			var c := Vector3(x+STEP,ground(x+STEP,z+STEP),z+STEP)
			var d := Vector3(x,ground(x,z+STEP),z+STEP)
			for v in [a,b,c,a,c,d]:
				surface.add_vertex(v)
	surface.index()
	surface.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://ground.gdshader")
	var terrain := mesh_instance(world_root,surface.commit(),mat,Vector3.ZERO)
	terrain.name = "WalkableTerrain"
	solid(terrain)

func build_stream() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-HALF,HALF):
		var a := Vector3(x,-0.28,stream_z(x)-1.85)
		var b := Vector3(x+1,-0.28,stream_z(x+1)-1.85)
		var c := Vector3(x+1,-0.28,stream_z(x+1)+1.85)
		var d := Vector3(x,-0.28,stream_z(x)+1.85)
		for v in [a,b,c,a,c,d]:
			surface.add_vertex(v)
	surface.index()
	surface.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://water.gdshader")
	mesh_instance(world_root,surface.commit(),mat,Vector3.ZERO)

func roof_mesh(w: float, d: float, h: float, overhang: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := w/2+overhang
	var z := d/2+overhang
	var a := Vector3(-x,0,-z)
	var b := Vector3(x,0,-z)
	var c := Vector3(x,0,z)
	var e := Vector3(-x,0,z)
	var r := Vector3(0,h,-z)
	var s := Vector3(0,h,z)
	for v in [a,r,s,a,s,e,b,c,s,b,s,r,a,b,r,e,s,c]:
		st.add_vertex(v)
	st.generate_normals()
	return st.commit()

func build_cottage(p: Vector2, angle: float, size: float) -> void:
	var house := Node3D.new()
	world_root.add_child(house)
	house.position = Vector3(p.x,ground(p.x,p.y),p.y)
	house.rotation.y = angle
	house.scale = Vector3.ONE * size
	var w := 5.0
	var d := 4.3
	var h := 3.0
	solid(box(house,Vector3(w+0.3,0.35,d+0.3),Vector3(0,0.10,0),"stone"))
	solid(box(house,Vector3(w,h,d),Vector3(0,1.65,0),"plaster"))
	var roof := mesh_instance(house,roof_mesh(w,d,2.0,0.48),mats["roof"],Vector3(0,3.10,0))
	solid(roof)
	for side in [-1.0,1.0]:
		for z in [-d/2,d/2]:
			box(house,Vector3(0.17,h+0.1,0.19),Vector3(side*w/2,1.65,z),"beam")
		box(house,Vector3(0.16,0.19,d+0.2),Vector3(side*w/2,2.94,0),"beam")
		box(house,Vector3(0.16,0.17,d+0.2),Vector3(side*w/2,0.43,0),"beam")
		for i in range(1,7):
			var t := i/7.0
			var stripe := box(house,Vector3(0.075,0.08,d+0.98),Vector3(side*(w/2+0.48)*t,3.16+2.0*(1.0-t),0),"roof2")
			stripe.rotation.z = -side*atan2(2.0,w/2+0.48)
	for z in [-d/2,d/2]:
		box(house,Vector3(w+0.2,0.17,0.18),Vector3(0,2.94,z),"beam")
		box(house,Vector3(w+0.2,0.17,0.18),Vector3(0,0.42,z),"beam")
		for side in [-1.0,1.0]:
			box(house,Vector3(1.03,1.12,0.09),Vector3(side*1.48,1.92,z*1.015),"beam")
			box(house,Vector3(0.82,0.89,0.10),Vector3(side*1.48,1.92,z*1.026),"window")
			box(house,Vector3(0.085,0.9,0.13),Vector3(side*1.48,1.92,z*1.039),"beam")
			box(house,Vector3(0.84,0.085,0.13),Vector3(side*1.48,1.92,z*1.039),"beam")
	for side in [-1.0,1.0]:
		for z in [-1.15,1.15]:
			box(house,Vector3(0.12,1.06,1.15),Vector3(side*(w/2+0.025),1.92,z),"beam")
			box(house,Vector3(0.13,0.84,0.90),Vector3(side*(w/2+0.075),1.92,z),"window")
			box(house,Vector3(0.15,0.08,0.93),Vector3(side*(w/2+0.15),1.92,z),"beam")
			box(house,Vector3(0.15,0.85,0.08),Vector3(side*(w/2+0.15),1.92,z),"beam")
		var brace := box(house,Vector3(0.15,1.15,0.15),Vector3(side*w/2,0.95,0),"beam")
		brace.rotation.x=0.48*side
	var front := d/2
	for side in [-1.0,1.0]:
		box(house,Vector3(0.65,0.33,0.35),Vector3(side*1.48,1.33,front+0.22),"wood")
		for k in range(5):
			blob(house,Vector3(side*1.48+(k-2)*0.11,1.58,front+0.27),Vector3(0.09,0.09,0.09),"flower" if k%2==0 else "flower2")
	box(house,Vector3(1.25,2.20,0.18),Vector3(0,1.28,front+0.02),"beam")
	box(house,Vector3(1.02,1.99,0.20),Vector3(0,1.23,front+0.09),"door")
	for i in range(1,5):
		box(house,Vector3(0.028,1.90,0.03),Vector3(-0.51+i*0.204,1.23,front+0.21),"beam")
	box(house,Vector3(1.9,0.22,1.0),Vector3(0,0.10,front+0.45),"stone2")
	box(house,Vector3(0.65,1.6,0.65),Vector3(1.5,4.25,-0.75),"stone")
	box(house,Vector3(0.88,0.20,0.86),Vector3(1.5,5.1,-0.75),"stone2")
	stats["cottages"] += 1

func build_bridge() -> void:
	var x := path_x(7.0)
	var z := stream_z(x)
	var bridge := Node3D.new()
	world_root.add_child(bridge)
	bridge.position = Vector3(x,0.46,z)
	for i in range(15):
		var pz := -2.95+i*0.42
		var py := 0.23*(1.0-pow(absf(pz)/3.2,2.0))
		solid(box(bridge,Vector3(2.65,0.18,0.40),Vector3(0,py,pz),"wood"))
	for side in [-1.0,1.0]:
		for pz in [-2.9,-1.0,1.0,2.9]:
			box(bridge,Vector3(0.18,0.94,0.18),Vector3(side*1.24,0.49,pz),"beam")
		for pz in [-1.95,0.0,1.95]:
			box(bridge,Vector3(0.13,0.15,2.02),Vector3(side*1.24,0.90,pz),"wood")

func clear_of_houses(x: float,z: float,padding: float = 0.0) -> bool:
	for h in [Vector2(-8,-6),Vector2(9,-14),Vector2(-9,-21)]:
		if Vector2(x,z).distance_to(h)<4.5+padding:
			return false
	return true

func build_tree(x: float,z: float,s: float) -> void:
	var t := Node3D.new()
	world_root.add_child(t)
	t.position = Vector3(x,ground(x,z)-0.08,z)
	t.scale = Vector3.ONE * s
	var bend := Vector3(sample_range(-0.55,0.55),sample_range(3.6,4.8),sample_range(-0.45,0.45))
	var trunk := limb(t,Vector3.ZERO,bend,0.44,0.27,"bark")
	solid(trunk)
	limb(t,bend,bend+Vector3(0.24,3.4,0.12),0.27,0.07,"bark_light")
	for j in range(5):
		var a := j*TAU/5.0+sample_range(-0.26,0.26)
		var dir := Vector3(cos(a),0,sin(a))
		limb(t,Vector3(0,0.45,0),dir*sample_range(0.85,1.25)+Vector3(0,0.03,0),0.24,0.055,"root")
	for j in range(4):
		var a := j*TAU/4.0+sample_range(-0.35,0.35)
		var dir := Vector3(cos(a),0,sin(a))
		var end := bend+dir*sample_range(1.4,2.2)+Vector3(0,sample_range(0.8,1.6),0)
		limb(t,bend+Vector3(0,-0.45,0),end,0.17,0.045,"bark_light")
		blob(t,end+Vector3(0,0.6,0),Vector3(sample_range(1.35,2.0),sample_range(0.8,1.4),sample_range(1.4,2.15)),["leaf1","leaf2","leaf3","leaf4"][j])
		blob(t,end+dir*0.6+Vector3(0,1.4,0),Vector3(1.1,0.9,1.25),["leaf2","leaf3","leaf1","leaf2"][j])
	blob(t,bend+Vector3(0.15,2.85,0),Vector3(1.85,1.35,1.9),"leaf2")
	blob(t,bend+Vector3(-0.8,3.45,0.25),Vector3(1.25,1.05,1.35),"leaf3")
	stats["trees"] += 1

func build_forest() -> void:
	var planted: Array[Vector2] = []
	for i in range(520):
		var x := sample_range(-35,35)
		var z := sample_range(-35,35)
		if absf(x-path_x(z))<4.0 or absf(z-stream_z(x))<3.5 or not clear_of_houses(x,z,1.5):
			continue
		if absf(x)<10 and z>10 and z<26:
			continue
		var p := Vector2(x,z)
		var ok := true
		for other in planted:
			if p.distance_squared_to(other)<12.0:
				ok = false
				break
		if not ok:
			continue
		planted.append(p)
		build_tree(x,z,sample_range(0.85,1.45))
		if planted.size()>=95:
			break

func grass_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(4):
		var a := k*PI/2.0+0.3
		var axis := Vector3(cos(a),0,sin(a))*0.07
		var root := Vector3(cos(a)*0.08,0,sin(a)*0.08)
		for v in [root-axis,root+axis,root+Vector3(cos(a)*0.08,0.42,sin(a)*0.08)]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()

func build_grass() -> void:
	var positions: Array[Vector3] = []
	for i in range(10500):
		var x := sample_range(-34,34)
		var z := sample_range(-34,34)
		if absf(x-path_x(z))<2.4 or absf(z-stream_z(x))<2.25 or not clear_of_houses(x,z):
			continue
		if sin(x*0.48+cos(z*0.33)*2.0)+cos(z*0.39)<-0.70:
			continue
		positions.append(Vector3(x,ground(x,z),z))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = grass_mesh()
	mm.instance_count = positions.size()
	for i in range(positions.size()):
		var scale_value := sample_range(0.55,1.35)
		var b := Basis(Vector3.UP,sample_range(0,TAU)).scaled(Vector3.ONE*scale_value)
		mm.set_instance_transform(i,Transform3D(b,positions[i]))
		mm.set_instance_color(i,Color(sample_range(0.75,1.1),sample_range(0.83,1.0),sample_range(0.73,0.95)))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://grass.gdshader")
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_root.add_child(n)
	stats["grass"] = positions.size()

func build_details() -> void:
	for i in range(90):
		var x := sample_range(-31,31)
		var z := stream_z(x)+(1.0 if i%2==0 else -1.0)*sample_range(2.05,3.2)
		if absf(x-path_x(z))<3.0:
			continue
		var r := sample_range(0.22,0.68)
		blob(world_root,Vector3(x,ground(x,z)+r*0.16,z),Vector3(r,r*0.55,r*0.85),"stone" if i%2==0 else "stone2")
	for i in range(110):
		var z := sample_range(-27,27)
		var x := path_x(z)+(1.0 if i%2==0 else -1.0)*sample_range(2.6,4.7)
		if absf(z-stream_z(x))<3.0 or not clear_of_houses(x,z):
			continue
		var y := ground(x,z)
		var f := sample_range(0.19,0.37)
		limb(world_root,Vector3(x,y,z),Vector3(x,y+f,z),0.025,0.018,"leaf4")
		blob(world_root,Vector3(x,y+f,z),Vector3(0.10,0.047,0.10),"flower" if i%3!=0 else "flower2")
		stats["flowers"] += 1
	for z in [-23.0,-9.0,1.0,15.0,25.0]:
		var x := path_x(z)+3.0
		var y := ground(x,z)
		var p := Vector3(x,y,z)
		limb(world_root,p,p+Vector3(0,1.7,0),0.12,0.09,"beam")
		box(world_root,Vector3(0.42,0.50,0.42),p+Vector3(0,1.80,0),"window")
		box(world_root,Vector3(0.60,0.12,0.60),p+Vector3(0,2.12,0),"beam")
		box(world_root,Vector3(0.56,0.12,0.56),p+Vector3(0,1.51,0),"beam")

func setup_player() -> void:
	player = CharacterBody3D.new()
	player.floor_snap_length = 0.28
	player.floor_max_angle = deg_to_rad(50.0)
	player.collision_layer = 2
	player.collision_mask = 1
	add_child(player)
	player.position = Vector3(path_x(18),ground(path_x(18),18)+0.2,18)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.27
	capsule.height = 1.50
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.75
	player.add_child(shape)
	var body := Node3D.new()
	player.add_child(body)
	blob(body,Vector3(0,0.85,0),Vector3(0.31,0.43,0.23),"tunic")
	blob(body,Vector3(0,1.36,0),Vector3(0.23,0.24,0.23),"skin")
	for x in [-0.15,0.15]:
		box(body,Vector3(0.19,0.39,0.20),Vector3(x,0.25,0),"boots")
	pivot = Node3D.new()
	pivot.position.y = 1.2
	player.add_child(pivot)
	view_pitch = Node3D.new()
	pivot.add_child(view_pitch)
	arm = SpringArm3D.new()
	arm.spring_length = 5.6
	arm.collision_mask = 1
	arm.margin = 0.22
	view_pitch.add_child(arm)
	camera = Camera3D.new()
	camera.fov = 68.0
	camera.far = 180.0
	arm.add_child(camera)
	camera.current = true

func setup_overlay() -> void:
	overlay = CanvasLayer.new()
	add_child(overlay)
	var label := Label.new()
	label.position = Vector2(20,20)
	label.text = "WOODLAND HOLLOW   /   visual study 01\nWASD / left stick: move   •   drag right / right stick: orbit"
	label.add_theme_font_size_override("font_size",20)
	label.add_theme_color_override("font_shadow_color",Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x",2)
	label.add_theme_constant_override("shadow_offset_y",2)
	overlay.add_child(label)

func _input(event: InputEvent) -> void:
	if preview:
		return
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			if e.position.x<get_viewport().get_visible_rect().size.x*0.45 and touch_move == -1:
				touch_move=e.index
				touch_origin=e.position
				stick=Vector2.ZERO
			elif touch_look == -1:
				touch_look=e.index
		else:
			if e.index==touch_move:
				touch_move=-1
				stick=Vector2.ZERO
			if e.index==touch_look:
				touch_look=-1
	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		if e.index==touch_move:
			stick=((e.position-touch_origin)/90.0).limit_length(1.0)
		elif e.index==touch_look:
			yaw-=e.relative.x*0.005
			pitch=clampf(pitch-e.relative.y*0.005,-0.9,0.12)
	elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var e := event as InputEventMouseMotion
		yaw-=e.relative.x*0.005
		pitch=clampf(pitch-e.relative.y*0.005,-0.9,0.12)

func _physics_process(delta: float) -> void:
	if preview or player==null:
		return
	var move := Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))+stick
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var pad: int = pads[0]
		var joy := Vector2(Input.get_joy_axis(pad,JOY_AXIS_LEFT_X),Input.get_joy_axis(pad,JOY_AXIS_LEFT_Y))
		if joy.length()>0.17:
			move+=joy
		var look := Vector2(Input.get_joy_axis(pad,JOY_AXIS_RIGHT_X),Input.get_joy_axis(pad,JOY_AXIS_RIGHT_Y))
		if look.length()>0.17:
			yaw-=look.x*delta*2.0
			pitch=clampf(pitch-look.y*delta*1.5,-0.9,0.12)
	move=move.limit_length(1.0)
	pivot.rotation.y=yaw
	view_pitch.rotation.x=pitch
	var direction := Vector3(move.x,0,move.y).rotated(Vector3.UP,yaw)
	player.velocity.x=move_toward(player.velocity.x,direction.x*5.4,delta*24.0)
	player.velocity.z=move_toward(player.velocity.z,direction.z*5.4,delta*24.0)
	if not player.is_on_floor():
		player.velocity.y-=18.0*delta
	player.move_and_slide()
	if absf(player.position.x)>36.0 or absf(player.position.z)>36.0 or player.position.y < -8:
		player.position=Vector3(path_x(18),ground(path_x(18),18)+0.25,18)
		player.velocity=Vector3.ZERO

func capture_or_smoke() -> void:
	print("WORLD_LAB_STATS ",JSON.stringify(stats))
	if stats["trees"]<40 or stats["grass"]<2000 or stats["cottages"]!=3:
		push_error("Generation count unexpectedly low")
		get_tree().quit(1)
		return
	if "--smoke" in OS.get_cmdline_user_args():
		print("WORLD_LAB_SMOKE_OK")
		get_tree().quit()
		return
	var output := OS.get_environment("WORLD_LAB_CAPTURE_DIR")
	if output.is_empty():
		output=ProjectSettings.globalize_path("res://visuals")
	DirAccess.make_dir_recursive_absolute(output)
	var views := [
		["01-overview",Vector3(0.5,5.0,19.0),Vector3(-1,2.0,-7.0)],
		["02-village",Vector3(1.5,3.0,0.5),Vector3(-7.2,2.3,-6.0)],
		["03-stream",Vector3(-4.0,2.9,10.7),Vector3(2.5,0.7,6.8)]
	]
	for shot in views:
		camera.position=shot[1]
		camera.look_at(shot[2],Vector3.UP)
		for i in range(12):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if image==null or image.is_empty():
			push_error("Render readback failed")
			get_tree().quit(2)
			return
		var err := image.save_png(output+"/"+shot[0]+".png")
		if err!=OK:
			get_tree().quit(3)
			return
		print("CAPTURE_OK ",shot[0])
	print("WORLD_LAB_CAPTURE_OK")
	get_tree().quit()
