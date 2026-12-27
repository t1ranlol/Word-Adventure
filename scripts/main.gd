extends Control

const SAVE_VERSION := 5
const TOTAL_LEVELS := 2000
const LevelGeneratorScript = preload("res://scripts/level_generator.gd")
const HINT_LETTER_COST := 25
const HINT_WORD_COST := 60
const LEVELS := [
    {
        "words": ["СЛОВО", "СОВА", "ВОЛОС"],
        "letters": ["С", "Л", "О", "В", "О", "А"],
        "paths": {
            "СЛОВО": [Vector2i(1, 1), Vector2i(0, 1)],
            "СОВА": [Vector2i(1, 1), Vector2i(1, 0)],
            "ВОЛОС": [Vector2i(3, 1), Vector2i(0, 1)]
        }
    },
    {
        "words": ["КОТ", "ОКО", "ОСА"],
        "letters": ["К", "О", "Т", "О", "С", "А"],
        "paths": {
            "КОТ": [Vector2i(1, 1), Vector2i(1, 0)],
            "ОКО": [Vector2i(2, 1), Vector2i(0, 1)],
            "ОСА": [Vector2i(2, 3), Vector2i(1, 0)]
        }
    }
]

var generated_level: Dictionary = {}
var level_generator = LevelGeneratorScript.new()
var coins: int = 200
var level: int = 1
var screen: String = "menu"
var letters: Array[String] = []
var dictionary_words: Array[String] = []
var valid_words: Array[String] = []
var required_words: Array[String] = []
var found_words: Array[String] = []
var extra_words: Array[String] = []
var board_cells: Dictionary = {}
var revealed_cells: Dictionary = {}
var selected_indices: Array[int] = []
var current_word: String = ""
var dragging: bool = false
var pointer_position: Vector2 = Vector2.ZERO
var wheel_center: Vector2 = Vector2.ZERO
var wheel_radius: float = 92.0
var letter_positions: Array[Vector2] = []
var board_origin: Vector2 = Vector2.ZERO
var board_cell_size: float = 78.0
var message: String = ""
var level_completed: bool = false
var music_volume: float = 0.7
var sound_volume: float = 0.8
var last_reward_date: String = ""
var animation_time: float = 0.0
var reward_message: String = ""
var level_transition_remaining: float = -1.0
var button_press_remaining: float = -1.0
var pending_button_action: String = ""
var pressed_button_rect: Rect2 = Rect2()
var button_visual_scale: float = 1.0


func _ready() -> void:
    anchors_preset = Control.PRESET_FULL_RECT
    load_word_database()
    apply_level()
    load_progress()
    apply_level()
    check_daily_reward()
    update_valid_words()
    queue_redraw()


func _process(delta: float) -> void:
    animation_time += delta
    if button_press_remaining >= 0.0:
        button_press_remaining -= delta
        var press_progress := clampf(1.0 - maxf(button_press_remaining, 0.0) / 0.09, 0.0, 1.0)
        button_visual_scale = 1.0 - 0.09 * sin(press_progress * PI)
        if button_press_remaining <= 0.0:
            button_press_remaining = -1.0
            button_visual_scale = 1.0
            var action := pending_button_action
            pending_button_action = ""
            perform_button_action(action)
        queue_redraw()
    if screen == "game" and level_transition_remaining >= 0.0:
        level_transition_remaining -= delta
        if level_transition_remaining <= 0.0:
            level_transition_remaining = -1.0
            if level < TOTAL_LEVELS:
                go_to_next_level()
            else:
                message = "Все доступные уровни пройдены!"
                queue_redraw()
    if screen == "game":
        queue_redraw()


func current_level_data() -> Dictionary:
    if not generated_level.is_empty():
        return generated_level
    return LEVELS[clampi(level - 1, 0, LEVELS.size() - 1)]


func apply_level() -> void:
    generated_level = level_generator.generate(level, dictionary_words)
    if generated_level.is_empty():
        generated_level = LEVELS[clampi(level - 1, 0, LEVELS.size() - 1)]
        message = "Не удалось создать новый уровень — загружен проверочный уровень"
    var config := current_level_data()
    required_words.clear()
    for word in config["words"]:
        required_words.append(str(word))
    letters.clear()
    for letter in config["letters"]:
        letters.append(str(letter))
    # Final runtime safeguard: never display a wheel that cannot supply every answer.
    if not repair_wheel_for_required_words():
        generated_level = LEVELS[0]
        config = current_level_data()
        required_words.clear()
        for word in config["words"]:
            required_words.append(str(word))
        letters.clear()
        for letter in config["letters"]:
            letters.append(str(letter))
        message = "Уровень заменён: исправлена ошибка набора букв"
    build_crossword()
    update_valid_words()


