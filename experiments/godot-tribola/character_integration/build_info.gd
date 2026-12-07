extends RefCounted
## Build identification. The delivered executable has to be able to say which code it
## is: the M4.2D playtest showed "M4.2C" in the HUD because the label was a hardcoded
## string in the demo, so the milestone, the commit and the build time are now one
## value that the exporter rewrites in the staged copy of this file.
##
## character_integration/export_demo.py replaces REVISION and STAMP with the commit
## it is building from and the UTC time of the export, so a build can always be traced
## back to a commit -- and cannot silently claim to be one it is not.

const MILESTONE := "M4.2E.2-HOTFIX"
const REVISION := "dev"
const STAMP := "dev"


static func label() -> String:
	return "%s · %s · %s" % [MILESTONE, REVISION, STAMP]


static func report() -> String:
	return "\n".join(PackedStringArray([
		"SENTINEL Tribola Character Demo",
		"milestone: " + MILESTONE,
		"revision: " + REVISION,
		"built: " + STAMP,
	]))
