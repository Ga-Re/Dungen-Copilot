class_name CampaignData
extends RefCounted
## Eine Kampagne mit ihren Sessions. Die Szenen liegen als einzelne Dateien daneben und
## werden beim Laden der Kampagne in `scenes` eingehängt.

var id := ""
var name := "Kampagne"
var sessions: Array[SessionData] = []
## Szenen-ID -> SceneData. Wird nicht in campaign.json geschrieben.
var scenes: Dictionary = {}


func to_dict() -> Dictionary:
	var session_dicts: Array = []
	for session in sessions:
		session_dicts.append(session.to_dict())
	return {"id": id, "name": name, "sessions": session_dicts}


static func from_dict(d: Dictionary) -> CampaignData:
	var campaign := CampaignData.new()
	campaign.id = d.get("id", "")
	campaign.name = d.get("name", "Kampagne")
	for session_dict: Variant in d.get("sessions", []):
		if session_dict is Dictionary:
			campaign.sessions.append(SessionData.from_dict(session_dict))
	return campaign


func find_session(session_id: String) -> SessionData:
	for session in sessions:
		if session.id == session_id:
			return session
	return null


func scenes_of(session: SessionData) -> Array[SceneData]:
	var result: Array[SceneData] = []
	for scene_id in session.scene_ids:
		if scenes.has(scene_id):
			result.append(scenes[scene_id])
	return result


func is_scene_referenced(scene_id: String) -> bool:
	for session in sessions:
		if scene_id in session.scene_ids:
			return true
	return false
