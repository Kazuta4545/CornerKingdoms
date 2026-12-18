extends PanelContainer
## Quest panel (village mode, at most 140 px wide): top-left, under the stock
## bar. Shows the current quest of the chain (quests.gd), its progress and
## reward. A click on the header row (or J) collapses it to a small scroll icon
## + "2/13", and back; the rest of the box lets clicks through to the map
## (Dusk B-uiclear: the box sizes to its widest row, two 12 px rows, the short
## reward on the header row).
## It hides while the Research panel is open (they share the top of the map).

const UiKit := preload("res://scripts/ui_kit.gd")
const UI_DIR := "res://assets/sprites/ui/"
const WIDTH := 140           ## widest the box may be (it sizes to its content)
const GOLD := DuskColours.GOLD3

var quests: Node                 ## quests.gd
var collapsed := false
var head: HBoxContainer          ## the header row: the only part that catches clicks
var header: Label
var title: Label
var reward: Label
var icon: TextureRect
var _body: VBoxContainer
var _left := 0.0


func build(p_quests: Node, top: float) -> void:
	quests = p_quests
	name = "QuestPanel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE   # the background lets clicks through to the map
	if ResourceLoader.exists(UI_DIR + "bar.png"):
		add_theme_stylebox_override("panel", UiKit.tex_box("bar.png", 2, 3, 2))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	head = HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_STOP   # the header row is the collapse button
	head.add_theme_constant_override("separation", 3)
	v.add_child(head)
	icon = TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.custom_minimum_size = Vector2(8, 8)
	if ResourceLoader.exists(UI_DIR + "quest.png"):
		icon.texture = load(UI_DIR + "quest.png")
	head.add_child(icon)
	header = UiKit.label("")
	header.add_theme_color_override("font_color", GOLD)
	head.add_child(header)
	reward = UiKit.label("")
	reward.add_theme_color_override("font_color", GOLD)
	head.add_child(reward)
	_body = VBoxContainer.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_theme_constant_override("separation", 0)
	v.add_child(_body)
	title = UiKit.label("")
	_body.add_child(title)
	head.gui_input.connect(_on_input)
	position = Vector2(1, top)
	refresh()


## Catch clicks on the header row or let them through (HudFade steps the panel
## aside while a selected unit / the armed tool / a drag is near it).
func set_catching(on: bool) -> void:
	if head != null:
		head.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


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
	reward.visible = reward.text != "" and not collapsed
	reset_size()
	size = get_combined_minimum_size()
