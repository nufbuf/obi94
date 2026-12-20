# tests/test_timer_and_proxy_sync.gd
extends SceneTree

const RemoteDroneProxyScript = preload("res://scripts/world/remote_drone_proxy.gd")
const DroneMeshModelScript = preload("res://scripts/world/drone_mesh_model.gd")

func _init() -> void:
	print("==================================================")
	print("  TESTING TIMER AND PROXY SYNC FIXES")
	print("==================================================")

	# --- Test 1: TeamScoreManager Lifecycle & Sync ---
	print("\n--- Test 1: TeamScoreManager Lifecycle & Sync ---")
	var nm = root.get_node_or_null("NetworkManager")
	if not nm:
		nm = load("res://scripts/autoload/network_manager.gd").new()
		nm.name = "NetworkManager"
		root.add_child(nm)
	nm.is_host = true
	nm.is_network_active = true
	nm.is_game_started = true

	var ts = root.get_node_or_null("TeamScoreManager")
	if not ts:
		ts = load("res://scripts/autoload/team_score_manager.gd").new()
		ts.name = "TeamScoreManager"
		root.add_child(ts)

	ts.reset_match()
	assert(ts.is_match_active == false, "Match must NOT be active before host starts it")
	assert(ts.match_time == 0.0, "Initial match time must be 0.0")

	# Start match
	ts.start_match()
	assert(ts.is_match_active == true, "Match must be active after start_match")
	assert(ts.match_time == 0.0, "Match time starts at 0.0")
	assert(ts.blue_score == 0 and ts.orange_score == 0, "Scores start at 0")

	# Simulate process
	ts._process(1.0)
	assert(abs(ts.match_time - 1.0) < 0.01, "Match time must advance with process")

	# Test client receiving host time sync
	ts._on_network_score_synced(10, 5, 45.0)
	assert(ts.blue_score == 10, "Blue score synced from host")
	assert(ts.orange_score == 5, "Orange score synced from host")
	assert(abs(ts.match_time - 45.0) < 0.01, "Match time synced from host")
	print("✓ TeamScoreManager lifecycle and host time sync verified!")

	# --- Test 2: DroneStateSync Host Own Drone Inclusion ---
	print("\n--- Test 2: DroneStateSync Host Own Drone Inclusion ---")
	var dss = root.get_node_or_null("DroneStateSync")
	if not dss:
		dss = load("res://scripts/autoload/drone_state_sync.gd").new()
		dss.name = "DroneStateSync"
		root.add_child(dss)

	var fake_host_drone = Node3D.new()
	fake_host_drone.position = Vector3(5, 2, -10)
	root.add_child(fake_host_drone)
	dss.set_local_drone(fake_host_drone)

	# Register remote client drone proxy
	nm.is_host = true

	var fake_client_proxy = RemoteDroneProxyScript.new()
	root.add_child(fake_client_proxy)
	await process_frame
	fake_client_proxy.set_player_info(2, "TestClient", "orange")
	dss.register_drone(2, fake_client_proxy)

	# Verify pending packet caching
	dss.rpc_client_state({
		"sender_id": 2,
		"pos": Vector3(12, 3, 40),
		"rot": Quaternion.IDENTITY,
		"vel": Vector3(0, 0, 1)
	})
	assert(fake_client_proxy.target_pos == Vector3(12, 3, 40), "Client state applied to proxy")

	# Test late registration caching
	var late_proxy = RemoteDroneProxyScript.new()
	root.add_child(late_proxy)
	# Simulate sender 3 arriving before registration
	dss._pending_client_states[3] = {"pos": Vector3(99, 1, 99)}
	dss.register_drone(3, late_proxy)
	assert(late_proxy.target_pos == Vector3(99, 1, 99), "Late registered proxy consumes cached packet")
	print("✓ DroneStateSync packet caching and proxy updates verified!")

	# --- Test 3: RemoteDroneProxy Visual Properties ---
	print("\n--- Test 3: RemoteDroneProxy Visual Properties ---")
	var proxy = RemoteDroneProxyScript.new()
	root.add_child(proxy)
	proxy.set_player_info(4, "AcePilot", "blue")
	assert(proxy.name_label != null, "Proxy must have name_label")
	assert(proxy.name_label.no_depth_test == true, "Name tag must be visible through walls")
	assert(not proxy.name_label.text.begins_with("[СИНИЙ]") and not proxy.name_label.text.begins_with("[ОРАНЖЕВЫЙ]"), "Name tag must NOT contain team prefix (TZ v0.9 §8.1)")
	assert(proxy.name_label.text == "AcePilot", "Name tag must be exactly player name")
	assert(proxy.beacon_light != null, "Proxy must have OmniLight3D beacon light")
	assert(proxy.get_node_or_null("BeaconMesh") == null, "Proxy must NOT have BeaconMesh sphere (O2)")
	assert(proxy.drone_model != null, "Proxy must have 3D drone visual model")
	assert(proxy.drone_model.scale.x > 1.0, "Proxy drone model is scaled up for visibility")
	print("✓ RemoteDroneProxy visibility and 3D visual properties verified!")

	# Cleanup
	fake_host_drone.queue_free()
	fake_client_proxy.queue_free()
	late_proxy.queue_free()
	proxy.queue_free()

	print("\n==================================================")
	print("  ALL TIMER & PROXY SYNC TESTS PASSED!            ")
	print("==================================================")
	quit(0)
