extends Node

# CHINOCK visual upgrade: smooth day/night lighting and practical vehicle/street lights.
var world_root: Node3D
var sun: DirectionalLight3D
var world_environment: WorldEnvironment
var player_car: CharacterBody3D
var vehicle_emissive_materials: Array[StandardMaterial3D] = []
var night_lights: Array[Node] = []
var lighting_update_timer := 0.0
const LIGHTING_UPDATE_INTERVAL := 0.05
# Start at midday for clear first-launch visibility on mobile screens.
var elapsed := 240.0
const DAY_LENGTH := 480.0

func _ready() -> void:
	call_deferred("_setup_upgrade")

func _setup_upgrade() -> void:
	world_root = get_parent() as Node3D
	if world_root == null:
		return
	for child in world_root.get_children():
		if child is DirectionalLight3D:
			sun = child
		elif child is WorldEnvironment:
			world_environment = child
	player_car = world_root.get_node_or_null("PlayerCar") as CharacterBody3D
	_add_street_lights()
	_add_vehicle_headlights()
	_cache_vehicle_lamp_materials()
	night_lights = get_tree().get_nodes_in_group("chinock_night_lights")
	_update_lighting()

func _process(delta: float) -> void:
	if world_root == null:
		return
	elapsed = fmod(elapsed + delta, DAY_LENGTH)
	lighting_update_timer += delta
	if lighting_update_timer >= LIGHTING_UPDATE_INTERVAL:
		lighting_update_timer = fmod(lighting_update_timer, LIGHTING_UPDATE_INTERVAL)
		_update_lighting()

func _update_lighting() -> void:
	if sun == null or world_environment == null:
		return
	var phase := elapsed / DAY_LENGTH * TAU
	var daylight := clampf(0.5 + 0.5 * sin(phase - PI * 0.5), 0.08, 1.0)
	var night := 1.0 - daylight
	sun.rotation_degrees = Vector3(-18.0 - daylight * 48.0, -30.0 + elapsed * 0.12, 0.0)
	sun.light_energy = 0.16 + smoothstep(0.08, 1.0, daylight) * 1.20
	sun.light_specular = 0.35 + daylight * 0.65
	# Avoid spending mobile GPU time on long directional shadows in deep night.
	sun.shadow_enabled = daylight > 0.25
	sun.light_color = Color(0.34, 0.43, 0.68).lerp(Color(1.0, 0.88, 0.72), daylight)
	var env := world_environment.environment
	if env:
		env.ambient_light_energy = 0.22 + daylight * 0.78
		env.ambient_light_color = Color(0.30, 0.39, 0.62).lerp(Color(0.78, 0.68, 0.58), daylight)
		env.fog_light_color = Color(0.035, 0.055, 0.12).lerp(Color(0.53, 0.66, 0.77), daylight)
		env.glow_intensity = 0.18 + night * 0.22
		env.fog_density = 0.0007 + night * 0.00055
		env.tonemap_exposure = 0.92 + daylight * 0.16
		var sky_material := env.sky.sky_material as ProceduralSkyMaterial if env.sky else null
		if sky_material:
			sky_material.sky_top_color = Color(0.018, 0.028, 0.075).lerp(Color(0.16, 0.20, 0.32), daylight)
			sky_material.sky_horizon_color = Color(0.035, 0.055, 0.12).lerp(Color(1.0, 0.53, 0.29), daylight)
			sky_material.ground_bottom_color = Color(0.012, 0.018, 0.035).lerp(Color(0.055, 0.065, 0.085), daylight)
			sky_material.ground_horizon_color = Color(0.025, 0.04, 0.08).lerp(Color(0.52, 0.30, 0.23), daylight)
	for light in night_lights:
		if light is OmniLight3D:
			light.visible = night > 0.02
			light.light_energy = 1.25 * smoothstep(0.12, 0.82, night)
			light.omni_range = 9.0 + night * 3.0
			light.light_color = Color(1.0, 0.82, 0.62).lerp(Color(1.0, 0.68, 0.38), night)
		elif light is SpotLight3D:
			light.visible = night > 0.02
			light.light_energy = 2.2 * smoothstep(0.12, 0.82, night)
			light.spot_range = 30.0 + night * 8.0
			light.light_color = Color(0.78, 0.88, 1.0).lerp(Color(0.92, 0.95, 1.0), night)
	_update_vehicle_lamp_emission(night)

func _cache_vehicle_lamp_materials() -> void:
	vehicle_emissive_materials.clear()
	if not is_instance_valid(player_car):
		return
	for lamp_name in ["LEDHeadlight", "TailLight"]:
		for lamp in player_car.find_children(lamp_name, "MeshInstance3D", true, false):
			var material := lamp.material_override as StandardMaterial3D
			if material != null:
				vehicle_emissive_materials.append(material)

func _update_vehicle_lamp_emission(night: float) -> void:
	var energy := 0.30 + night * 1.50
	for material in vehicle_emissive_materials:
		if is_instance_valid(material):
			material.emission_energy_multiplier = energy

func _add_street_lights() -> void:
	for i in range(14):
		var side := -1.0 if i % 2 == 0 else 1.0
		var lamp := OmniLight3D.new()
		lamp.name = "CHINOCK_StreetGlow"
		lamp.position = Vector3(side * 10.6, 4.8, -105.0 + float(i) * 16.0)
		lamp.light_color = Color(1.0, 0.72, 0.42)
		lamp.light_energy = 1.25
		lamp.omni_range = 11.0
		lamp.shadow_enabled = false
		lamp.add_to_group("chinock_night_lights")
		world_root.add_child(lamp)

func _add_vehicle_headlights() -> void:
	var car := player_car
	if not is_instance_valid(car):
		return
	for side in [-1.0, 1.0]:
		var lamp := SpotLight3D.new()
		lamp.name = "CHINOCK_Headlight"
		lamp.position = Vector3(side * 0.72, 0.48, 2.05)
		lamp.rotation_degrees = Vector3(-5.0, 0.0, 0.0)
		lamp.light_color = Color(0.78, 0.88, 1.0)
		lamp.light_energy = 2.2
		lamp.spot_range = 34.0
		lamp.spot_angle = 32.0
		lamp.shadow_enabled = false
		lamp.add_to_group("chinock_night_lights")
		car.add_child(lamp)