func repair_wheel_for_required_words() -> bool:
    var required_counts: Dictionary = {}
    for word in required_words:
        var word_counts: Dictionary = {}
        for i in range(word.length()):
            var letter: String = word.substr(i, 1)
            word_counts[letter] = int(word_counts.get(letter, 0)) + 1
        for letter in word_counts.keys():
            required_counts[letter] = maxi(
                int(required_counts.get(letter, 0)),
                int(word_counts[letter])
            )

    var available_counts: Dictionary = {}
    for letter in letters:
        available_counts[letter] = int(available_counts.get(letter, 0)) + 1

    for letter in required_counts.keys():
        var missing := int(required_counts[letter]) - int(available_counts.get(letter, 0))
        for i in range(maxi(missing, 0)):
            letters.append(str(letter))

    if letters.size() > 8:
        # Rebuild a compact wheel from the maximum letter multiplicity needed by any answer.
        letters.clear()
        for letter in required_counts.keys():
            for i in range(int(required_counts[letter])):
                letters.append(str(letter))
    if letters.size() > 8:
        return false

    for word in required_words:
        if not can_make_word(word):
            return false
    return letters.size() >= 3


func build_crossword() -> void:
    board_cells.clear()
    var paths: Dictionary = current_level_data()["paths"]
    for word in required_words:
        if not paths.has(word):
            continue
        var path: Array = paths[word]
        add_word_to_board(word, path[0], path[1])


func add_word_to_board(word: String, start: Vector2i, step: Vector2i) -> void:
    for i in range(word.length()):
        var cell_pos: Vector2i = start + step * i
        board_cells[cell_pos] = word.substr(i, 1)


func load_word_database() -> void:
    var path := "res://data/words.json"
    if not FileAccess.file_exists(path):
        message = "Словарь не найден — доступны слова уровня"
        return
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        message = "Не удалось открыть словарь"
        return
    var parsed = JSON.parse_string(file.get_as_text())
    if not parsed is Dictionary:
        message = "Ошибка формата словаря"
        return
    var raw_words = parsed.get("words", [])
    if not raw_words is Array:
        message = "В словаре нет списка слов"
        return
    dictionary_words.clear()
    for item in raw_words:
        if item is String:
            var word: String = item.strip_edges().to_upper()
            if word.length() >= 3 and word.length() <= 8 and not dictionary_words.has(word):
                dictionary_words.append(word)


func update_valid_words() -> void:
    valid_words.clear()
    for word in dictionary_words:
        if can_make_word(word):
            valid_words.append(word)
    for word in required_words:
        if not valid_words.has(word):
            valid_words.append(word)


func can_make_word(word: String) -> bool:
    var available: Dictionary = {}
    for letter in letters:
        available[letter] = int(available.get(letter, 0)) + 1
    for i in range(word.length()):
        var letter: String = word.substr(i, 1)
        if int(available.get(letter, 0)) <= 0:
            return false
        available[letter] = int(available[letter]) - 1
    return true


func _draw() -> void:
    draw_world_background()
    if screen == "menu":
        draw_main_menu()
    elif screen == "settings":
        draw_settings()
    else:
        draw_game()


func draw_world_background() -> void:
    draw_rect(Rect2(Vector2.ZERO, size), Color("#b9e6a5"))


func draw_menu_background() -> void:
    var w := size.x
    var h := size.y
    draw_rect(Rect2(Vector2.ZERO, size), Color("#ffad69"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.48), Vector2(0, h * 0.55)
    ]), Color("#ffcf76"))
    draw_circle(Vector2(w * 0.78, h * 0.18), min(w, h) * 0.105, Color("#fff0a5"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(0, h * 0.48), Vector2(w * 0.25, h * 0.30), Vector2(w * 0.52, h * 0.50),
        Vector2(w * 0.78, h * 0.32), Vector2(w, h * 0.48), Vector2(w, h), Vector2(0, h)
    ]), Color("#527f9a"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(0, h * 0.64), Vector2(w * 0.30, h * 0.50), Vector2(w * 0.62, h * 0.66),
        Vector2(w, h * 0.52), Vector2(w, h), Vector2(0, h)
    ]), Color("#237d83"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(0, h * 0.77), Vector2(w * 0.35, h * 0.70), Vector2(w, h * 0.75),
        Vector2(w, h), Vector2(0, h)
    ]), Color("#2477a0"))
    draw_rect(Rect2(w * 0.56, h * 0.28, w * 0.20, h * 0.20), Color("#f3dfc0"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(w * 0.53, h * 0.30), Vector2(w * 0.66, h * 0.19), Vector2(w * 0.79, h * 0.30)
    ]), Color("#694b83"))
    draw_rect(Rect2(w * 0.63, h * 0.36, w * 0.045, h * 0.12), Color("#8b5a42"))
    for i in range(18):
        var x := float(i) * w / 17.0
        draw_circle(Vector2(x, h * (0.62 + float(i % 3) * 0.035)), 13.0 + float(i % 4) * 4.0, Color("#39834f"))
        draw_circle(Vector2(x + 7.0, h * (0.64 + float(i % 3) * 0.035)), 9.0, Color("#62a94d"))


