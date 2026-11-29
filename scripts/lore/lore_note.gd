extends Resource
class_name LoreNote

## Something written (or a photo) left behind by the people who lived here.
## Opens in the HUD's NotePanel; once found it can be reread from the body
## screen (see Discoveries).
@export var title := ""
@export_multiline var body := ""
## Optional picture shown above the text (a photo, a child's drawing).
@export var photo: Texture2D
