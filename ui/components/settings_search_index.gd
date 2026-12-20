class_name SettingsSearchIndex
extends RefCounted
## Индекс и поиск по пунктам настроек (поддержка кириллицы, ё->е, многословных запросов).

const CollapsibleSectionScript := preload("res://ui/components/collapsible_section.gd")

var _entries: Array[Dictionary] = []


func clear() -> void:
	_entries.clear()


func count() -> int:
	return _entries.size()


func register(
	p_id: String,
	p_section_id: String,
	p_title: String,
	p_keywords: PackedStringArray = PackedStringArray(),
	p_control: Control = null,
	p_advanced_section: CollapsibleSectionScript = null,
	p_subtab_index: int = -1
) -> void:
	var kw_joined: String = " ".join(p_keywords)
	var title_norm: String = _normalize(p_title)
	var kw_norm: String = _normalize(kw_joined)
	var id_norm: String = _normalize(p_id)
	_entries.append({
		"id": p_id,
		"section_id": p_section_id,
		"title": p_title,
		"keywords": p_keywords,
		"control": p_control,
		"advanced_section": p_advanced_section,
		"subtab_index": p_subtab_index,
		"_title_norm": title_norm,
		"_haystack_norm": "%s %s %s" % [title_norm, kw_norm, id_norm],
	})


func search(query: String, allowed_sections: PackedStringArray = PackedStringArray()) -> Array[Dictionary]:
	var q_norm: String = _normalize(query)
	if q_norm.is_empty():
		return []

	var tokens: PackedStringArray = q_norm.split(" ", false)
	if tokens.is_empty():
		return []

	var has_filter: bool = not allowed_sections.is_empty()
	var scored: Array[Dictionary] = []

	for entry: Dictionary in _entries:
		var sec_id: String = str(entry.get("section_id", ""))
		if has_filter and not (sec_id in allowed_sections):
			continue
		var hay: String = str(entry.get("_haystack_norm", ""))
		var matched_all: bool = true
		for tok: String in tokens:
			if hay.find(tok) == -1:
				matched_all = false
				break
		if not matched_all:
			continue

		var title_norm: String = str(entry.get("_title_norm", ""))
		var score: int = 0
		if title_norm == q_norm:
			score += 100
		elif title_norm.begins_with(q_norm):
			score += 70
		elif title_norm.find(q_norm) != -1:
			score += 45
		for tok: String in tokens:
			if title_norm.find(tok) != -1:
				score += 20
			else:
				score += 5

		var item: Dictionary = {
			"id": entry.get("id", ""),
			"section_id": sec_id,
			"title": entry.get("title", ""),
			"keywords": entry.get("keywords", PackedStringArray()),
			"control": entry.get("control", null),
			"advanced_section": entry.get("advanced_section", null),
			"subtab_index": int(entry.get("subtab_index", -1)),
			"score": score,
		}
		scored.append(item)

	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a.get("score", 0))
		var sb: int = int(b.get("score", 0))
		if sa != sb:
			return sa > sb
		return str(a.get("title", "")) < str(b.get("title", ""))
	)
	return scored


static func _normalize(text: String) -> String:
	return text.strip_edges().to_lower().replace("ё", "е")