func draw_forest_background() -> void:
    var w := size.x
    var h := size.y
    draw_rect(Rect2(Vector2.ZERO, size), Color("#53c9ed"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.55), Vector2(0, h * 0.55)
    ]), Color("#91e6f4"))
    draw_circle(Vector2(w * 0.76, h * 0.14), min(w, h) * 0.10, Color("#fff5a2"))
    for i in range(13):
        var x := float(i) * w / 12.0
        var tree_y := h * (0.31 + float(i % 3) * 0.045)
        draw_colored_polygon(PackedVector2Array([
            Vector2(x - 48, tree_y + 190), Vector2(x, tree_y - 95), Vector2(x + 48, tree_y + 190)
        ]), Color("#176b42") if i % 2 == 0 else Color("#23864b"))
        draw_rect(Rect2(x - 8, tree_y + 135, 16, 95), Color("#76503a"))
        draw_circle(Vector2(x - 22, tree_y + 24), 42, Color("#279b51"))
        draw_circle(Vector2(x + 22, tree_y + 42), 48, Color("#37ae57"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(0, h * 0.62), Vector2(w * 0.25, h * 0.54), Vector2(w * 0.52, h * 0.63),
        Vector2(w, h * 0.53), Vector2(w, h), Vector2(0, h)
    ]), Color("#32954e"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(w * 0.34, h), Vector2(w * 0.42, h * 0.69), Vector2(w * 0.58, h * 0.69),
        Vector2(w * 0.72, h), 
    ]), Color("#24b9dc"))
    draw_colored_polygon(PackedVector2Array([
        Vector2(w * 0.20, h * 0.73), Vector2(w * 0.80, h * 0.73),
        Vector2(w * 0.72, h * 0.78), Vector2(w * 0.28, h * 0.78)
    ]), Color("#8a5a32"))
    draw_line(Vector2(w * 0.20, h * 0.73), Vector2(w * 0.80, h * 0.73), Color("#f6c66d"), 9.0)
    for i in range(22):
        var x := float((i * 47) % max(int(w), 1))
        var y := h * (0.70 + float((i * 13) % 25) / 100.0)
        draw_circle(Vector2(x, y), 5.0, Color("#ffe56c"))
        draw_circle(Vector2(x + 5.0, y + 3.0), 3.0, Color("#ff7fa5"))

func draw_main_menu() -> void:
    var w := size.x
    var h := size.y
    draw_string(ThemeDB.fallback_font, Vector2(0, h * 0.25), "МИР СЛОВ",
        HORIZONTAL_ALIGNMENT_CENTER, w, 76, Color("#fff7bd"))
    draw_string(ThemeDB.fallback_font, Vector2(0, h * 0.25 + 55), "Путешествие начинается со слова",
        HORIZONTAL_ALIGNMENT_CENTER, w, 34, Color("#ffffff"))
    draw_menu_button("ИГРАТЬ", menu_button_rect(0), Color("#ff8b22"))
    draw_menu_button("НАГРАДА ЗА ДЕНЬ", menu_button_rect(1), Color("#00aeea"))
    draw_menu_button("НАСТРОЙКИ", menu_button_rect(2), Color("#a83de0"))
    draw_string(ThemeDB.fallback_font, Vector2(0, h - 42),
        "Уровень %d     Монеты: %d" % [level, coins],
        HORIZONTAL_ALIGNMENT_CENTER, w, 27, Color("#fff8d8"))
    if reward_message != "":
        draw_string(ThemeDB.fallback_font, Vector2(0, h * 0.78),
            reward_message, HORIZONTAL_ALIGNMENT_CENTER, w, 23, Color("#fff27a"))

func menu_button_rect(index: int) -> Rect2:
    var w: float = minf(size.x - 32.0, 560.0)
    var x: float = (size.x - w) / 2.0
    var y := size.y * 0.38 + float(index) * 190.0
    return Rect2(x, y, w, 172.0)

