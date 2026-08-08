class_name HistoryDialogUI
extends Control

## HistoryDialogUI
## Manages the conversation history overlay modal view, entry selection, deletion, and clear history confirmation.

signal dialog_closed

@onready var close_button: Button = $PanelContainer/MarginContainer/VBoxContainer/HeaderHBox/CloseButton
@onready var history_item_list: ItemList = $PanelContainer/MarginContainer/VBoxContainer/ContentHBox/LeftVBox/HistoryItemList
@onready var clear_all_button: Button = $PanelContainer/MarginContainer/VBoxContainer/ContentHBox/LeftVBox/ClearAllButton
@onready var lang_pair_label: Label = $PanelContainer/MarginContainer/VBoxContainer/ContentHBox/RightVBox/LangPairLabel
@onready var timestamp_label: Label = $PanelContainer/MarginContainer/VBoxContainer/ContentHBox/RightVBox/TimestampLabel
@onready var recognized_text_label: RichTextLabel = $PanelContainer/MarginContainer/VBoxContainer/ContentHBox/RightVBox/RecognizedSpeechPanel/MarginContainer/VBoxContainer/RecognizedTextLabel
@onready var translated_text_label: RichTextLabel = $PanelContainer/MarginContainer/VBoxContainer/ContentHBox/RightVBox/TranslatedTextPanel/MarginContainer/VBoxContainer/TranslatedTextLabel
@onready var delete_entry_button: Button = $PanelContainer/MarginContainer/VBoxContainer/ContentHBox/RightVBox/ActionHBox/DeleteEntryButton
@onready var confirm_dialog: ConfirmationDialog = $ConfirmationDialog

var _current_entries: Array = []
var _selected_entry_id: String = ""


func _ready() -> void:
	visible = false
	close_button.pressed.connect(_on_close_button_pressed)
	clear_all_button.pressed.connect(_on_clear_all_button_pressed)
	delete_entry_button.pressed.connect(_on_delete_entry_button_pressed)
	history_item_list.item_selected.connect(_on_item_selected)
	confirm_dialog.confirmed.connect(_on_clear_all_confirmed)

	if HistoryManager:
		HistoryManager.history_updated.connect(refresh_history)


func open() -> void:
	refresh_history()
	visible = true


func close() -> void:
	visible = false
	dialog_closed.emit()


func refresh_history() -> void:
	history_item_list.clear()
	_current_entries = HistoryManager.get_history()
	_selected_entry_id = ""

	if _current_entries.is_empty():
		_show_empty_detail()
		delete_entry_button.disabled = true
		clear_all_button.disabled = true
		return

	clear_all_button.disabled = false

	for i in range(_current_entries.size()):
		var entry = _current_entries[i]
		var ts: String = entry.get("timestamp", "Unknown time")
		var src: String = entry.get("source_lang", "")
		var tgt: String = entry.get("target_lang", "")
		var label_str := ts + " (" + src + " ➔ " + tgt + ")"
		history_item_list.add_item(label_str)

	# Auto select first item
	history_item_list.select(0)
	_on_item_selected(0)


func _on_item_selected(index: int) -> void:
	if index < 0 or index >= _current_entries.size():
		_show_empty_detail()
		return

	var entry = _current_entries[index]
	_selected_entry_id = entry.get("id", "")
	delete_entry_button.disabled = _selected_entry_id.is_empty()

	var ts: String = entry.get("timestamp", "")
	var src: String = entry.get("source_lang", "")
	var tgt: String = entry.get("target_lang", "")
	var rec: String = entry.get("recognized_text", "")
	var trans: String = entry.get("translated_text", "")

	timestamp_label.text = "🕒 " + ts
	lang_pair_label.text = "🌐 " + src + " ➔ " + tgt
	recognized_text_label.text = rec if not rec.is_empty() else "[color=#888888]No speech recognized[/color]"
	translated_text_label.text = trans if not trans.is_empty() else "[color=#888888]No translation output[/color]"


func _show_empty_detail() -> void:
	timestamp_label.text = "No entry selected"
	lang_pair_label.text = ""
	recognized_text_label.text = "[color=#888888]Select a conversation from the left to view details.[/color]"
	translated_text_label.text = "[color=#888888]Select a conversation from the left to view details.[/color]"
	delete_entry_button.disabled = true


func _on_close_button_pressed() -> void:
	close()


func _on_delete_entry_button_pressed() -> void:
	if not _selected_entry_id.is_empty():
		HistoryManager.delete_entry(_selected_entry_id)


func _on_clear_all_button_pressed() -> void:
	confirm_dialog.popup_centered()


func _on_clear_all_confirmed() -> void:
	HistoryManager.clear_history()
