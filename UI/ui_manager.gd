### СКРИПТ ui_manager.gd - Узел, отвечающий за интерфейс пользователя

extends Node

@onready var ui_layer = $UI_layer
@onready var hud = $UI_layer/HUD

@onready var root = Global.root

var original_freeze_states = {}
var original_freeze_modes = {} # Словарь для хранения исходных режимов
var original_linear_velocities = {}  # Для линейной скорости
var original_angular_velocities = {}  # Для угловой скорости

var player: Node2D = null
var is_paused: bool = false

var is_building_ui_open: bool = false

func _ready():
	
	# Подключаемся к сигналам сцены
	#Global.scene_manager.connect("scene_changed", Callable(self, "_on_scene_changed"))
	Global.scene_manager.connect("scene_changed", Callable(self, "_on_scene_changed"))
	var player_spawned_callable = Callable(self, "_on_player_spawned")  # Добавлено: Присваивание Callable переменной для избежания ошибки с lambda
	Global.connect("player_spawned", player_spawned_callable)  # Изменено: Использование переменной вместо прямого Callable
	Global.ui_manager = self
	print(root.log_string, "UIManager: Global.ui_manager установлен")
	print(root.log_string, "UIManager: Готов к работе")





func _input(event):
	if event.is_action_pressed("ui_cancel"):
		if Global.root.has_node("game_world_scene"):  # Esc
			if is_paused:
				close_pause_menu()
			else:
				if hud.is_inventory_open:
					toggle_inventory()
				if hud.is_map_open:
					toggle_map()
				if hud.is_crafting_open:
					toggle_crafting()
				if hud.is_building_ui_open:
					hud.update_building_button_icon()
					toggle_building_ui()
				open_pause_menu()
	
	
	
	
	if event.is_action_pressed("ui_toggle_inventory"):
		if Global.ui_manager and Global.ui_manager.is_paused:
			return
		toggle_inventory()
	if event.is_action_pressed("ui_toggle_map"):
		if Global.ui_manager and Global.ui_manager.is_paused:
			return
		toggle_map()
	if event.is_action_pressed("ui_toggle_crafting"):   # ← CRAFTING (можно позже привязать клавишу)
		if Global.ui_manager and Global.ui_manager.is_paused:
			return
		toggle_crafting()
	if event.is_action_pressed("ui_toggle_building"):  # добавь действие в Project Settings
		if Global.ui_manager and Global.ui_manager.is_paused:
			return
		toggle_building_ui()





func open_pause_menu():
	
	var game_world_scene = Global.root.get_node("game_world_scene")
	print(root.log_string, "UIManager: open_pause_menu() : Открываем меню паузы")
	if is_paused:
		return
	is_paused = true
	#get_tree().paused = true #- нельзя. блокирует всё включая само меню паузы
	
	# === принудительно выключаем инструмент строительства ===
	if Global.building_placer and Global.building_placer.build_mode:
		Global.building_placer._cancel_build_mode()
	
	if hud:
		if hud.inventory_button: hud.inventory_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if hud.map_button: hud.map_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if hud.crafting_button: hud.crafting_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if hud.building_button: hud.building_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if hud.quick_access_scene: hud.quick_access_scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		if hud.inventory_ui: hud.inventory_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if hud.map_ui: hud.map_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if hud.crafting_ui: hud.crafting_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if hud.building_ui: hud.building_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if hud.suit_ui: hud.suit_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	
	Global.scene_manager.add_overlay_scene(Global.scene_manager.pause_menu_scene, "PauseMenu", ui_layer)
	var pause_menu_canvas = Global.scene_manager.overlay_scenes["PauseMenu"]
	var pause_menu = pause_menu_canvas.get_node("Control")
	pause_menu.z_index = 2950
	pause_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	
	# Устанавливаем размер и позицию
	if pause_menu.has_method("position_elements"):
		pause_menu.position_elements()
	
	else:
		# fallback на старый код
		var screen_size = get_viewport().get_visible_rect().size
		if pause_menu.size == Vector2(0, 0):
			pause_menu.size = Vector2(400, 300)
		pause_menu.position = (screen_size - pause_menu.size) / 2
	
	#print(root.log_string, "UIManager: pause_menu positioned at position: %s, size: %s" % [pause_menu.position, pause_menu.size])
	set_process_recursive(game_world_scene, false)
	freeze_rigid_bodies(game_world_scene)
	if hud and hud.crafting_ui:
		hud.crafting_ui.set_process(false)
		hud.crafting_ui.pause_crafting_timer()











func freeze_rigid_bodies(node: Node):
	if node is RigidBody2D:
		#print(root.log_string, "UIManager: open_pause_menu() : Замораживаем:", node.name)
		## Сохраняем исходные состояния
		original_freeze_states[node] = node.freeze
		original_freeze_modes[node] = node.freeze_mode
		original_linear_velocities[node] = node.linear_velocity # Сохраняем линейную скорость
		original_angular_velocities[node] = node.angular_velocity # Сохраняем угловую скорость
		## Устанавливаем freeze и freeze_mode для статичного поведения
		node.freeze = true
		node.freeze_mode = RigidBody2D.FREEZE_MODE_STATIC # Устанавливаем статичный режим
	for child in node.get_children():
		freeze_rigid_bodies(child)