func draw_menu_button(label: String, rect: Rect2, color: Color) -> void:
    var center := rect.get_center()
    var scale := button_visual_scale if pressed_button_rect == rect else 1.0
    draw_set_transform(center, 0.0, Vector2(scale, scale))
    var local_rect := Rect2(-rect.size / 2.0, rect.size)
    draw_rect(Rect2(local_rect.position + Vector2(0, 7), local_rect.size), Color("#17143f"))
    draw_rect(local_rect, color)
    draw_rect(Rect2(local_rect.position + Vector2(4, 4), Vector2(local_rect.size.x - 8, local_rect.size.y * 0.34)),
        Color("#ffffff", 0.22))
    draw_rect(local_rect, Color("#fff7bd"), false, 4.0)
    draw_rect(local_rect.grow(-5.0), Color("#ffffff", 0.20), false, 2.0)
    draw_string(ThemeDB.fallback_font, Vector2(-rect.size.x / 2.0, rect.size.y * 0.17),
        label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 12.0, 66, Color("#ffffff"))
    draw_set_transform(Vector2.ZERO)

func draw_settings() -> void:
    var w := size.x
    var font = ThemeDB.fallback_font
    draw_string(font, Vector2(0, 110), "НАСТРОЙКИ",
        HORIZONTAL_ALIGNMENT_CENTER, w, 48, Color("#fff4b0"))
    draw_string(font, Vector2(28, 230), "Музыка", HORIZONTAL_ALIGNMENT_LEFT, w - 56, 34, Color.WHITE)
    draw_setting_slider(0, music_volume)
    draw_string(font, Vector2(28, 390), "Звуковые эффекты", HORIZONTAL_ALIGNMENT_LEFT, w - 56, 34, Color.WHITE)
    draw_setting_slider(1, sound_volume)
    draw_string(font, Vector2(30, 500), "Регуляторы сохраняются автоматически.",
        HORIZONTAL_ALIGNMENT_LEFT, w - 60, 22, Color("#fff2d4"))
    draw_string(font, Vector2(30, 535), "Аудиофайлы будут подключены отдельно.",
        HORIZONTAL_ALIGNMENT_LEFT, w - 60, 22, Color("#fff2d4"))
    draw_menu_button("НАЗАД", settings_back_button_rect(), Color("#00aeea"))

func settings_back_button_rect() -> Rect2:
    return Rect2(20.0, size.y - 142.0, size.x - 40.0, 112.0)

func setting_slider_rect(index: int) -> Rect2:
    return Rect2(30, 270.0 + float(index) * 160.0, size.x - 60.0, 34.0)

func draw_setting_slider(index: int, value: float) -> void:
    var rect := setting_slider_rect(index)
    draw_rect(rect, Color("#242052"))
    draw_rect(Rect2(rect.position, Vector2(rect.size.x * value, rect.size.y)), Color("#ffbd32"))
    draw_rect(rect, Color("#fff7c2"), false, 4.0)
    draw_circle(Vector2(rect.position.x + rect.size.x * value, rect.position.y + rect.size.y / 2.0), 22, Color("#ffffff"))
    draw_arc(Vector2(rect.position.x + rect.size.x * value, rect.position.y + rect.size.y / 2.0),
        22, 0, TAU, 40, Color("#ff8b22"), 4.0)

