class_name Clock
extends RefCounted
## Campaign calendar from src/campaign/clock.js: day 0 is 1 March 147 BC. World time is counted in game hours.


static func day_of(hours: float) -> int:
	return floori(hours / 24.0)


static func hour_of(hours: float) -> float:
	return fmod(hours, 24.0)


## {month, day_of_month, season, year} for a campaign day (after the last month it stays in the last month).
static func date(ctx: SimContext, day: int) -> Dictionary:
	var rest := maxi(0, day)
	var months: Array = ctx.campaign.calendar.months
	for m in months:
		if rest < int(m.days):
			return {"month": m.name, "day_of_month": rest + 1, "season": m.season, "year": int(ctx.campaign.calendar.year)}
		rest -= int(m.days)
	var last: Dictionary = months[-1]
	return {"month": last.name, "day_of_month": int(last.days), "season": last.season, "year": int(ctx.campaign.calendar.year)}


static func season(ctx: SimContext, hours: float) -> String:
	return date(ctx, day_of(hours)).season


static func is_night(ctx: SimContext, hours: float) -> bool:
	var h := hour_of(hours)
	return h >= float(ctx.rules.night.from) or h < float(ctx.rules.night.to)
