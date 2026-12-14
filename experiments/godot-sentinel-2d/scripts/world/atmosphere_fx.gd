extends Node2D
## Weather and ambient animation for Eagles' Road, ported from the "O Vau" study: river glitter, the cascade foam,
## camp-fire flames and smoke, lit house windows at night, rain, drifting dust and pollen. Pure presentation: it only
## reads the map renderer's clock and sky.

var map_renderer: MapRenderer2D

func _draw() -> void:
	if map_renderer == null or map_renderer.map == null:
		return
	var t := map_renderer.get_time()
	var sky := map_renderer.sky
	var night := sky == VauArt.SKY_NIGHT
	var rain := sky == VauArt.SKY_RAIN
	var sun := Color("fff3cc")
	var w := float(EaglesRoadMap.W_PX)
	var h := float(EaglesRoadMap.H_PX)
	var rows: Array = map_renderer._river

	# river glitter, following the water mask
	for i in 70:
		var y := fposmod(float(i) * 113.0 + t * (7.0 + float(i % 4)), h + 40.0) - 20.0
		var row: Array = rows[clampi(int(y / float(EaglesRoadMap.TILE)), 0, rows.size() - 1)]
		var x: float = float(row[0]) + sin(float(i) * 29.12) * float(row[1]) * 0.36 + sin(t * 2.0 + float(i)) * 2.0
		var alpha := (0.5 + 0.5 * sin(float(i) + t * 2.0)) * 0.8
		var p := Vector2(x, y).round()
		draw_rect(Rect2(p, Vector2(3 + i % 6, 1)), Color(0.76, 1, 0.96, alpha))
		draw_rect(Rect2(p + Vector2(4, 1), Vector2(3, 1)), Color(0.76, 1, 0.96, alpha * 0.5))

	# cascade foam where the stream drops down the north cliff
	for k in 5:
		var y := 96.0 + float(k) * 9.0
		if y >= 0.0 and y < h:
			var row2: Array = rows[clampi(int(y / float(EaglesRoadMap.TILE)), 0, rows.size() - 1)]
			for j in 4:
				var u := fposmod(t * 0.78 + float(j) * 0.25 + float(k) * 0.13, 1.0)
				var p2 := Vector2(float(row2[0]) + sin(float(k) * 3.0 + u * 5.0) * float(row2[1]) * 0.3, y + u * 8.0)
				draw_rect(Rect2(p2, Vector2(3 + j, 1)), Color(0.85, 1, 0.95, (1.0 - u) * 0.8))

	# hamlet fire and chimney smoke
	var fire := Vector2(54.5 * EaglesRoadMap.TILE, 5.5 * EaglesRoadMap.TILE - 7.0)
	for j in 4:
		var fy := fposmod(t * 14.0 + float(j) * 3.0, 11.0)
		draw_rect(Rect2(fire + Vector2(sin(float(j) + t * 8.0) * 3.0, -fy), Vector2(2, 4)), Color("ff7c15") if j % 2 else sun)
	for j in 8:
		var u2 := fposmod(t * 0.42 + float(j) * 0.125, 1.0)
		var at := fire + Vector2(u2 * 19.0 + sin(float(j) + t * 3.0) * u2 * 6.0, -15.0 - u2 * 32.0)
		draw_circle(at, 1.0 + u2 * 5.0, Color(0.76, 0.79, 0.78, 0.28 * (1.0 - u2)))

	if night:
		for house in map_renderer.house_positions():
			var win: Vector2 = house + Vector2(10, -6)
			draw_rect(Rect2(win - Vector2(4, 13), Vector2(9, 14)), Color("a64316"))
			draw_rect(Rect2(win - Vector2(3, 10), Vector2(6, 11)), Color("ed7521"))
			draw_line(win, win - Vector2(0, 7.0 + sin(11.0 * t)), Color("ffbc58"), 3.0)

	if rain:
		for i in 520:
			var speed := 224.0 + float(i % 97)
			var p3 := Vector2(fposmod(float(i) * 757.0 - t * speed * 0.33, w + 320.0) - 160.0,
				fposmod(float(i) * 113.0 + t * speed, h + 260.0) - 130.0)
			draw_line(p3, p3 + Vector2(-3, 8 + i % 6), Color(0.71, 0.86, 1, 0.34))
		for i in 110:
			var a := fposmod(t * 2.7 + float(i) * 0.41, 1.0)
			var p4 := Vector2(fposmod(float(i) * 427.0, w + 320.0) - 160.0, fposmod(float(i) * 93.0, h + 260.0) - 130.0)
			draw_line(p4 - Vector2(a * 4.0, 0), p4 + Vector2(a * 4.0, 0), Color(0.84, 0.9, 1, 0.54 * (1.0 - a)))
	else:
		for i in 70:
			var p5 := Vector2(fposmod(float(i) * 659.0 + t * 6.0, w + 320.0) - 160.0,
				fposmod(float(i) * 231.0 + sin(float(i) + t) * 4.0, h + 260.0) - 130.0)
			draw_rect(Rect2(p5, Vector2(2, 1)), Color(1, 0.87, 0.43, (0.5 + 0.5 * sin(t * 2.0 + float(i))) * (0.96 if night else 0.5)))