func draw_game() -> void:
    var w := size.x
    var h := size.y
    var font = ThemeDB.fallback_font
    draw_game_hud(font, w)
    draw_menu_button("МЕНЮ", game_menu_button_rect(), Color("#00aeea"))
    draw_string(font, Vector2(0, 300), current_word,
        HORIZONTAL_ALIGNMENT_CENTER, w, 62, Color("#fff27a"))

    var min_x := 99
    var max_x := 0
    var min_y := 99
    var max_y := 0
    for cell_pos in board_cells.keys():
        min_x = mini(min_x, cell_pos.x)
        max_x = maxi(max_x, cell_pos.x)
        min_y = mini(min_y, cell_pos.y)
        max_y = maxi(max_y, cell_pos.y)
    var cols := max_x - min_x + 1
    var rows := max_y - min_y + 1
    # Give crossword cells a clearly readable size on phones while fitting
    # larger generated grids into the available upper play area.
    # Give the crossword a genuinely readable footprint on phone screens.
    var board_area_height := h * 0.46
    board_cell_size = minf(120.0, minf((w - 28.0) / float(maxi(cols, 1)),
        board_area_height / float(maxi(rows, 1))))
    var board_width := board_cell_size * float(cols)
    var board_height := board_cell_size * float(rows)
    var board_top := maxf(130.0, h * 0.14)
    board_origin = Vector2((w - board_width) / 2.0,
        board_top + maxf(0.0, (board_area_height - board_height) / 2.0))

    for cell_pos in board_cells.keys():
        var rect := Rect2(
            board_origin + Vector2(cell_pos.x - min_x, cell_pos.y - min_y) * board_cell_size,
            Vector2(board_cell_size - 3.0, board_cell_size - 3.0)
        )
        draw_stone_cell(rect, font, str(board_cells[cell_pos]),
            bool(revealed_cells.get(cell_pos, false)), is_found_cell(cell_pos))

    # WoW-inspired wheel: one large translucent disc, with this level's letters
    # placed evenly around its edge and shuffle kept in the center.
    wheel_center = Vector2(w / 2.0, h * 0.76)
    wheel_radius = minf(w * 0.40, h * 0.19)
    draw_circle(wheel_center + Vector2(0, 7), wheel_radius + 3.0, Color("#17143f", 0.13))
    draw_circle(wheel_center, wheel_radius, Color("#fffdf9", 0.91))
    draw_arc(wheel_center, wheel_radius, 0.0, TAU, 96, Color("#ffffff", 0.82), 3.0)
    draw_arc(wheel_center, wheel_radius - 5.0, 0.0, TAU, 96, Color("#d9d5d1", 0.18), 2.0)

    var letter_ring_radius := wheel_radius * 0.69
    letter_positions.clear()
    for i in range(letters.size()):
        var angle: float = -PI / 2.0 + TAU * float(i) / float(letters.size())
        letter_positions.append(wheel_center + Vector2(cos(angle), sin(angle)) * letter_ring_radius)

    if selected_indices.size() > 0:
        for i in range(selected_indices.size() - 1):
            draw_line(letter_positions[selected_indices[i]], letter_positions[selected_indices[i + 1]],
                Color("#efc85a", 0.88), 7.0, true)
        if dragging:
            draw_line(letter_positions[selected_indices[-1]], pointer_position,
                Color("#efc85a", 0.88), 7.0, true)

    # Larger, heavier wheel letters for clear phone readability.
    var letter_font_size := 180
    var bold_offsets: Array[Vector2] = [
        Vector2(-1.5, 0.0), Vector2(1.5, 0.0),
        Vector2(0.0, -1.5), Vector2(0.0, 1.5),
        Vector2(-1.0, -1.0), Vector2(1.0, -1.0),
        Vector2(-1.0, 1.0), Vector2(1.0, 1.0)
    ]
    for i in range(letters.size()):
        var pos: Vector2 = letter_positions[i]
        var chosen: bool = selected_indices.has(i)
        if chosen:
            draw_circle(pos, minf(47.0, w * 0.115), Color("#dcecf5", 0.75))
        # Measure each glyph and draw it from its actual left edge.
        # A fixed 140 px text box clipped wide Cyrillic letters at 180 px.
        var glyph_width: float = font.get_string_size(
            letters[i], HORIZONTAL_ALIGNMENT_LEFT, -1, letter_font_size
        ).x
        var text_pos := pos + Vector2(-glyph_width * 0.5, float(letter_font_size) * 0.34)
        for offset in bold_offsets:
            draw_string(font, text_pos + offset, letters[i],
                HORIZONTAL_ALIGNMENT_LEFT, -1.0, letter_font_size,
                Color("#111111"))
        draw_string(font, text_pos, letters[i], HORIZONTAL_ALIGNMENT_LEFT,
            -1.0, letter_font_size, Color("#111111"))

    draw_shuffle_button()
    if level_completed:
        draw_level_complete_popup(font, w, min_y, max_y)