#
#
#
#
func close_pause_menu() :
	if Global.root.has_node("game_world_scene"):
		var game_world_scene = Global.root.get_node("game_world_scene")
		#print(root.log_string, "UIManager: close_pause_menu: Закрываем меню паузы")
		if not is_paused:
			return
		is_paused = false
		
		Global.scene_manager.remove_overlay_scene("PauseMenu")
		set_process_recursive(game_world_scene, true)
		
		if hud and hud.crafting_ui:
			hud.crafting_ui.set_process(true)
			hud.crafting_ui.resume_crafting_timer()
		
		
		if hud:
			if hud.inventory_button: hud.inventory_button.mouse_filter = Control.MOUSE_FILTER_STOP
			if hud.map_button: hud.map_button.mouse_filter = Control.MOUSE_FILTER_STOP
			if hud.crafting_button: hud.crafting_button.mouse_filter = Control.MOUSE_FILTER_STOP
			if hud.building_button: hud.building_button.mouse_filter = Control.MOUSE_FILTER_STOP
			if hud.quick_access_scene: hud.quick_access_scene.mouse_filter = Control.MOUSE_FILTER_STOP
			
			if hud.inventory_ui: hud.inventory_ui.mouse_filter = Control.MOUSE_FILTER_STOP
			if hud.map_ui: hud.map_ui.mouse_filter = Control.MOUSE_FILTER_STOP
			if hud.crafting_ui: hud.crafting_ui.mouse_filter = Control.MOUSE_FILTER_STOP
			if hud.building_ui: hud.building_ui.mouse_filter = Control.MOUSE_FILTER_STOP
			if hud.suit_ui: hud.suit_ui.mouse_filter = Control.MOUSE_FILTER_STOP
		
	# Восстанавливаем режимы RigidBody2D
		for node in original_freeze_states.keys():
			if is_instance_valid(node):
				## Восстанавливаем исходные состояния
				node.freeze = original_freeze_states[node]
				node.freeze_mode = original_freeze_modes[node]
				node.linear_velocity = original_linear_velocities[node]  # Восстанавливаем линейную скорость
				node.angular_velocity = original_angular_velocities[node]  # Восстанавливаем угловую скорость
			#else:
				#print("UIManager: close_pause_menu: Узел уже удалён, пропускаем:", node)
				
				
	## Очищаем словари
	original_freeze_states.clear()
	original_freeze_modes.clear()
	original_linear_velocities.clear()
	original_angular_velocities.clear()









func set_process_recursive(node: Node, enable: bool):
	node.set_process(enable)          # Отключает/включает _process
	node.set_physics_process(enable)  # Отключает/включает _physics_process
	for child in node.get_children():
		set_process_recursive(child, enable)#func collect_rigid_bodies(node: Node):

#func collect_rigid_bodies(node: Node):
	#for child in node.get_children():
		#if child is RigidBody2D:
			#original_freeze_states[child] = child.freeze
			#original_freeze_modes[child] = child.freeze_mode
			#original_linear_velocities[child] = child.linear_velocity
			#original_angular_velocities[child] = child.angular_velocity








func toggle_inventory(target_inv = null):
	if not player:
		player = Global.get_player() 
	hud.is_inventory_open = !hud.is_inventory_open
	player.is_inventory_open  = hud.is_inventory_open
	print(root.log_string, "UIManager: toggle_inventory: player.is_inventory_open: ", player.is_inventory_open)
	if hud.is_inventory_open:
		if hud.inventory:
			if player:
				hud.inventory_ui.initialize(hud.inventory, player, target_inv)
				hud.inventory_ui.visible = true
				if target_inv and target_inv is MobInventory:
					var mob = target_inv.get_parent()
					if mob and mob.has_node("DeathTimer"):
						mob.death_timer.paused = true
						mob.death_timer.stop()
				#print("UIManager: toggle_inventory: Инвентарь открыт, visible =", hud.inventory_ui.visible)
			else:
				print(root.log_string, "WARNING!UIManager: toggle_inventory: игрок не найден!")
		else:
			print(root.log_string, "WARNING! UIManager: toggle_inventory: инвентарь не найден!")
	else:
		#Перед сбросом target_inventory, возобновляем death_timer если был открыт моб
		if hud.inventory_ui.target_inventory and hud.inventory_ui.target_inventory is MobInventory:
			var mob = hud.inventory_ui.target_inventory.get_parent()
			if mob and mob.has_node("DeathTimer"):
				mob.death_timer.paused = false  # Если пауза, то unpause
				mob.death_timer.start()  # Включить обратно
		hud.inventory_ui.visible = false
		hud.inventory_ui.target_inventory = null
		hud.inventory_ui.create_inventory_ui()
	hud.update_inventory_button_icon()
	#print("UIManager: toggle_inventory: Инвентарь закрыт")










