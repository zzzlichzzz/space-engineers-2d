### скрипт hud.gd ###
### дочерний UIManager, который дочерний root_node ###

extends CanvasLayer

@onready var health_bar = $HealthBar
@onready var health_label = $HealthLabel
@onready var quick_menu = $QuickMenu
@export var inventory_ui_scene : PackedScene
@export var quick_access_ui_scene: PackedScene

var inventory: Inventory
var player : Node2D = null
var inventory_ui: Control = null  # Экземпляр сцены инвентаря
var quick_access_scene: Control = null # Экземпляр сцены панели быстрого доступа
var is_inventory_open = false






func _ready():
	visible = false
	layer = 0
		# Создаём сцену инвентаря один раз при запуске
	inventory_ui = inventory_ui_scene.instantiate()
	inventory_ui.name = "InventoryUI" # Явно задаём имя
	inventory_ui.z_index = 1
	add_child(inventory_ui)
	inventory_ui.visible = false # Скрываем по умолчанию
	#print("HUD: Создан узел InventoryUI с именем:", inventory_ui.name)
	
	quick_access_scene = quick_access_ui_scene.instantiate()
	quick_access_scene.name = "quick_access_scene" # Явно задаём имя
	quick_access_scene.z_index = 0
	add_child(quick_access_scene)
	quick_access_scene.visible = false # Скрываем по умолчанию
	#print("HUD: Создан узел QuickAccessBar с именем:", quick_access_scene.name)
	
	update_menu_visibility()
	if Global.settings_manager:
		call_deferred("update_ui_scale")
	else:
		print("WARNING! hud: _ready(): Global.settings_manager не найден!")



func update_ui_scale():
	if not Global.settings_manager:
		print("WARNING! HUD: update_ui_scale(): settings_manager не найден")
		return
	var scale_val = Global.settings_manager.ui_scale
	
	if health_bar:
		health_bar.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale(): health_bar не найден")
	if health_label:
		health_label.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale(): health_label не найден")
	if quick_menu:
		quick_menu.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale(): quick_menu не найден")
	if inventory_ui:
		inventory_ui.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale(): inventory_ui не найден")
	if quick_access_scene:
		quick_access_scene.scale = Vector2(scale_val, scale_val)
	else:
		print("WARNING! hud: update_ui_scale():quick_access_scene не найден")



func _on_player_spawned(player_instance: Node2D):
	#print("HUD: Сигнал player_spawned получен")
	player = player_instance  # Сохраняем ссылку на игрока
	inventory = player.get_node("Inventory")
	if inventory:
		#print("HUD: Инвентарь найден:", inventory)
		inventory.inventory_ui = inventory_ui
		inventory.quick_access_scene = quick_access_scene # Добавляем ссылку на quick_access_scene в inventory
		inventory_ui.initialize(inventory, player)
		quick_access_scene.initialize(inventory, player) # Инициализируем панель
	else:
		print("WARNING! HUD: _on_player_spawned: Инвентарь не найден!")
		
	player.connect("player_died", Callable(self, "_on_player_died"))
	visible = true
	update_menu_visibility()
	update_health()





func _on_player_died():
	is_inventory_open = false
	##Global.player_manager.clear_player() ОЧИСТКА ГЛОБАЛЬНОЙ ПЕРЕМЕННОЙ ИГРОКА НА БУДУЩЕЕ
	update_menu_visibility()





func reset_hud():
	player = null
	inventory = null
	is_inventory_open = false	
	visible = false
	
	if inventory_ui:
		inventory_ui.queue_free()
		inventory_ui = inventory_ui_scene.instantiate()
		inventory_ui.name = "InventoryUI" # Явно задаём имя
		add_child(inventory_ui)
		inventory_ui.visible = false # Скрываем по умолчанию
		
	if quick_access_scene:
		quick_access_scene.queue_free()
		quick_access_scene = quick_access_ui_scene.instantiate()
		quick_access_scene.name = "quick_access_scene" # Явно задаём имя
		add_child(quick_access_scene)
		quick_access_scene.visible = false # Скрываем по умолчанию
		
	update_menu_visibility()
	#print("HUD: Состояние сброшено")



func update_menu_visibility():
	# Показываем меню, если игрок присутствует, иначе скрываем
	quick_menu.visible = player != null and player.is_alive
	quick_access_scene.visible = player != null and player.is_alive
	inventory_ui.visible = is_inventory_open and player != null and player.is_alive


func update_health():
	if player:
		health_bar.max_value = player.max_health
		health_bar.value = player.current_health  
		health_label.text = "HP: %d/%d" % [player.current_health, player.max_health]



func _process(_delta) :
	if player:
		update_health()


###____________________КОНЕЦ СКРИПТА____________________######
