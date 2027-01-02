class_name Deployment
extends RefCounted
## Stand-in until the lab has a deployment of its own.
const MEN := 1
const WORKS := 2
var sim: HybridSim
var ground := PackedByteArray()
func work_problem(_kind: String, _p: Vector2, _from: Vector2) -> String: return ""
