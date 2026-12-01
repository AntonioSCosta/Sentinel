class_name AgentController
extends RefCounted
## Decides what one Agent wants each frame (where to go, whom to fight). The Agent owns the body: locomotion,
## animation, strikes and death. T1 ships only AIController; a third-person PlayerController for Viriato can replace
## it on the same Agent later without touching the squad, combat or match code.

func think(_agent: Agent, _dt: float) -> void:
	pass