func draw_level_complete_popup(font, w: float, min_y: int, max_y: int) -> void:
    var board_bottom := board_origin.y + float(max_y - min_y + 1) * board_cell_size
    var wheel_top := wheel_center.y - wheel_radius
    var center := Vector2(w / 2.0, (board_bottom + wheel_top) / 2.0)
    var elapsed := clampf(4.0 - maxf(level_transition_remaining, 0.0), 0.0, 1.0)
    var progress := clampf(elapsed / 0.65, 0.0, 1.0)
    var eased := 1.0 - pow(1.0 - progress, 3.0)
    var popup_scale := 0.12 + 0.88 * eased
    var popup_alpha := clampf(progress * 2.5, 0.0, 1.0)
    var panel_size := Vector2(minf(w - 48.0, 620.0), 112.0)
    draw_set_transform(center, 0.0, Vector2(popup_scale, popup_scale))
    draw_rect(Rect2(Vector2(-panel_size.x / 2.0 + 5.0, -panel_size.y / 2.0 + 8.0),
        panel_size), Color(0.08, 0.07, 0.22, 0.25 * popup_alpha))
    draw_rect(Rect2(Vector2(-panel_size.x / 2.0, -panel_size.y / 2.0),
        panel_size), Color(1.0, 0.72, 0.20, 0.96 * popup_alpha))
    draw_rect(Rect2(Vector2(-panel_size.x / 2.0, -panel_size.y / 2.0),
        panel_size), Color(1.0, 0.95, 0.70, popup_alpha), false, 5.0)
    draw_string(font, Vector2(-panel_size.x / 2.0, 16.0),
        "УРОВЕНЬ ПРОЙДЕН!", HORIZONTAL_ALIGNMENT_CENTER,
        panel_size.x, 48, Color(0.18, 0.10, 0.30, popup_alpha))
    draw_set_transform(Vector2.ZERO)


func shuffle_button_center() -> Vector2:
    return wheel_center


func draw_shuffle_button() -> void:
    var center := shuffle_button_center()
    var icon_color := Color("#aeb0b3", 0.82)
    # Two crossing arrows, matching the simple shuffle symbol in the reference.
    draw_line(center + Vector2(-27, -17), center + Vector2(18, 17), icon_color, 8.0, true)
    draw_line(center + Vector2(-27, 17), center + Vector2(18, -17), icon_color, 8.0, true)
    draw_colored_polygon(PackedVector2Array([
        center + Vector2(12, 4), center + Vector2(31, 17), center + Vector2(12, 29)
    ]), icon_color)
    draw_colored_polygon(PackedVector2Array([
        center + Vector2(12, -29), center + Vector2(31, -17), center + Vector2(12, -4)
    ]), icon_color)

func game_menu_button_rect() -> Rect2:
    # Move the menu control to the former coin counter position at the top-right.
    return Rect2(size.x - 294.0, 24.0, 270.0, 104.0)

func draw_game_hud(font, w: float) -> void:
    var hud_font_size := 42
    var level_label := "УРОВЕНЬ %d" % level
    draw_string(font, Vector2(20.0, 50.0), level_label,
        HORIZONTAL_ALIGNMENT_LEFT, w - 240.0, hud_font_size, Color("#ffffff"))
    var label_width: float = font.get_string_size(level_label, HORIZONTAL_ALIGNMENT_LEFT, -1, hud_font_size).x
    var coin_center := Vector2(20.0 + label_width + 22.0, 28.0)
    draw_circle(coin_center, 13.0, Color("#ffdf32"))
    draw_arc(coin_center, 13.0, 0, TAU, 48, Color("#fff7b0"), 2.5)
    draw_circle(coin_center, 8.0, Color("#ffad18"))
    draw_string(font, Vector2(coin_center.x + 19.0, 50.0), str(coins),
        HORIZONTAL_ALIGNMENT_LEFT, 86.0, hud_font_size, Color("#ffffff"))

func is_found_cell(cell_pos: Vector2i) -> bool:
    var paths: Dictionary = current_level_data()["paths"]
    for word in found_words:
        if not paths.has(word):
            continue
        var path: Array = paths[word]
        for i in range(word.length()):
            if path[0] + path[1] * i == cell_pos:
                return true
    return false


func draw_stone_cell(rect: Rect2, font, letter: String, revealed: bool, completed: bool) -> void:
    if completed:
        draw_rect(Rect2(rect.position + Vector2(3, 6), rect.size), Color("#17102f"))
        draw_rect(rect, Color("#392365"))
        draw_rect(Rect2(rect.position + Vector2(4, 4), rect.size - Vector2(8, 8)), Color("#493080"))
        draw_rect(rect, Color("#000000"), false, 4.0)
    else:
        draw_rect(Rect2(rect.position + Vector2(3, 6), rect.size), Color("#17102f"))
        draw_rect(rect, Color("#ffffff"))
        draw_rect(Rect2(rect.position + Vector2(4, 4), rect.size - Vector2(8, 8)), Color("#ffffff"))
        draw_rect(rect, Color("#000000"), false, 4.0)
    if revealed:
        var text_color := Color("#ffffff")
        draw_string(font, rect.position + Vector2(0, rect.size.y * 0.72),
            letter, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, min(64, int(rect.size.y * 0.76)), text_color)

