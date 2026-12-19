extends SceneTree
## A still bird flaps or bobs without leaving its world position.
## A wandering dog and cat walk. A wandering rabbit hops. Those poses differ.
## Run: godot --headless --path godot --script res://tests/stray_motion_check.gd

func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var failed := false
	var view: Node2D = load("res://client/world_view.gd").new()
	root.add_child(view)
	var bird := {"id": "bird-1", "x": 400.0, "y": 420.0, "vx": 0.0, "vy": 0.0, "pet_type": GameConstants.PET_BIRD}
	view.present_snapshot({"tick": 4, "season": "summer", "players": [], "pets": [bird], "pickups": [], "shelters": []}, "")
	var plan: Dictionary = view.stray_draw_plan(bird)
	var parked: Vector2 = plan.pos
	print("BIRD_POS %s" % parked)
	if parked.distance_to(Vector2(400.0, 420.0)) > 0.01:
		push_error("bird world position moved to %s" % parked)
		failed = true
	var hover_a: Dictionary = view.stray_motion("bird", false, 0.12)
	var hover_b: Dictionary = view.stray_motion("bird", false, 0.37)
	print("BIRD_STILL a wing=%.3f bob=%.3f slide=%.3f gait=%s" % [hover_a.wing, hover_a.bob, hover_a.slide, hover_a.gait])
	print("BIRD_STILL b wing=%.3f bob=%.3f" % [hover_b.wing, hover_b.bob])
	if str(hover_a.gait) != "fly":
		push_error("still bird gait is %s" % hover_a.gait)
		failed = true
	if absf(float(hover_a.slide)) > 0.001 or absf(float(hover_b.slide)) > 0.001:
		push_error("bird pose slides across the ground")
		failed = true
	if absf(float(hover_a.wing)) < 0.2 and absf(float(hover_a.bob)) < 0.4:
		push_error("still bird has no wing or hover")
		failed = true
	if absf(float(hover_a.wing) - float(hover_b.wing)) < 0.2 and absf(float(hover_a.bob) - float(hover_b.bob)) < 0.4:
		push_error("bird pose did not change while its position stayed fixed")
		failed = true
	var again: Dictionary = view.stray_draw_plan(bird)
	if Vector2(again.pos).distance_to(parked) > 0.01:
		push_error("sampling the bird pose moved it")
		failed = true

	var dog_a: Dictionary = view.stray_motion("dog", true, 0.05)
	var dog_b: Dictionary = view.stray_motion("dog", true, 0.22)
	var cat_a: Dictionary = view.stray_motion("cat", true, 0.05)
	var cat_b: Dictionary = view.stray_motion("cat", true, 0.28)
	var hop_a: Dictionary = view.stray_motion("rabbit", true, 0.02)
	var hop_b: Dictionary = view.stray_motion("rabbit", true, 0.18)
	print("WALK dog %.3f -> %.3f cat %.3f -> %.3f gait=%s/%s" % [dog_a.leg, dog_b.leg, cat_a.leg, cat_b.leg, dog_a.gait, cat_a.gait])
	print("HOP %.3f -> %.3f bob %.3f -> %.3f gait=%s" % [hop_a.hop, hop_b.hop, hop_a.bob, hop_b.bob, hop_a.gait])
	if str(dog_a.gait) != "walk" or str(cat_a.gait) != "walk":
		push_error("wandering dog/cat gait is %s / %s" % [dog_a.gait, cat_a.gait])
		failed = true
	if str(hop_a.gait) != "hop":
		push_error("wandering rabbit gait is %s" % hop_a.gait)
		failed = true
	if absf(float(dog_a.leg) - float(dog_b.leg)) < 0.25:
		push_error("dog walk did not change pose (%.3f -> %.3f)" % [dog_a.leg, dog_b.leg])
		failed = true
	if absf(float(cat_a.leg) - float(cat_b.leg)) < 0.25:
		push_error("cat walk did not change pose (%.3f -> %.3f)" % [cat_a.leg, cat_b.leg])
		failed = true
	if absf(float(hop_a.hop) - float(hop_b.hop)) < 0.25:
		push_error("rabbit hop did not change pose (%.3f -> %.3f)" % [hop_a.hop, hop_b.hop])
		failed = true
	if absf(float(hop_b.bob)) < absf(float(dog_b.bob)) + 3.0:
		push_error("rabbit hop lift %.3f is not distinct from the dog walk %.3f" % [hop_b.bob, dog_b.bob])
		failed = true
	if absf(float(dog_a.slide)) > 0.001 or absf(float(hop_b.slide)) > 0.001:
		push_error("wandering pose adds a ground slide")
		failed = true

	var idle_cat: Dictionary = view.stray_motion("cat", false, 0.4)
	var idle_rabbit: Dictionary = view.stray_motion("rabbit", false, 0.2)
	var spark: Dictionary = view.stray_motion("special", true, 0.3)
	print("IDLE cat gait=%s tail=%.3f slide=%.3f rabbit hop=%.3f spark gait=%s spin=%.3f" % [idle_cat.gait, idle_cat.tail, idle_cat.slide, idle_rabbit.hop, spark.gait, spark.spin])
	if str(idle_cat.gait) == "walk" or absf(float(idle_cat.slide)) > 0.001:
		push_error("still cat is walking or sliding")
		failed = true
	if absf(float(idle_cat.tail)) < 0.15 and absf(float(idle_cat.breathe)) < 0.02:
		push_error("still cat has no idle motion")
		failed = true
	if str(spark.gait) == "walk" or str(spark.gait) == "hop" or absf(float(spark.spin)) < 0.2:
		push_error("special stray has no motion of its own")
		failed = true

	if failed:
		quit(1)
		return
	print("STRAY_MOTION_CHECK ok")
	quit(0)
