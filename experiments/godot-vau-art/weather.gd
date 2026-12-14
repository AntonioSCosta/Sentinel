extends Node2D
var stage
const Valley = preload("res://valley.gd")
const FIRES = Valley.CAMP


func _draw():
	var t = stage.t
	var night = stage.weather == 2
	var rain = stage.weather == 1
	var sun = Color("fff3cc")
	for i in 152:
		var y = fposmod(i * 113 + t * (7 + i % 4), 780) - 120
		var x = Valley.at(Valley.RIVER, y) + sin(i * 29.12) * 44 + sin(t * 2 + i) * 3
		if absf(y - 115) < 23 or absf(y - Valley.at(Valley.ROAD, x)) < 29:
			continue
		var p = Vector2(x, y).round()
		var alpha = (.5 + .5 * sin(i + t * 2)) * .83
		draw_rect(Rect2(p, Vector2(3 + i % 9, 1)), Color(.76, 1, .96, alpha))
		draw_rect(Rect2(p + Vector2(4, 1), Vector2(4, 1)), Color(.76, 1, .96, alpha * .52))
	for i in 12:
		var y = 16 + i * 47
		var x = Valley.at(Valley.RIVER, y) + [37, -32, 41, -38][i % 4]
		if absf(y - 115) < 28 or absf(y - 264) < 42:
			continue
		for j in 4:
			var u = fposmod(t * .78 + j * .25, 1.0)
			var p = Vector2(x + sin(i + u * 5) * 4, y + u * 8)
			draw_rect(Rect2(p, Vector2(3 + j, 1)), Color(.85, 1, .95, (1 - u) * .92))
	for i in FIRES.size():
		var p = Vector2(FIRES[i][0], FIRES[i][1] - 7)
		if stage.hovered == i:
			draw_arc(p, 14, 0, TAU, 24, sun)
		if not stage.hot[i]:
			draw_circle(p, 6, Color("422f29"))
			draw_line(p - Vector2(5, -1), p + Vector2(4, -2), Color("201a17"), 2)
			continue
		for j in 4:
			var y = fposmod(t * 14 + j * 3, 11)
			var at = p + Vector2(sin(j + t * 8) * 3, -y)
			draw_rect(Rect2(at, Vector2(2, 4)), Color("ff7c15") if j % 2 else sun)
		for j in 8:
			var u = fposmod(t * .42 + j * .125, 1.0)
			var at = p + Vector2(u * 19 + sin(j + t * 3) * u * 6, -15 - u * 32)
			draw_circle(at, 1 + u * 5, Color(.76, .79, .78, .28 * (1 - u)))
	if night:
		for house in Valley.HUTS:
			var at = Vector2(house[0] + 10, house[1] - 6)
			draw_rect(Rect2(at - Vector2(4, 13), Vector2(9, 14)), Color("a64316"))
			draw_rect(Rect2(at - Vector2(3, 10), Vector2(6, 11)), Color("ed7521"))
			draw_line(at, at - Vector2(0, 7 + sin(11 * t)), Color("ffbc58"), 3)
			draw_rect(Rect2(at - Vector2(4, 0), Vector2(10, 2)), Color("f3822c"))
	if rain:
		for i in 680:
			var speed = 224 + i % 97
			var p = Vector2(
				fposmod(i * 757 - t * speed * .33, 1280) - 160,
				fposmod(i * 113 + t * speed, 772) - 116
			)
			draw_line(p, p + Vector2(-3, 8 + i % 6), Color(.71, .86, 1, .34))
		for i in 155:
			var a = fposmod(t * 2.7 + i * .41, 1.0)
			var p = Vector2(fposmod(i * 427, 1280) - 160, fposmod(i * 93, 772) - 116)
			draw_line(
				p - Vector2(a * 4, 0), p + Vector2(a * 4, 0), Color(.84, .9, 1, .54 * (1 - a))
			)
	else:
		for i in 91:
			var p = Vector2(
				fposmod(i * 659 + t * 6, 1280) - 160, fposmod(i * 231 + sin(i + t) * 4, 772) - 116
			)
			draw_rect(
				Rect2(p, Vector2(2, 1)),
				Color(1, .87, .43, (.5 + .5 * sin(t * 2 + i)) * (.96 if night else .5))
			)
	if stage.hero:
		var p = stage.hero.position + Vector2(0, 3)
		draw_polyline(
			PackedVector2Array([p + Vector2(-5, 0), p + Vector2(0, 3), p + Vector2(5, 0)]), sun, 1.5
		)
		if stage.route.size() > 0:
			draw_arc(stage.route[-1], 5 + sin(t * 5), 0, TAU, 18, sun)
