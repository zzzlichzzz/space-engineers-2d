### СКРИПТ world_manager.gd - Узел, отвечающий за управление миром (генерация, рендеринг и взаимодействие)

extends Node

#@onready var player_data = $PlayerData
#@onready var world_generator = $WorldGenerator
#@onready var world_renderer = $WorldRender

# Инициализация мира: создание игрока и запуск генерации мира
func initialize_world():
  print("World manager report: загружаем мир...")
  #player_data.initialize_player()
  #world_renderer.initialize_render()
  print("World manager report: мир загружен")

###____________________КОНЕЦ СКРИПТА____________________###
