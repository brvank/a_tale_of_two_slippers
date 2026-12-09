extends Node
## Main level bootstrapper: loads the active level scene, randomizes car spawns with safe margins,
## assigns loop priorities, handles round escalation, and wires player/HUD signals.

@onready var hud: CanvasLayer = $HUD
@onready var level_container: Node3D = $LevelContainer

var _cars: Array[Node] = []


func _ready() -> void:
	var level_path := GameManager.get_current_level_path()
	var packed := load(level_path) as PackedScene
	if packed:
		var level_instance := packed.instantiate()
		level_container.add_child(level_instance)

	_cars = get_tree().get_nodes_in_group("cars")
	_initialize_traffic(_cars)
	GameManager.round_started.connect(_on_round_started)
	GameManager.register_cars_and_start(_cars)

	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty():
		var player := players[0]
		if hud and hud.has_method("set_player"):
			hud.call("set_player", player)
		if player.has_signal("interact_prompt_changed") and hud and hud.has_method("set_interact_prompt"):
			player.interact_prompt_changed.connect(hud.set_interact_prompt)
		if player.has_signal("status_hint_requested") and hud and hud.has_method("show_toast"):
			player.status_hint_requested.connect(hud.show_toast)


func _on_round_started(round_num: int, _total_rounds: int, _modifier_text: String) -> void:
	if round_num <= 1:
		return
	# Escalate lookalike density on Round 2+ by converting 2 non-target sedans into yellow taxis.
	var converted := 0
	var shuffled := _cars.duplicate()
	shuffled.shuffle()
	for c in shuffled:
		if not is_instance_valid(c) or c == GameManager.target_car:
			continue
		if int(c.get("body_style")) != 1 and c.has_method("set_appearance"):
			c.call("set_appearance", Color(0.96, 0.78, 0.14, 1.0), 1)
			converted += 1
			if converted >= 2:
				break


func _initialize_traffic(cars: Array[Node]) -> void:
	var paths_to_cars: Dictionary = {}
	for node in cars:
		var path := node.get_parent() as Path3D
		if path == null or path.curve == null:
			continue
		if not paths_to_cars.has(path):
			paths_to_cars[path] = []
		var list: Array = paths_to_cars[path]
		if node is PathFollow3D:
			list.append(node)

	var rng := RandomNumberGenerator.new()
	rng.randomize()

	var placed_cars: Array[Node3D] = []
	var min_world_margin: float = 6.5
	var min_arc_spacing: float = 10.5
	var path_priority: int = 0

	for path_key in paths_to_cars.keys():
		var path_node := path_key as Path3D
		var curve_len: float = path_node.curve.get_baked_length()
		var group: Array = paths_to_cars[path_key]
		var count: int = group.size()
		if count == 0 or curve_len <= 1.0:
			continue

		group.shuffle()
		var sector: float = curve_len / float(count)
		var jitter_limit: float = maxf(0.0, (sector - min_arc_spacing) * 0.45)

		var best_offsets: Array[float] = []
		var best_min_dist: float = -1.0

		for attempt in 40:
			var base_phase: float = rng.randf_range(0.0, curve_len)
			var candidate_offsets: Array[float] = []
			var attempt_min_dist: float = INF

			for i in count:
				var pf := group[i] as PathFollow3D
				var jitter: float = rng.randf_range(-jitter_limit, jitter_limit)
				var prog: float = fposmod(base_phase + float(i) * sector + jitter, curve_len)
				pf.progress = prog
				candidate_offsets.append(prog)

				for other in placed_cars:
					var d: float = pf.global_position.distance_to(other.global_position)
					if d < attempt_min_dist:
						attempt_min_dist = d

			if attempt_min_dist > best_min_dist:
				best_min_dist = attempt_min_dist
				best_offsets = candidate_offsets

			if attempt_min_dist >= min_world_margin:
				break

		for i in count:
			var pf := group[i] as PathFollow3D
			pf.progress = best_offsets[i]
			pf.set("intersection_priority", path_priority)
			placed_cars.append(pf)

		path_priority += 1
