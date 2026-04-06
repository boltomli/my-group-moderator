extends Node

signal member_joined(member: Dictionary)
signal member_left(member: Dictionary)

const PERSONALITY_TYPES: Array[String] = ["helpful", "lurker", "controversial", "supportive", "disruptive", "influencer"]

const USERNAME_PREFIXES: Array[String] = ["星", "月", "云", "风", "雨", "雪", "夜", "晨", "梦", "幻", "暗", "光", "冰", "火", "雷"]
const USERNAME_SUFFIXES: Array[String] = ["子", "君", "酱", "控", "精", "灵", "使", "王", "帝", "仙", "侠", "客", "人", "者", "家"]

var members: Array[Dictionary] = []
var next_member_id: int = 1
var _member_id_pool: Array[int] = []

func _ready() -> void:
	pass

func initialize_group(count: int = 50) -> void:
	members.clear()
	_member_id_pool.clear()
	next_member_id = 1
	
	for i in range(count):
		var member: Dictionary = generate_member()
		members.append(member)
		_member_id_pool.append(member["id"])

func generate_member() -> Dictionary:
	var member_id: int = next_member_id
	next_member_id += 1
	
	var username: String = _generate_username()
	var personality: String = PERSONALITY_TYPES[randi() % PERSONALITY_TYPES.size()]
	var activity_level: int = randi() % 100
	var tenure: int = randi() % 365
	var morale: int = randi() % 40 + 50
	var avatar_seed: int = randi()
	
	var member: Dictionary = {
		"id": member_id,
		"username": username,
		"avatar_seed": avatar_seed,
		"personality": personality,
		"activity_level": activity_level,
		"tenure": tenure,
		"morale": morale,
		"friends": [],
		"enemies": []
	}
	
	return member

func _generate_username() -> String:
	var prefix: String = USERNAME_PREFIXES[randi() % USERNAME_PREFIXES.size()]
	var suffix: String = USERNAME_SUFFIXES[randi() % USERNAME_SUFFIXES.size()]
	var number: int = randi() % 1000
	return prefix + suffix + str(number)

func add_member() -> Dictionary:
	var member: Dictionary = generate_member()
	members.append(member)
	_member_id_pool.append(member["id"])
	member_joined.emit(member)
	return member

func remove_member(member_id: int) -> bool:
	for i in range(members.size()):
		if members[i]["id"] == member_id:
			var member: Dictionary = members[i]
			members.remove_at(i)
			_member_id_pool.erase(member_id)
			member_left.emit(member)
			return true
	return false

func get_member(member_id: int) -> Dictionary:
	for member in members:
		if member["id"] == member_id:
			return member
	return {}

func get_member_by_index(index: int) -> Dictionary:
	if index >= 0 and index < members.size():
		return members[index]
	return {}

func get_members_by_personality(personality: String) -> Array[Dictionary]:
	return members.filter(func(m): return m["personality"] == personality)

func get_random_members(count: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var shuffled: Array[Dictionary] = members.duplicate()
	shuffled.shuffle()
	for i in range(min(count, shuffled.size())):
		result.append(shuffled[i])
	return result

func add_friend(member1_id: int, member2_id: int) -> void:
	var m1: Dictionary = get_member(member1_id)
	var m2: Dictionary = get_member(member2_id)
	if m1.is_empty() or m2.is_empty():
		return
	if member1_id not in m2["friends"]:
		m1["friends"].append(member2_id)
		m2["friends"].append(member1_id)

func add_enemy(member1_id: int, member2_id: int) -> void:
	var m1: Dictionary = get_member(member1_id)
	var m2: Dictionary = get_member(member2_id)
	if m1.is_empty() or m2.is_empty():
		return
	if member1_id not in m2["enemies"]:
		m1["enemies"].append(member2_id)
		m2["enemies"].append(member1_id)

func update_member_morale(member_id: int, delta: int) -> void:
	var member: Dictionary = get_member(member_id)
	if member.is_empty():
		return
	member["morale"] = clampi(member["morale"] + delta, 0, 100)
	if member["morale"] < 20:
		# Remove from canonical roster BEFORE emitting member_left so that
		# any handler that reads MemberGenerator.members (e.g. roster refresh,
		# member-count sync, selection-invalidation) sees the updated roster
		# rather than a stale entry still containing the departing member.
		for i in range(members.size()):
			if members[i]["id"] == member_id:
				members.remove_at(i)
				_member_id_pool.erase(member_id)
				break
		member_left.emit(member)

func process_member_behaviors() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	
	for member in members:
		var rand: float = randf()
		match member["personality"]:
			"helpful":
				if rand < 0.1:
					events.append({"type": "helpful_action", "member": member})
			"disruptive":
				if rand < 0.2:
					events.append({"type": "disruptive_action", "member": member})
			"controversial":
				if rand < 0.15:
					events.append({"type": "controversial_post", "member": member})
			"lurker":
				if rand < 0.05:
					events.append({"type": "lurker_appears", "member": member})
	
	return events

func get_members_data() -> Array[Dictionary]:
	return members

func load_members_data(data: Array[Dictionary]) -> void:
	members.clear()
	_member_id_pool.clear()
	next_member_id = 1
	
	for member_data in data:
		members.append(member_data)
		_member_id_pool.append(member_data["id"])
		next_member_id = max(next_member_id, member_data["id"] + 1)

func get_member_count() -> int:
	return members.size()
