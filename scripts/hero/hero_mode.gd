@abstract
class_name HeroMode
extends Node
## The active child computes velocity before the shared collision step.

var hero: Hero

@abstract func physics_update(delta: float) -> void
