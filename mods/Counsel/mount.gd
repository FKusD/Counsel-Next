extends RefCounted
## Only exact matches to the selected 1.0.8 or 1.0.9 profile are eligible.
const LIST := "res://mods/Counsel/changes.json"
var reason := ""
var overlay := ""

func fail(msg: String) -> bool:
	reason = msg
	push_error("[Counsel] " + msg)
	return false

func apply_once() -> bool:
	var version := str(ProjectSettings.get_setting("application/config/version",""))
	if version not in ["1.0.8","1.0.9"]: return fail("Нужна версия 1.0.8 или 1.0.9")
	var recipe_file := LIST
	if version=="1.0.9":
		recipe_file = "res://mods/Counsel/changes109.json"
		if not FileAccess.file_exists(recipe_file): return fail("Нет файла профиля 1.0.9. Мод отключён.")
	var recipe = JSON.parse_string(FileAccess.get_file_as_string(recipe_file))
	if not recipe is Dictionary or recipe.size() != 15:
		return fail("Не удалось прочитать изменения Counsel.")
	var patched := {}
	for name in recipe:
		var path: String = "res://" + name
		if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != recipe[name].input:
			return fail("Скрипт отличается от проверенной версии. Изменения не применены. " + name)
		if ResourceLoader.has_cached(path) or ResourceLoader.has_cached(path.trim_suffix("c")):
			return fail("Скрипт загружен до Counsel. Уберите другие загрузчики. " + name)
		var src := FileAccess.get_file_as_bytes(path)
		var size := src.decode_u32(8)
		var raw := src.slice(12)
		if size > 0:
			raw = raw.decompress(size,FileAccess.COMPRESSION_ZSTD)
		var buffer := src.slice(0,12)
		buffer.encode_u32(8,0)
		var pos := 0
		for edit in recipe[name].parts:
			var start := int(edit[0])
			if start < pos or start + int(edit[1]) > raw.size():
				return fail("Ошибка диапазона в " + name)
			buffer.append_array(raw.slice(pos,start))
			buffer.append_array(Marshalls.base64_to_raw(edit[2]))
			pos = start + int(edit[1])
		buffer.append_array(raw.slice(pos))
		var hash_ctx := HashingContext.new()
		hash_ctx.start(HashingContext.HASH_SHA256)
		hash_ctx.update(buffer)
		if hash_ctx.finish().hex_encode() != recipe[name].output:
			return fail("Не совпала контрольная сумма " + name)
		patched[name] = buffer
	var zip := ZIPPacker.new()
	overlay = "user://counsel-next-"+version+"-overlay.zip"
	if zip.open(overlay) != OK:
		return fail("Не удалось создать временный пакет.")
	for name in patched:
		if zip.start_file(name) != OK or zip.write_file(patched[name]) != OK or zip.close_file() != OK:
			zip.close()
			return fail("Ошибка записи " + name)
	if zip.close() != OK:
		return fail("Ошибка сохранения временного пакета.")
	if not ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(overlay),true):
		return fail("Не удалось подключить временный пакет.")
	return true
