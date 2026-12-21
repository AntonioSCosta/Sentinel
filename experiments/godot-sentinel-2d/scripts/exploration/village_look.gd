class_name VillageLook
extends RefCounted
## What a village looks like, derived from the campaign's own settlement data (V0.10a). Nothing here is stored or
## simulated: the same `Settlements` record that prices food and limits recruits decides the mood, so the place can never
## disagree with the map. The scene turns these fields into smoke, people, animals, fields and buildings; no number is
## ever shown.
##
## Mood, strongest first: punished (Rome came: burnt roofs, few people) > scarce (the winter reserve is gone: empty
## granary, thin fields) > fearful (posture colabora or receosa: people keep their distance, Rome's standard if they
## collaborate) > resistance (posture amiga or comprometida: people come out to meet the company, young men wait with
## spears) > calm (neutral and fed).

const MOODS := ["punished", "scarce", "fearful", "resistance", "calm"]


static func of(ctx: SimContext, s: Dictionary) -> Dictionary:
	var families := int(s.families)
	var spare := Settlements.spare_food(s)
	var mood := "calm"
	if s.situation in ["punished", "burnt"]:
		mood = "punished"
	elif bool(s.hungry) or spare < 1.0:
		mood = "scarce"
	elif s.posture in ["colabora", "receosa"]:
		mood = "fearful"
	elif s.posture in ["amiga", "comprometida"]:
		mood = "resistance"
	# 0 bare .. 2 full: how much grain the village has laid by, against its own winter reserve
	var stock := 2 if spare >= float(families) * 0.8 else (1 if spare >= float(families) * 0.25 else 0)
	var burnt := 0
	var houses := clampi(roundi(float(families) / 6.0), 4, 9)
	if mood == "punished":
		burnt = clampi(roundi(houses * 0.6), 1, houses - 1) if s.situation != "burnt" else houses
	# people out of doors by day, the three who speak included: a village of thirty families shows about fifteen
	var folk := clampi(roundi((8.0 + families * 0.22) * {"scarce": 0.7, "fearful": 0.55, "punished": 0.3}.get(mood, 1.0)), 4, 18)
	return {
		"mood": mood,
		"stock": 0 if mood == "punished" else stock,        # baskets stacked at the granary
		"houses": houses,
		"burnt": burnt,                                       # roofs lost to Rome
		"planted": 0.0 if mood == "punished" else (0.45 if mood == "scarce" else 1.0),   # share of the fields worked
		"oxen": 0 if mood == "punished" else (1 if mood == "scarce" else 2 + (1 if stock == 2 else 0)),
		"folk": folk,
		"smoke": houses - burnt,                              # chimneys that draw
		"waiting": mini(int(s.volunteers), 3),                # young men standing ready, with their own weapon
		"standard": s.posture == "colabora" and mood != "punished",   # Rome's eagle planted in the square
		"keeps_distance": mood in ["fearful", "punished"],
		"greets": mood == "resistance",
	}
