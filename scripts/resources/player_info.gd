# player_info.gd
class_name PlayerInfo
extends Resource

@export var peer_id: int = 0
@export var player_name: String = ""
@export var team: String = "" # "blue" | "orange" | ""
@export var is_ready: bool = false
@export var is_host: bool = false
@export var spawn_index: int = 0 # 0..3
@export var class_id: String = "hybrid"
@export var has_ball: bool = false
@export var is_bot: bool = false
@export var host_score: int = 50
@export var avatar_hash: String = ""

# Статистика FPV-футбола (ДОК §11, §16, ТЗ v0.9 §7.2)
@export var stat_goals: int = 0
@export var stat_assists: int = 0
@export var stat_passes: int = 0
@export var stat_steals: int = 0
@export var stat_time_with_ball: float = 0.0
@export var stat_deaths: int = 0
@export var stat_kills: int = 0

# Статистика режима «Догонялки 1 на 1» (Дуэль)
@export var stat_duel_runner_sec: float = 0.0
@export var stat_duel_chaser_sec: float = 0.0

func get_score() -> float:
	return (stat_goals * 10.0) + (stat_assists * 5.0) + (stat_passes * 3.0) + (stat_steals * 2.0) + (stat_kills * 2.0) - (stat_deaths * 1.0)

func to_dict() -> Dictionary:
	return {
		"peer_id": peer_id,
		"player_name": player_name,
		"team": team,
		"is_ready": is_ready,
		"is_host": is_host,
		"spawn_index": spawn_index,
		"class_id": class_id,
		"has_ball": has_ball,
		"is_bot": is_bot,
		"host_score": host_score,
		"avatar_hash": avatar_hash,
		"stat_goals": stat_goals,
		"stat_assists": stat_assists,
		"stat_passes": stat_passes,
		"stat_steals": stat_steals,
		"stat_time_with_ball": stat_time_with_ball,
		"stat_deaths": stat_deaths,
		"stat_kills": stat_kills,
		"stat_duel_runner_sec": stat_duel_runner_sec,
		"stat_duel_chaser_sec": stat_duel_chaser_sec,
		"score": get_score()
	}

static func from_dict(d: Dictionary) -> Resource:
	var info = (load("res://scripts/resources/player_info.gd") as GDScript).new()
	info.peer_id = d.get("peer_id", 0)
	info.player_name = d.get("player_name", "")
	info.team = d.get("team", "")
	info.is_ready = d.get("is_ready", false)
	info.is_host = d.get("is_host", false)
	info.spawn_index = d.get("spawn_index", 0)
	info.class_id = d.get("class_id", "hybrid")
	info.has_ball = d.get("has_ball", false)
	info.is_bot = d.get("is_bot", false)
	info.host_score = int(d.get("host_score", 50))
	info.avatar_hash = str(d.get("avatar_hash", ""))
	info.stat_goals = d.get("stat_goals", 0)
	info.stat_assists = d.get("stat_assists", 0)
	info.stat_passes = d.get("stat_passes", 0)
	info.stat_steals = d.get("stat_steals", 0)
	info.stat_time_with_ball = d.get("stat_time_with_ball", 0.0)
	info.stat_deaths = d.get("stat_deaths", 0)
	info.stat_kills = d.get("stat_kills", 0)
	info.stat_duel_runner_sec = d.get("stat_duel_runner_sec", 0.0)
	info.stat_duel_chaser_sec = d.get("stat_duel_chaser_sec", 0.0)
	return info