func toggle_map():
	if not player:
		player = Global.get_player()
	if not player:
		return
	hud.is_map_open = !hud.is_map_open
	player.is_map_open = hud.is_map_open
	print(root.log_string, "UIManager: toggle_map: player.is_map_open: ", player.is_map_open)
	if hud.is_map_open:
		if hud.map_ui:
			if player:
				hud.map_ui.initialize(player)
				hud.map_ui.visible = true
				print("UIManager: toggle_map: Карта открыта, visible =", hud.map_ui.visible)
			else:
				print(root.log_string, "WARNING! UIManager: toggle_map: игрок не найден!")
		else:
			print(root.log_string, "WARNING! UIManager: toggle_map: map_ui не найден!")
	else:
		hud.map_ui.visible = false
		print("UIManager: toggle_map: Карта закрыта")
	hud.update_map_button_icon()








func toggle_crafting():
	if not player:
		player = Global.get_player()
	
	hud.is_crafting_open = !hud.is_crafting_open
	player.is_crafting_open = hud.is_crafting_open
	
	if hud.is_crafting_open:
		if hud.crafting_ui:
			hud.crafting_ui.initialize(hud.inventory, player)   # будет реализовано в crafting_ui.gd
			hud.crafting_ui.visible = true
	else:
		hud.crafting_ui.visible = false
		hud.crafting_ui.quantity_edit.text = "1"   # ← добавь эту строку
		hud.crafting_ui.selected_recipe.clear()
	
	hud.update_crafting_button_icon()


func toggle_building_ui():
	if not player:
		player = Global.get_player()
	
	hud.is_building_ui_open = !hud.is_building_ui_open
	#player.is_building_ui_open = hud.is_building_ui_open  # если нужно
	
	if hud.is_building_ui_open:
		if hud.building_ui:
			hud.building_ui.initialize(hud.inventory, player)
			hud.building_ui.visible = true
	else:
		hud.building_ui.visible = false
	
	hud.update_building_button_icon()





func _on_scene_changed():
	#print(root.log_string, "UIManager: Сцена изменилась")
	player = null
	
	## Очищаем словари
	original_freeze_states.clear()
	original_freeze_modes.clear()
	original_linear_velocities.clear()
	original_angular_velocities.clear()
	is_paused = false
	hud.reset_hud() # Новый метод для очистки HUD
	
	if Global.scene_manager.current_scene:
		print(root.log_string, "UIManager: _on_scene_changed: Текущая сцена:", Global.scene_manager.current_scene.name)
		#if Global.scene_manager.current_scene.has_signal("player_spawned"):
		#	Global.scene_manager.current_scene.call_deferred("connect", "player_spawned", Callable(self, "_on_player_spawned"))
		#else:
			#print("UIManager: Игрок не найден в сцене")
	else:
		print(root.log_string, "WARNING! UIManager: _on_scene_changed: Текущая сцена не установлена")
	
	
	if Global.scene_manager.current_scene.name == "game_world_scene":  # Добавлено: явная проверка сцены для показа/скрытия HUD
		if Global.hud:
			Global.hud.update_menu_visibility(true)
		else:
			print("WARNING! ui_manager: _on_scene_changed: Global.hud не найден!")
	else:
		if Global.hud:
			Global.hud.update_menu_visibility(false)
		else:
			print("WARNING! ui_manager: _on_scene_changed: Global.hud не найден!")
	
	
#func _on_player_spawned(player_instance: Node2D):
	#player = player_instance
	#call_deferred("hud.set_player", player_instance) 
	#print(root.log_string, "UIManager: _on_player_spawned: замечен спавн игрока:", player.name)








func open_settings_menu():
	#print("UIManager: open_settings_menu() : Открываем меню настроек")
	if Global.scene_manager and Global.scene_manager.settings_menu_scene:
		var settings_menu_scene = Global.scene_manager.settings_menu_scene
		Global.scene_manager.load_scene(settings_menu_scene)
		#print("UIManager: open_settings_menu(): Загружаем settings_menu_scene как основную сцену")
	else:
		print(root.log_string, "WARNING! UIManager: open_settings_menu(): Ошибка - settings_menu_scene или scene_manager не найдены")
		








func update_ui_scale():
	if Global.hud and is_instance_valid(Global.hud):
		Global.hud.update_ui_scale()
		var screen_size = get_viewport().get_visible_rect().size
		if Global.scene_manager.current_scene:
			var root_node = Global.scene_manager.current_scene.get_node_or_null("Control")
			if root_node:
				root_node.position = screen_size / 2 - root_node.size / 2
				var ui_scale = Global.settings_manager.ui_scale if Global.settings_manager else 1.0
				root_node.scale = Vector2(ui_scale, ui_scale)
				#print("UIManager: update_ui_scale(): Применен масштаб и позиция для сцены:", Global.scene_manager.current_scene.name)
	else:
		print(root.log_string, "WARNING! UIManager: update_ui_scale(): HUD не найден или не инициализирован")












###____________________КОНЕЦ СКРИПТА____________________###
