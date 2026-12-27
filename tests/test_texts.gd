extends RefCounted

## Every kind and technology needs a German name and its pictures.


func test_every_kind_has_a_name() -> bool:
	for group: Dictionary in [GameData.UNITS, GameData.BUILDINGS, GameData.RESOURCES]:
		for kind: StringName in group:
			if not Texts.NAMES.has(kind):
				printerr("Name fehlt: ", kind)
				return false
	return true


func test_every_technology_has_text_and_icon() -> bool:
	for tech: StringName in GameData.TECHS:
		if not Texts.TECHS.has(tech) or not ResourceLoader.exists(WorldView.SPRITES + Texts.TECHS[tech][2] + ".png"):
			printerr("Text oder Bild fehlt: ", tech)
			return false
	return Texts.TECHS.size() == GameData.TECHS.size()


func test_every_unit_and_building_has_a_picture() -> bool:
	for kind: StringName in GameData.UNITS:
		if not ResourceLoader.exists(WorldView.SPRITES + "units/%s.png" % kind):
			return false
	for kind: StringName in GameData.BUILDINGS:
		if not ResourceLoader.exists(WorldView.SPRITES + "buildings/%s.png" % kind):
			return false
	return true
