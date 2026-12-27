class_name CampaignProgress
extends RefCounted

## Remembers which missions have been won.

const FILE: String = "user://kampagnen.cfg"


## Number of missions of a campaign that were won in a row.
static func won(campaign: StringName) -> int:
	var file: ConfigFile = ConfigFile.new()
	file.load(FILE)
	return file.get_value("gewonnen", campaign, 0)


static func record(campaign: StringName, mission: int) -> void:
	if mission + 1 <= won(campaign):
		return
	var file: ConfigFile = ConfigFile.new()
	file.load(FILE)
	file.set_value("gewonnen", campaign, mission + 1)
	file.save(FILE)