func hint_button_rect(index: int) -> Rect2:
    var button_width := (size.x - 42.0) / 2.0
    return Rect2(14.0 + float(index) * (button_width + 14.0), size.y - 300.0, button_width, 62.0)

func draw_hint_button(font, index: int) -> void:
    var rect := hint_button_rect(index)
    var color := Color("#00b8e8") if index == 0 else Color("#a83de0")
    draw_rect(Rect2(rect.position + Vector2(0, 5), rect.size), Color("#17143f"))
    draw_rect(rect, color)
    draw_rect(Rect2(rect.position + Vector2(4, 4), Vector2(rect.size.x - 8, rect.size.y * 0.30)),
        Color("#ffffff", 0.24))
    draw_rect(rect, Color("#fff4b0"), false, 3.0)
    var label := "БУКВА  ·  %d" % HINT_LETTER_COST if index == 0 else "СЛОВО  ·  %d" % HINT_WORD_COST
    draw_string(font, rect.position + Vector2(0, 41), label,
        HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 25, Color("#ffffff"))

func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            handle_press(event.position)
        else:
            finish_selection()
    elif event is InputEventScreenDrag:
        if screen == "settings":
            adjust_setting(event.position)
        else:
            update_selection(event.position)
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            handle_press(event.position)
        else:
            finish_selection()
    elif event is InputEventMouseMotion:
        if screen == "settings" and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
            adjust_setting(event.position)
        elif dragging:
            update_selection(event.position)


func handle_press(pos: Vector2) -> void:
    if button_press_remaining >= 0.0:
        return
    if screen == "menu":
        for i in range(3):
            var rect := menu_button_rect(i)
            if rect.has_point(pos):
                queue_button_action(["play", "daily", "settings"][i], rect)
                return
        return
    if screen == "settings":
        if settings_back_button_rect().has_point(pos):
            queue_button_action("back", settings_back_button_rect())
        else:
            adjust_setting(pos)
        return
    if game_menu_button_rect().has_point(pos):
        queue_button_action("game_menu", game_menu_button_rect())
        return
    if pos.distance_to(shuffle_button_center()) <= 43.0:
        var shuffle_rect := Rect2(shuffle_button_center() - Vector2(48, 48), Vector2(96, 96))
        queue_button_action("shuffle", shuffle_rect)
        return
    if level_completed:
        return
    selected_indices.clear()
    current_word = ""
    pointer_position = pos
    dragging = false
    for i in range(letter_positions.size()):
        if pos.distance_to(letter_positions[i]) < maxf(42.0, size.x * 0.13):
            selected_indices.append(i)
            current_word = letters[i]
            dragging = true
            break
    queue_redraw()


func queue_button_action(action: String, rect: Rect2) -> void:
    pending_button_action = action
    pressed_button_rect = rect
    button_press_remaining = 0.09
    button_visual_scale = 1.0
    queue_redraw()


func perform_button_action(action: String) -> void:
    match action:
        "play":
            screen = "game"
            message = ""
        "daily":
            check_daily_reward(true)
        "settings":
            screen = "settings"
        "back", "game_menu":
            screen = "menu"
        "shuffle":
            letters.shuffle()
            selected_indices.clear()
            current_word = ""
            dragging = false
            update_valid_words()
            message = "Буквы перемешаны"
    pressed_button_rect = Rect2()
    queue_redraw()


func adjust_setting(pos: Vector2) -> void:
    for i in range(2):
        var rect := setting_slider_rect(i)
        if rect.grow(18).has_point(pos):
            var value := clampf((pos.x - rect.position.x) / rect.size.x, 0.0, 1.0)
            if i == 0:
                music_volume = value
            else:
                sound_volume = value
            save_progress()
            queue_redraw()
            return


func update_selection(pos: Vector2) -> void:
    if not dragging:
        return
    pointer_position = pos
    for i in range(letter_positions.size()):
        if pos.distance_to(letter_positions[i]) < maxf(42.0, size.x * 0.13):
            if not selected_indices.has(i):
                selected_indices.append(i)
                current_word += letters[i]
            break
    queue_redraw()


func finish_selection() -> void:
    if not dragging:
        return
    dragging = false
    submit_word(current_word)
    current_word = ""
    selected_indices.clear()
    save_progress()
    queue_redraw()


func submit_word(word: String) -> void:
    if word.is_empty():
        return
    if not valid_words.has(word):
        message = "Такого слова нет в словаре"
        return
    if found_words.has(word) or extra_words.has(word):
        message = "Это слово уже найдено"
        return
    if required_words.has(word):
        found_words.append(word)
        reveal_word(word)
        coins += 10
        message = "Верно! +10 монет"
        check_level_complete()
    else:
        extra_words.append(word)
        coins += 5
        message = "Дополнительное слово! +5 монет"


