### скрипт item_scene.gd - предмет как физический объект в мире вне инвентаря, дочерний чанку ###

extends RigidBody2D

@onready var root = Global.root
@onready var sprite = $Sprite2D
@onready var collision_shape = $CollisionShape2D
@onready var area = $Area2D

@onready var game_world_scene = Global.root.get_node("game_world_scene")
@onready var chunk_manager = game_world_scene.get_node("ChunkManager")

var chunk_size: float = Global.chunk_size

@export var quantity: int = 1
@export var max_stack_size: int = 1

var item_name: String = "" # Имя предмета в мире
var item_description: String = ""
var current_type: Item.Type = Item.Type.RESOURCE # Категория поведения предмета 

var damage: float = 0.0
var icon: Texture2D = null  # Иконка для инвентаря/отображения

var on_planet: bool = false
var lifetime: float = 300.0  # Время жизни для снарядов
var ammo_activated: bool = false # параметр для отличия выпущенных и лежащих снарядов


# === сохраняем состояние для рюкзака ===
var max_energy: float = 0.0
var current_energy: float = 0.0
var max_oxygen: float = 0.0
var current_oxygen: float = 0.0


# === для CONSUM_BAR ===
var max_capacity: float = 0.0
var current_capacity: float = 0.0
var capacity_unit: String = ""


# НОВОЕ: храним полный Item (для идеального дублирования при drop/pickup)
var item_data: Item = null

func _ready():
	## Настройка текстуры и описания в зависимости от имени предмета
	gravity_scale = 0
	linear_damp = 0.01
	angular_damp = 0.01
	z_index = 21
	add_to_group("items")




func _physics_process(delta):
	if current_type == Item.Type.AMMO:
		if ammo_activated == true:
			lifetime -= delta
			if lifetime <= 0:
				queue_free()  # Удаляем снаряд по истечении времени жизни
			#print(root.log_string, "item_scene: _physics_process: contacts: ", get_contact_count(), " для ", item_name)





# обработка столкновений для снарядов
func _integrate_forces(state):
	if current_type == Item.Type.AMMO and ammo_activated == true:
		if state.get_contact_count() == 0:
			return
		
		var collider = state.get_contact_collider_object(0)
		if collider:
			# === НАДЁЖНЫЙ СПОСОБ ДЛЯ БЫСТРЫХ ПУЛЬ ===
			# Используем глобальную позицию самой пули (контакт очень близок к центру)
			var world_contact = global_position
			
			#print(root.log_string, "=== BULLET HIT ===")
			#print(root.log_string, "  Bullet global: ", global_position)
			#print(root.log_string, "  Using bullet position as hit point (reliable)")
			#print(root.log_string, "  Target: ", collider.name)
			
			if collider.has_method("apply_damage_at_world_position"):
				collider.apply_damage_at_world_position(world_contact, damage)
			elif collider.has_method("destroy_tiles"):
				var local_point = collider.to_local(world_contact) - collider.tile_map.position
				var cell = collider.tile_map.local_to_map(local_point)
				collider.destroy_tiles([cell], damage)
			
			sprite.visible = false
			collision_shape.disabled = true
			call_deferred("queue_free")



func configure_item_type(item_type: Item.Type, specific_name: String = "", qty: int = 1)-> void:
	await ready
	
	var item = Global.configure_item(item_type, specific_name)
	
	
	
	
	item_name = item.name
	item_description = item.description
	current_type = item.current_type
	damage = item.damage
	icon = item.icon
	mass = item.mass  # Используем массу из Item
	quantity = qty
	
	max_capacity = item.max_capacity
	current_capacity = item.current_capacity
	capacity_unit = item.capacity_unit
	
	max_energy = item.max_energy
	current_energy = item.current_energy
	max_oxygen = item.max_oxygen
	current_oxygen = item.current_oxygen
	
	# Настройка физических свойств для RigidBody2D
	sprite.texture = icon
	match item.collision_params.get("shape", "Circle"):
		"Circle":
			collision_shape.shape = CircleShape2D.new()
			collision_shape.shape.radius = item.collision_params.get("radius", 8.0)
		"Capsule":
			collision_shape.shape = CapsuleShape2D.new()
			collision_shape.shape.radius = item.collision_params.get("radius", 6.0)
			collision_shape.shape.height = item.collision_params.get("height", 12.0)
		"Rectangle":
			collision_shape.shape = RectangleShape2D.new()
			collision_shape.shape.extents = item.collision_params.get("extents", Vector2(10.0, 10.0))
	
	if current_type == Item.Type.AMMO:
		contact_monitor = true 
		max_contacts_reported = 5
		#print(root.log_string, "item_scene: configure_item_type: снаряд активирован: ", ammo_activated)
	# Обновляем физические параметры
	if collision_shape.shape:
		collision_shape.disabled = false
	# Устанавливаем масштаб спрайта
	sprite.scale = Vector2(0.5, 0.5)
	#print(root.log_string, "item_scene: configure_item_type: Настроен предмет: ", item_name, " типа: ", current_type)


#будущяя функция для переноса индивидуальных параметров экземпляра, например износ предмета
#func get_custom_properties():
	#pass



func apply_instance_data(source_item: Item) -> void:
	if source_item.current_type == Item.Type.CONSUM_BAR:
		max_capacity     = source_item.max_capacity
		current_capacity = source_item.current_capacity
		capacity_unit    = source_item.capacity_unit
	
	if source_item.current_type == Item.Type.ARMOR and source_item.name.contains("backpack"):
		max_energy   = source_item.max_energy
		current_energy = source_item.current_energy
		max_oxygen   = source_item.max_oxygen
		current_oxygen = source_item.current_oxygen



func _on_area_2d_body_entered(body):
	if current_type == Item.Type.AMMO:
		return
	if body.is_in_group("players") or body.is_in_group("mobs"):  # Проверяем игроков или мобов
		var inventory_node = null
		if body.has_node("Inventory"):
			inventory_node = body.get_node("Inventory")
		elif body.has_node("MobInventory"):
			inventory_node = body.get_node("MobInventory")
		
		if inventory_node and inventory_node.has_method("pickup_item"):  # Проверяем наличие узла и метода
			if inventory_node.pickup_item(self):  # Добавляем предмет в инвентарь
				collision_shape.disabled = true  # Отключаем коллизию перед удалением
				queue_free()  # Удаляем предмет из мира
			#else:
				# print(root.log_string, "item_scene: Инвентарь полон, предмет не подобран: ", item_name)
		#else:
			# print(root.log_string, "item_scene: Ошибка: inventory_node не найден или не имеет метода pickup_item для ", body.name)


###____________________КОНЕЦ СКРИПТА____________________###
