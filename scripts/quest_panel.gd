extends PanelContainer
## Quest panel (village mode, 140 px wide): top-left, under the stock bar. Shows the
## current quest of the chain (quests.gd), its progress and reward. A click
## on it (or J) collapses it to a small scroll icon + "2/13", and back.
## It hides while the Research panel is open (they share the top of the map).

const UiKit := preload("res://scripts/ui_kit.gd")
const UI_DIR := "res://assets/sprites/ui/"
const WIDTH := 140
const GOLD := Color("f6e49a")

var quests: Node                 ## quests.gd
var collapsed := false
var header: Label
var title: Label
var reward: Label
var icon: TextureRect
var _body: VBoxContainer
var _left := 0.0


func build(p_quests: Node, top: float) -> void:
	quests = p_quests
	name = "QuestPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	if ResourceLoader.exists(UI_DIR + "bar.png"):
		add_theme_stylebox_override("panel", UiKit.tex_box("bar.png", 2, 3, 2))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 2)
	v.add_child(h)
	icon = TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.custom_minimum_size = Vector2(8, 8)
	if ResourceLoader.exists(UI_DIR + "quest.png"):
		icon.texture = load(UI_DIR + "quest.png")
	h.add_child(icon)
	header = UiKit.label("")
	header.add_theme_color_override("font_color", GOLD)
	h.add_child(header)
	_body = VBoxContainer.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_theme_constant_override("separation", 0)
	v.add_child(_body)
	title = UiKit.label("")
	title.clip_text = true
	title.custom_minimum_size.x = WIDTH - 6
	_body.add_child(title)
	reward = UiKit.label("")
	reward.clip_text = true
	reward.custom_minimum_size.x = WIDTH - 6
	reward.add_theme_color_override("font_color", GOLD)
	_body.add_child(reward)
	position = Vector2(1, top)
	gui_input.connect(_on_input)
	refresh()


func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		toggle()
		accept_event()


func toggle() -> void:
	collapsed = not collapsed
	refresh()


func _process(delta: float) -> void:
	_left -= GameSpeed.real_delta(delta)   # a panel refresh rate, not a game rule
	if _left <= 0.0:
		_left = 0.25
		refresh()


func refresh() -> void:
	var n: int = quests.chain.size()
	if quests.all_done():
		header.text = "Quests done!" if not collapsed else "%d/%d" % [n, n]
		title.text = "Every quest finished"
		reward.text = ""
	else:
		var q: Dictionary = quests.current()
		header.text = ("%d/%d" if collapsed else "Quest %d/%d") % [quests.index + 1, n]
		var p: String = quests.progress_text()
		title.text = str(q.get("title", q.id)) + ("  " + p if p != "" else "")
		reward.text = quests.reward_text(q)
	_body.visible = not collapsed
	reward.visible = reward.text != ""
	reset_size()
	size = get_combined_minimum_size()