func reveal_word(word: String) -> void:
    var paths: Dictionary = current_level_data()["paths"]
    if not paths.has(word):
        return
    var path: Array = paths[word]
    reveal_path(path[0], path[1], word.length())


func reveal_path(start: Vector2i, step: Vector2i, count: int) -> void:
    for i in range(count):
        revealed_cells[start + step * i] = true


func check_level_complete() -> void:
    for word in required_words:
        if not found_words.has(word):
            return
    if not level_completed:
        level_completed = true
        message = "Уровень пройден! Все слова найдены"
        level_transition_remaining = 4.0
        coins += 25
        save_progress()


func go_to_next_level() -> void:
    if level < TOTAL_LEVELS:
        level += 1
        found_words.clear()
        extra_words.clear()
        revealed_cells.clear()
        level_completed = false
        apply_level()
        message = "Новый уровень! Составь слова"
        save_progress()
    else:
        message = "Следующие уровни уже готовятся"
    queue_redraw()


func use_letter_hint() -> void:
    if level_completed:
        return
    if coins < HINT_LETTER_COST:
        message = "Не хватает монет на подсказку"
        queue_redraw()
        return
    var paths: Dictionary = current_level_data()["paths"]
    for word in required_words:
        if found_words.has(word):
            continue
        var path: Array = paths[word]
        for i in range(word.length()):
            var cell_pos: Vector2i = path[0] + path[1] * i
            if not bool(revealed_cells.get(cell_pos, false)):
                coins -= HINT_LETTER_COST
                revealed_cells[cell_pos] = true
                message = "Открыта одна буква"
                save_progress()
                queue_redraw()
                return
    message = "Все буквы уже открыты"
    queue_redraw()


func use_word_hint() -> void:
    if level_completed:
        return
    if coins < HINT_WORD_COST:
        message = "Не хватает монет на подсказку"
        queue_redraw()
        return
    for word in required_words:
        if found_words.has(word):
            continue
        coins -= HINT_WORD_COST
        found_words.append(word)
        reveal_word(word)
        message = "Открыто слово: " + word
        check_level_complete()
        save_progress()
        queue_redraw()
        return
    message = "Все слова уже найдены"
    queue_redraw()


func check_daily_reward(force_message: bool = false) -> void:
    var today := Time.get_date_string_from_system()
    if last_reward_date != today:
        last_reward_date = today
        coins += 30
        reward_message = "Ежедневная награда: +30 монет!"
        save_progress()
    elif force_message:
        reward_message = "Награда уже получена сегодня. Возвращайся завтра!"
    queue_redraw()


func save_progress() -> void:
    var data := {
        "save_version": SAVE_VERSION,
        "coins": coins,
        "level": level,
        "found_words": found_words,
        "extra_words": extra_words,
        "revealed_cells": [],
        "last_reward_date": last_reward_date,
        "music_volume": music_volume,
        "sound_volume": sound_volume
    }
    for cell_pos in revealed_cells.keys():
        data["revealed_cells"].append([cell_pos.x, cell_pos.y])
    var file := FileAccess.open("user://progress.json", FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify(data))


func load_progress() -> void:
    if not FileAccess.file_exists("user://progress.json"):
        return
    var file := FileAccess.open("user://progress.json", FileAccess.READ)
    if file == null:
        return
    var data = JSON.parse_string(file.get_as_text())
    if not data is Dictionary:
        return
    coins = int(data.get("coins", 200))
    level = clampi(int(data.get("level", 1)), 1, TOTAL_LEVELS)
    last_reward_date = str(data.get("last_reward_date", ""))
    music_volume = clampf(float(data.get("music_volume", 0.7)), 0.0, 1.0)
    sound_volume = clampf(float(data.get("sound_volume", 0.8)), 0.0, 1.0)
    if int(data.get("save_version", 0)) < SAVE_VERSION:
        found_words.clear()
        extra_words.clear()
        revealed_cells.clear()
        save_progress()
        return
    found_words.assign(data.get("found_words", []))
    extra_words.assign(data.get("extra_words", []))
    var saved_cells = data.get("revealed_cells", [])
    if saved_cells is Array:
        for pair in saved_cells:
            if pair is Array and pair.size() == 2:
                revealed_cells[Vector2i(int(pair[0]), int(pair[1]))] = true
    for word in found_words:
        if required_words.has(word):
            reveal_word(word)
    level_completed = true
    for word in required_words:
        if not found_words.has(word):
            level_completed = false
            break
