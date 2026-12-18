extends "res://scripts/Tank.gd"

const SPAWN := Vector3(-2.6,0,-7.5)
var badge := Label3D.new()
var message := ""
var message_time := 0.0
var rules

func _ready() -> void:
	input_enabled = false
	reticle_aim_enabled = false
	super()
	remove_from_group("tank")
	collision_layer = 1
	collision_mask = 1
	rules = get_parent().get_node("Duel")
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.position.y = 3.15
	badge.pixel_size = 0.007
	badge.font_size = 42
	badge.outline_size = 12
	badge.modulate = Color("ffde85")
	badge.visibility_range_end = 90
	add_child(badge)
	get_parent().range_reset.connect(reset_practice)
	reset_practice()

func reset_practice() -> void:
	reset_state(SPAWN,PI*0.5)
	message_time = 0
	badge.text = "练习车  ∞"

func _physics_process(delta: float) -> void:
	super(delta)
	message_time = maxf(0.0,message_time-delta)
	var text := "练习车  ∞"
	if message_time>0: text += "   "+message
	if track_time!=Vector2.ZERO: text += "\n"+repair_label()
	if badge.text!=text: badge.text = text

func practice_contact(point: Vector3,normal: Vector3,motion: Vector3) -> void:
	var outcome: int = rules.classify_unit(self,0,point,normal,motion,rules.player.get_meta("fleet_index",0))
	if outcome==rules.Contact.TRACK: rules.apply_track_contact(self,point)
	message = ["击穿","未击穿","跳弹","履带断裂"][outcome]
	message_time = 1.8
	if outcome==rules.Contact.RICOCHET: rules._glint(point,normal,motion)
	var fx = rules.IMPACT.instantiate()
	fx.metal_hit = true
	fx.fiery = outcome==rules.Contact.HIT
	fx.effect_scale = 0.46
	fx.position = point
	get_parent().add_child(fx)
